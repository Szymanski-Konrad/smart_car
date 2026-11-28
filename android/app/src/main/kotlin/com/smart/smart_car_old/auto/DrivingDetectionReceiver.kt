package com.smart.smart_car_old.auto

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.google.android.gms.location.ActivityRecognitionResult
import com.google.android.gms.location.DetectedActivity

/**
 * Receives periodic activity updates from ActivityRecognitionClient.
 *
 * An activity transition is one of the few intents that is still allowed to
 * start a foreground service from the background on Android 12+, which is why
 * we use it as the primary "the user got into the car" trigger.
 */
class DrivingDetectionReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "DrivingDetection"
        private const val MIN_CONFIDENCE = 60
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (!ActivityRecognitionResult.hasResult(intent)) return

        val result = ActivityRecognitionResult.extractResult(intent) ?: return
        val inVehicle = result.probableActivities.any {
            it.type == DetectedActivity.IN_VEHICLE && it.confidence >= MIN_CONFIDENCE
        }

        if (inVehicle && !ObdSnapshotBus.isServiceRunning) {
            Log.i(TAG, "IN_VEHICLE confidence=${result.mostProbableActivity.confidence} — starting OBD recorder")
            ObdAutoService.start(context, "activity_recognition")
        }
    }
}
