package com.smart.smart_car_old.auto

import java.util.concurrent.CopyOnWriteArraySet

/**
 * Singleton that holds the latest OBD / trip data coming from Flutter via MethodChannel.
 * Android Auto screens read from here whenever they need to refresh.
 *
 * Optional sensor fields are nullable: null means the value hasn't been received yet
 * (PID not supported or no data). Always-present values (speed, rpm) remain non-null.
 */
object CarDataRepository {

    // ── Always-present OBD values ──────────────────────────────────────────
    @Volatile var speed: Int = 0           // km/h
    @Volatile var rpm: Int = 0             // rev/min

    // ── Optional OBD values (null = not yet received / PID unsupported) ───
    @Volatile var coolantTemp: Int? = null         // °C
    @Volatile var fuelLevel: Double? = null        // %
    @Volatile var engineLoad: Double? = null       // %
    @Volatile var instantFuelL100: Double? = null  // L/100 km
    @Volatile var avgFuelL100: Double? = null      // L/100 km  (trip average)
    @Volatile var voltage: Double? = null          // V

    // ── Trip accumulator (always-present) ─────────────────────────────────
    @Volatile var tripDistance: Double = 0.0       // km

    // ── Driving scores (null = not yet received) ───────────────────────────
    @Volatile var ecoScore: Double? = null         // 0–100
    @Volatile var smoothScore: Double? = null      // 0–100

    // ── Connection state ───────────────────────────────────────────────────
    @Volatile var isConnected: Boolean = false
    /** True from the moment the user taps "Connect" until Flutter confirms connected/failed. */
    @Volatile var isConnecting: Boolean = false
    /** Non-null when Flutter reports a connection failure; null when all is well. */
    @Volatile var connectionError: String? = null

    // ── Thread-safe listener registry ─────────────────────────────────────
    // Each registered Screen calls invalidate() to redraw itself.
    private val listeners = CopyOnWriteArraySet<() -> Unit>()

    fun addListener(fn: () -> Unit)    { listeners.add(fn)    }
    fun removeListener(fn: () -> Unit) { listeners.remove(fn) }

    // ── Connect-request registry (Auto screen → Flutter) ──────────────────
    private val connectRequestListeners = CopyOnWriteArraySet<() -> Unit>()

    fun addConnectRequestListener(fn: () -> Unit)    { connectRequestListeners.add(fn) }
    fun removeConnectRequestListener(fn: () -> Unit) { connectRequestListeners.remove(fn) }

    /** Called from DashboardScreen when the user taps "Connect to OBD". */
    fun requestConnect() {
        if (isConnecting || isConnected) return
        isConnecting = true
        connectionError = null               // clear any previous error
        listeners.forEach { it() }              // refresh Auto screen immediately
        connectRequestListeners.forEach { it() } // notify MainActivity → Flutter
    }

    // ── Start-trip registry (Auto screen → Flutter) ────────────────────────
    private val startTripListeners = CopyOnWriteArraySet<() -> Unit>()

    fun addStartTripListener(fn: () -> Unit)    { startTripListeners.add(fn) }
    fun removeStartTripListener(fn: () -> Unit) { startTripListeners.remove(fn) }

    /** Called from DashboardScreen when the user taps "Start Trip". */
    fun requestStartTrip() {
        startTripListeners.forEach { it() }
    }

    fun update(map: Map<*, *>) {
        speed           = (map["speed"]        as? Number)?.toInt()    ?: speed
        rpm             = (map["rpm"]          as? Number)?.toInt()    ?: rpm
        coolantTemp     = (map["coolantTemp"]  as? Number)?.toInt()    ?: coolantTemp
        fuelLevel       = (map["fuelLevel"]    as? Number)?.toDouble() ?: fuelLevel
        engineLoad      = (map["engineLoad"]   as? Number)?.toDouble() ?: engineLoad
        instantFuelL100 = (map["instFuel"]     as? Number)?.toDouble() ?: instantFuelL100
        avgFuelL100     = (map["avgFuel"]      as? Number)?.toDouble() ?: avgFuelL100
        voltage         = (map["voltage"]      as? Number)?.toDouble() ?: voltage
        tripDistance    = (map["tripDistance"] as? Number)?.toDouble() ?: tripDistance
        ecoScore        = (map["ecoScore"]     as? Number)?.toDouble() ?: ecoScore
        smoothScore     = (map["smoothScore"]  as? Number)?.toDouble() ?: smoothScore
        // When Flutter confirms connection state, clear the connecting flag.
        (map["isConnected"] as? Boolean)?.let {
            isConnected  = it
            isConnecting = false
        }
        // Empty string means "clear the error"; non-empty means show it.
        (map["connectionError"] as? String)?.also {
            connectionError = it.ifEmpty { null }
        }
        listeners.forEach { it() }
    }
}
