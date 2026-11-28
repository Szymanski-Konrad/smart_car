package com.smart.smart_car_old

import android.Manifest
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import com.smart.smart_car_old.BluetoothAutoStartReceiver
import com.smart.smart_car_old.auto.CarDataRepository
import com.smart.smart_car_old.auto.DrivingDetectionReceiver
import com.smart.smart_car_old.auto.ObdAutoService
import com.smart.smart_car_old.auto.ObdSnapshotBus
import com.google.android.gms.location.ActivityRecognition
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val CHANNEL = "com.smart.smart_car/android_auto"
        const val AUTO_CHANNEL = "com.smart.smart_car/auto_connect"
        const val EVENTS_CHANNEL = "com.smart.smart_car/auto_events"
        const val PERMISSIONS_CHANNEL = "com.smart.smart_car/auto_permissions"
        const val OBD_CONTROL_CHANNEL = "com.smart.smart_car/obd_control"
        const val OBD_EVENTS_CHANNEL = "com.smart.smart_car/obd_snapshots"

        private const val REQ_PERMISSIONS = 4321
        private const val REQ_ACTIVITY = 4322
    }

    private var permissionQueue: MutableList<Array<String>> = mutableListOf()
    private var permissionsResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Android Auto data channel (Flutter → native)
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateCarData" -> {
                    val args = call.arguments
                    if (args is Map<*, *>) CarDataRepository.update(args)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Auto-connect channel — Flutter asks if launched by BT receiver
        MethodChannel(messenger, AUTO_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "shouldAutoConnect" -> {
                    val flag = intent?.getBooleanExtra(
                        BluetoothAutoStartReceiver.EXTRA_AUTO_CONNECT, false
                    ) ?: false
                    intent?.removeExtra(BluetoothAutoStartReceiver.EXTRA_AUTO_CONNECT)
                    result.success(flag)
                }
                else -> result.notImplemented()
            }
        }

        // Events channel — native → Flutter (connect / start trip from Android Auto)
        EventChannel(messenger, EVENTS_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            private var eventSink: EventChannel.EventSink? = null
            private val mainHandler = Handler(Looper.getMainLooper())
            private val connectListener: () -> Unit = {
                mainHandler.post { eventSink?.success("connect") }
            }
            private val startTripListener: () -> Unit = {
                mainHandler.post { eventSink?.success("start_trip") }
            }

            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                eventSink = events
                CarDataRepository.addConnectRequestListener(connectListener)
                CarDataRepository.addStartTripListener(startTripListener)
            }

            override fun onCancel(arguments: Any?) {
                CarDataRepository.removeConnectRequestListener(connectListener)
                CarDataRepository.removeStartTripListener(startTripListener)
                eventSink = null
            }
        })

        // One-time setup: runtime permissions + driving detection
        MethodChannel(messenger, PERMISSIONS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "ensurePermissions" -> ensurePermissions(result)
                "enableDrivingDetection" -> result.success(enableDrivingDetection())
                "isServiceRunning" -> result.success(ObdSnapshotBus.isServiceRunning)
                "needsBatteryExemption" -> result.success(needsBatteryExemption())
                "requestBatteryExemption" -> {
                    if (!needsBatteryExemption()) {
                        result.success(false)
                    } else {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Manual start/stop from Flutter UI (useful for debugging / settings)
        MethodChannel(messenger, OBD_CONTROL_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    ObdAutoService.start(this@MainActivity, "manual")
                    result.success(null)
                }
                "stop" -> {
                    ObdAutoService.stop(this@MainActivity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // OBD snapshots produced by the native service → Flutter
        EventChannel(messenger, OBD_EVENTS_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            private var sink: EventChannel.EventSink? = null
            private val mainHandler = Handler(Looper.getMainLooper())
            private val listener: (Map<String, Any?>) -> Unit = { event ->
                mainHandler.post { sink?.success(event) }
            }

            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                ObdSnapshotBus.addListener(listener)
            }

            override fun onCancel(arguments: Any?) {
                ObdSnapshotBus.removeListener(listener)
                sink = null
            }
        })
    }

    // ── Permissions ───────────────────────────────────────────────────────

    private fun denied(permission: String): Boolean =
        checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED

    private fun ensurePermissions(result: MethodChannel.Result) {
        val foreground = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            denied(Manifest.permission.BLUETOOTH_CONNECT)
        ) foreground.add(Manifest.permission.BLUETOOTH_CONNECT)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            denied(Manifest.permission.POST_NOTIFICATIONS)
        ) foreground.add(Manifest.permission.POST_NOTIFICATIONS)
        if (denied(Manifest.permission.ACCESS_FINE_LOCATION)) {
            foreground.add(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            denied(Manifest.permission.ACTIVITY_RECOGNITION)
        ) foreground.add(Manifest.permission.ACTIVITY_RECOGNITION)

        permissionQueue.clear()
        if (foreground.isNotEmpty()) permissionQueue.add(foreground.toTypedArray())
        // Background location MUST be requested in a separate call on Android 11+.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            denied(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        ) {
            permissionQueue.add(arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION))
        }

        permissionsResult = result
        requestNextPermissionGroup()
    }

    private fun requestNextPermissionGroup() {
        if (permissionQueue.isEmpty()) {
            finishPermissions()
            return
        }
        requestPermissions(permissionQueue.removeAt(0), REQ_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_PERMISSIONS) return
        if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) {
            requestNextPermissionGroup()
        } else {
            permissionQueue.clear()
            finishPermissions()
        }
    }

    private fun finishPermissions() {
        val allGranted = !denied(Manifest.permission.ACCESS_FINE_LOCATION) &&
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                        !denied(Manifest.permission.ACTIVITY_RECOGNITION)) &&
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                        !denied(Manifest.permission.ACCESS_BACKGROUND_LOCATION)) &&
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                        !denied(Manifest.permission.BLUETOOTH_CONNECT)) &&
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                        !denied(Manifest.permission.POST_NOTIFICATIONS))

        val result = permissionsResult ?: return
        permissionsResult = null
        result.success(
            mapOf(
                "allGranted" to allGranted,
                "needsBatteryExemption" to needsBatteryExemption()
            )
        )
    }

    private fun needsBatteryExemption(): Boolean {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        return !powerManager.isIgnoringBatteryOptimizations(packageName)
    }

    private fun enableDrivingDetection(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            denied(Manifest.permission.ACTIVITY_RECOGNITION)
        ) {
            Log.w("MainActivity", "ACTIVITY_RECOGNITION not granted")
            return false
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getBroadcast(
            this,
            REQ_ACTIVITY,
            Intent(this, DrivingDetectionReceiver::class.java),
            flags
        )
        ActivityRecognition.getClient(this).requestActivityUpdates(10_000L, pendingIntent)
        Log.i("MainActivity", "Driving detection enabled")
        return true
    }
}
