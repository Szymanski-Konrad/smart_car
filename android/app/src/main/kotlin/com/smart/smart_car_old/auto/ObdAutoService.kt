package com.smart.smart_car_old.auto

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

/**
 * Always-on OBD recorder.
 *
 * Owns the SPP socket, polls the ECU once per second and persists finished
 * trips in the exact same JSON format the Flutter TripStorage expects. Flutter
 * only receives high-level snapshots through [ObdSnapshotBus]; it never opens
 * the Bluetooth socket while this service is running.
 */
class ObdAutoService : Service() {

    companion object {
        private const val TAG = "ObdAutoService"
        const val ACTION_START = "com.smart.smart_car.action.START_OBD"
        const val ACTION_STOP = "com.smart.smart_car.action.STOP_OBD"

        private const val NOTIFICATION_ID = 20240617
        private const val CHANNEL_ID = "obd_auto_recording"
        private const val SPP_UUID = "00001101-0000-1000-8000-00805F9B34FB"
        private const val POLL_INTERVAL_MS = 1000L
        private const val MAX_WAIT_FOR_ENGINE_MS = 3 * 60 * 1000L

        fun start(context: Context, reason: String = "auto") {
            val intent = Intent(context, ObdAutoService::class.java).apply {
                action = ACTION_START
                putExtra("reason", reason)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Could not start OBD service", e)
            }
        }

        fun stop(context: Context) {
            try {
                context.startService(Intent(context, ObdAutoService::class.java).setAction(ACTION_STOP))
            } catch (e: Exception) {
                Log.e(TAG, "Could not stop OBD service", e)
            }
        }
    }

    private var workerThread: Thread? = null
    @Volatile private var stopRequested = false
    private var fusedClient: com.google.android.gms.location.FusedLocationProviderClient? = null
    private val gpsPoints = JSONArray()
    @Volatile private var lastGpsSpeed: Double? = null

    private val locationCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            result.lastLocation?.let { loc: Location ->
                gpsPoints.put(JSONObject().put("lat", loc.latitude).put("lng", loc.longitude))
                if (loc.hasSpeed()) lastGpsSpeed = loc.speed * 3.6
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopRequested = true
                workerThread?.interrupt()
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                if (workerThread?.isAlive == true) return START_STICKY
                stopRequested = false
                ObdSnapshotBus.isServiceRunning = true
                startForegroundCompat(buildNotification())
                workerThread = Thread({ runSession() }, "obd-auto-recorder").also { it.start() }
                return START_STICKY
            }
        }
    }

    override fun onDestroy() {
        stopRequested = true
        workerThread?.interrupt()
        fusedClient?.removeLocationUpdates(locationCallback)
        fusedClient = null
        ObdSnapshotBus.isServiceRunning = false
        super.onDestroy()
    }

    // ── Foreground notification ───────────────────────────────────────────

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Rejestracja jazdy OBD",
            NotificationManager.IMPORTANCE_LOW
        ).apply { description = "Automatyczne nagrywanie przejazdu po wykryciu jazdy" }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val builder = Notification.Builder(this)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("Smart Car")
            .setContentText("Automatycznie rejestruję przejazd OBD")
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_SERVICE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) builder.setChannelId(CHANNEL_ID)
        return builder.build()
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val type = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            startForeground(NOTIFICATION_ID, notification, type)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    // ── Main session ──────────────────────────────────────────────────────

    private fun runSession() {
        val settings = readSettings()
        val address = settings.address
        if (address == null) {
            Log.w(TAG, "No saved OBD device — stopping")
            ObdSnapshotBus.emit(mapOf("type" to "error", "message" to "Brak zapisanego urządzenia OBD"))
            stopSelf()
            return
        }

        val startTime = System.currentTimeMillis()
        val snapshots = JSONArray()
        var distanceKm = 0.0
        var usedFuelL = 0.0
        var idleFuelL = 0.0
        var startFuelPct: Double? = null
        var lastTick = System.currentTimeMillis()
        var lastObdResponseAt = System.currentTimeMillis()
        var sawEngineOn = false
        var movingSeconds = 0.0
        var idleSeconds = 0.0
        var urbanSeconds = 0.0
        var suburbanSeconds = 0.0
        var highwaySeconds = 0.0
        var socket: BluetoothSocket? = null
        var input: InputStream? = null
        var output: OutputStream? = null

        try {
            startGps()

            // Give the dongle a few attempts — it may still be powering up.
            for (attempt in 1..3) {
                if (stopRequested) break
                try {
                    socket = openSocket(address)
                    input = socket.inputStream
                    output = socket.outputStream
                    break
                } catch (e: Exception) {
                    Log.w(TAG, "Bluetooth connect attempt $attempt failed: ${e.message}")
                    SystemClock.sleep(1500)
                }
            }

            val stream = input
            val out = output
            if (stream == null || out == null) throw IOException("Brak połączenia z OBD")

            // ELM327 initialisation
            for (cmd in listOf("ATZ", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP6", "ATAT1")) {
                if (stopRequested) break
                query(cmd, out, stream, 1200)
            }

            emitSnapshot(
                type = "connected",
                deviceAddress = address,
                data = hashMapOf("message" to "Połączono z OBD — oczekiwanie na silnik")
            )

            while (!stopRequested) {
                val now = System.currentTimeMillis()
                val elapsedSec = (now - lastTick) / 1000.0
                lastTick = now

                val speedResp = query("010D", out, stream)
                val rpmResp = query("010C", out, stream)
                val statusResp = query("0103", out, stream)
                val fuelResp = query("012F", out, stream)
                val mafResp = query("0110", out, stream)
                val voltResp = query("ATRV", out, stream)

                val responses = listOf(speedResp, rpmResp, statusResp, fuelResp, mafResp, voltResp)
                if (responses.any { it != null && it.contains(Regex("[0-9A-Fa-f]{4}")) }) {
                    lastObdResponseAt = now
                }

                val speed = parseHex(speedResp, "410D", 1)?.toDouble() ?: (lastGpsSpeed ?: 0.0)
                val rpm = (parseHex(rpmResp, "410C", 2) ?: 0) / 4
                val statusValue = parseHex(statusResp, "4103", 1)
                val statusName = statusValue?.let(::statusName) ?: "unknown"
                val fuelLevel = parseHex(fuelResp, "412F", 1)?.let { it * 100.0 / 255.0 }
                val maf = parseHex(mafResp, "4110", 2)?.let { it / 100.0 }
                val voltage = voltResp?.let {
                    Regex("([0-9]+(?:\\.[0-9]+)?)V").find(it)?.groupValues?.get(1)?.toDoubleOrNull()
                }

                // Not every ECU implements PID 0103 — fall back to RPM/speed.
                if ((statusValue != null && statusValue != 0) || rpm > 0 || speed > 0) {
                    sawEngineOn = true
                }

                if (startFuelPct == null && fuelLevel != null) startFuelPct = fuelLevel

                if (elapsedSec in 0.0..5.0) {
                    distanceKm += speed * elapsedSec / 3600.0
                    if (speed <= 0) {
                        idleSeconds += elapsedSec
                    } else {
                        movingSeconds += elapsedSec
                        when {
                            speed < 40 -> urbanSeconds += elapsedSec
                            speed < 80 -> suburbanSeconds += elapsedSec
                            else -> highwaySeconds += elapsedSec
                        }
                    }
                    if (maf != null) {
                        // g/s → L/s: divide by AFR (14.7) then by density (750 g/L)
                        val fuelLs = maf / 14.7 / 750.0
                        val used = fuelLs * elapsedSec
                        usedFuelL += used
                        if (speed <= 0) idleFuelL += used
                    }
                }

                val tripStatus = if (speed <= 0) {
                    "idle"
                } else if (statusName == "fuelCut") {
                    "savingFuel"
                } else {
                    "driving"
                }

                val avgFuel = if (distanceKm > 0.01) 100.0 * usedFuelL / distanceKm else 0.0
                val instFuel = if (maf != null && speed > 0) {
                    // g/s → L/100km
                    (maf / 14.7 / 750.0) * 3600.0 * 100.0 / speed
                } else 0.0

                val data = hashMapOf<String, Any>()
                data["speed"] = speed
                data["rpm"] = rpm
                data["status"] = statusName
                data["fuelLevel"] = fuelLevel ?: -1.0
                data["startFuelLvl"] = startFuelPct ?: -1.0
                data["maf"] = maf ?: -1.0
                data["voltage"] = voltage ?: -1.0
                data["distance"] = distanceKm
                data["usedFuel"] = usedFuelL
                data["idleUsedFuel"] = idleFuelL
                data["instFuelConsumption"] = instFuel
                data["avgFuelConsumption"] = avgFuel
                data["elapsedMs"] = now - startTime
                data["tripStatus"] = tripStatus
                data["tripSeconds"] = movingSeconds.toInt()
                data["idleTripSeconds"] = idleSeconds.toInt()
                data["urbanSeconds"] = urbanSeconds.toInt()
                data["suburbanSeconds"] = suburbanSeconds.toInt()
                data["highwaySeconds"] = highwaySeconds.toInt()

                val snapshot = JSONObject().apply {
                    put("timestamp", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                        timeZone = TimeZone.getTimeZone("UTC")
                    }.format(Date(now)))
                    put("elapsedMs", now - startTime)
                    put("data", JSONObject(data as Map<*, *>))
                }
                snapshots.put(snapshot)

                emitSnapshot("snapshot", address, data)
                CarDataRepository.update(
                    mapOf(
                        "speed" to speed.toInt(),
                        "rpm" to rpm,
                        "fuelLevel" to fuelLevel,
                        "instFuel" to instFuel,
                        "avgFuel" to avgFuel,
                        "voltage" to voltage,
                        "tripDistance" to distanceKm,
                        "isConnected" to true
                    )
                )

                if (sawEngineOn && statusValue == 0 && rpm == 0 && speed <= 0) {
                    Log.i(TAG, "Engine off detected — finalising trip")
                    break
                }
                if (sawEngineOn && now - lastObdResponseAt > 15_000) {
                    Log.w(TAG, "No OBD data for 15 s — finalising trip")
                    break
                }
                if (!sawEngineOn && now - startTime > MAX_WAIT_FOR_ENGINE_MS) {
                    Log.i(TAG, "Engine never started — stopping")
                    break
                }

                val slept = System.currentTimeMillis() - now
                if (slept < POLL_INTERVAL_MS) SystemClock.sleep(POLL_INTERVAL_MS - slept)
            }
        } catch (e: Exception) {
            Log.e(TAG, "OBD session failed", e)
            ObdSnapshotBus.emit(
                mapOf("type" to "error", "message" to (e.message ?: "Błąd sesji OBD"))
            )
        } finally {
            socket?.let { try { it.close() } catch (_: Exception) {} }
            fusedClient?.removeLocationUpdates(locationCallback)
            fusedClient = null
            CarDataRepository.update(mapOf("isConnected" to false, "speed" to 0, "rpm" to 0))

            val path = saveTrip(settings, startTime, System.currentTimeMillis(), snapshots, distanceKm, usedFuelL, idleFuelL)
            ObdSnapshotBus.emit(
                mapOf(
                    "type" to "tripEnded",
                    "deviceAddress" to address,
                    "path" to path,
                    "distance" to distanceKm,
                    "usedFuel" to usedFuelL
                )
            )
            stopSelf()
        }
    }

    // ── Bluetooth helpers ─────────────────────────────────────────────────

    private fun openSocket(address: String): BluetoothSocket {
        val adapter = BluetoothAdapter.getDefaultAdapter()
            ?: throw IOException("Brak adaptera Bluetooth")
        if (!adapter.isEnabled) throw IOException("Bluetooth jest wyłączony")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) {
            throw SecurityException("Brak uprawnienia BLUETOOTH_CONNECT")
        }
        adapter.cancelDiscovery()
        val device: BluetoothDevice = adapter.getRemoteDevice(address)
        val socket = device.createRfcommSocketToServiceRecord(UUID.fromString(SPP_UUID))
        socket.connect()
        return socket
    }

    private fun query(
        command: String,
        output: OutputStream,
        input: InputStream,
        timeoutMs: Long = 1200
    ): String? {
        if (stopRequested) return null
        return try {
            output.write((command + "\r").toByteArray(Charsets.US_ASCII))
            output.flush()
            val deadline = System.currentTimeMillis() + timeoutMs
            val sb = StringBuilder()
            val buffer = ByteArray(256)
            while (System.currentTimeMillis() < deadline) {
                if (input.available() > 0) {
                    val n = input.read(buffer)
                    if (n > 0) {
                        val chunk = String(buffer, 0, n, Charsets.US_ASCII)
                        sb.append(chunk)
                        if (chunk.contains('>')) break
                    }
                } else {
                    Thread.sleep(10)
                }
            }
            val text = sb.toString().trim()
            text.ifEmpty { null }
        } catch (e: IOException) {
            Log.w(TAG, "OBD query '$command' failed: ${e.message}")
            null
        }
    }

    private fun parseHex(response: String?, prefix: String, bytes: Int): Int? {
        if (response == null) return null
        val pattern = Regex(prefix + "([0-9A-Fa-f]{${bytes * 2}})")
        val match = pattern.find(response) ?: return null
        return match.groupValues[1].toInt(16)
    }

    private fun statusName(value: Int): String = when (value) {
        0 -> "motorOff"
        1 -> "insufficientEngineTemp"
        2 -> "good"
        4 -> "fuelCut"
        8 -> "systemFailure"
        16 -> "oxygenSensorFailure"
        else -> "unknown"
    }

    // ── GPS (best effort) ─────────────────────────────────────────────────

    private fun startGps() {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            return
        }
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 5000L)
            .setMinUpdateIntervalMillis(2000L)
            .build()
        fusedClient?.requestLocationUpdates(request, locationCallback, Looper.getMainLooper())
    }

    // ── Persistence ───────────────────────────────────────────────────────

    private data class Settings(
        val address: String?,
        val vin: String?,
        val tankSize: Double,
        val fuelPrice: Double
    )

    private fun readSettings(): Settings {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val json = prefs.getString("flutter.settings", null) ?: return Settings(null, null, 0.0, 0.0)
        return try {
            val obj = JSONObject(json)
            Settings(
                address = obj.optString("deviceAddress").takeIf { it.isNotEmpty() },
                vin = obj.optString("vin").takeIf { it.isNotEmpty() },
                tankSize = obj.optDouble("tankSize", 0.0),
                fuelPrice = obj.optDouble("fuelPrice", 0.0)
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse settings", e)
            Settings(null, null, 0.0, 0.0)
        }
    }

    private fun saveTrip(
        settings: Settings,
        startTime: Long,
        endTime: Long,
        snapshots: JSONArray,
        distanceKm: Double,
        usedFuelL: Double,
        idleFuelL: Double
    ): String? {
        if (snapshots.length() == 0) return null
        return try {
            val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }
            val startIso = format.format(Date(startTime))
            val dir = File(getDir("app_flutter", 0), "saved_trips")
            if (!dir.exists()) dir.mkdirs()

            val trip = JSONObject().apply {
                put("id", "trip_$startTime")
                put("startTime", startIso)
                put("endTime", format.format(Date(endTime)))
                put("tripData", JSONObject().apply {
                    put("distance", distanceKm)
                    put("usedFuel", usedFuelL)
                    put("idleUsedFuel", idleFuelL)
                    put("avgFuelConsumption", if (distanceKm > 0.01) 100.0 * usedFuelL / distanceKm else 0.0)
                    put("startFuelLvl", -1.0)
                    put("currentFuelLvl", -1.0)
                    put("tripSeconds", (endTime - startTime) / 1000.0)
                    put("totalTripSeconds", (endTime - startTime) / 1000.0)
                    put("locations", gpsPoints)
                })
                put("obdSnapshots", snapshots)
                put("metadata", JSONObject().apply {
                    put("deviceAddress", settings.address)
                    put("vin", settings.vin)
                    put("source", "native_service")
                    put("tankSize", settings.tankSize)
                    put("fuelPrice", settings.fuelPrice)
                })
                put("version", 1)
            }

            val file = File(dir, "trip_${startIso.replace(':', '-')}.json")
            file.writeText(trip.toString(2))
            Log.i(TAG, "Saved trip: ${file.absolutePath}")
            file.absolutePath
        } catch (e: Exception) {
            Log.e(TAG, "Failed to save trip", e)
            null
        }
    }

    private fun emitSnapshot(type: String, deviceAddress: String?, data: Map<String, Any?>) {
        val event = HashMap<String, Any?>(data)
        event["type"] = type
        event["deviceAddress"] = deviceAddress
        ObdSnapshotBus.emit(event)
    }
}
