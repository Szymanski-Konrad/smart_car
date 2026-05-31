package com.smart.smart_car

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import com.smart.smart_car.auto.CarDataRepository
import com.smart.smart_car.BluetoothAutoStartReceiver

class MainActivity : FlutterActivity() {

    companion object {
        const val CHANNEL       = "com.smart.smart_car/android_auto"
        const val AUTO_CHANNEL  = "com.smart.smart_car/auto_connect"
        const val EVENTS_CHANNEL = "com.smart.smart_car/auto_events"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Android Auto data channel (Flutter → native)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateCarData" -> {
                        val args = call.arguments
                        if (args is Map<*, *>) {
                            CarDataRepository.update(args)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // Auto-connect channel — Flutter asks if launched by BT receiver
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUTO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shouldAutoConnect" -> {
                        val flag = intent?.getBooleanExtra(
                            BluetoothAutoStartReceiver.EXTRA_AUTO_CONNECT, false
                        ) ?: false
                        // Consume the flag so it doesn't trigger twice
                        intent?.removeExtra(BluetoothAutoStartReceiver.EXTRA_AUTO_CONNECT)
                        result.success(flag)
                    }
                    else -> result.notImplemented()
                }
            }

        // Events channel — native → Flutter (e.g. "connect" request from Android Auto UI)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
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
    }
}

