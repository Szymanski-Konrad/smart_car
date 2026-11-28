package com.smart.smart_car_old.auto

import java.util.concurrent.CopyOnWriteArraySet

/**
 * Bridge between the native OBD foreground service and Flutter.
 *
 * The service owns the Bluetooth connection and keeps recording even when no
 * Activity is alive. Snapshots are published here; MainActivity forwards them
 * to Flutter over an EventChannel when the UI is attached (they are simply
 * dropped otherwise).
 */
object ObdSnapshotBus {

    private val listeners = CopyOnWriteArraySet<(Map<String, Any?>) -> Unit>()

    /** Latest snapshot, replayed to a newly attached Flutter UI. */
    @Volatile
    var lastEvent: Map<String, Any?>? = null
        private set

    @Volatile
    var isServiceRunning: Boolean = false

    fun addListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.add(listener)
        lastEvent?.let { event ->
            try {
                listener(event)
            } catch (_: Exception) {
            }
        }
    }

    fun removeListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.remove(listener)
    }

    fun emit(event: Map<String, Any?>) {
        lastEvent = event
        listeners.forEach { listener ->
            try {
                listener(event)
            } catch (_: Exception) {
            }
        }
    }

    fun clear() {
        lastEvent = null
        isServiceRunning = false
    }
}
