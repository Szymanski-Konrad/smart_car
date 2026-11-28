package com.smart.smart_car_old.auto

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.*
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner

/** Engine detail screen: Speed, RPM, Coolant Temp, Engine Load, Voltage. */
class EngineScreen(carContext: CarContext) : Screen(carContext) {

    private val dataListener: () -> Unit = { invalidate() }

    init {
        CarDataRepository.addListener(dataListener)
        lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onDestroy(owner: LifecycleOwner) {
                CarDataRepository.removeListener(dataListener)
            }
        })
    }

    override fun onGetTemplate(): Template {
        val d = CarDataRepository

        val speedRow = Row.Builder()
            .setTitle("Speed")
            .addText("${d.speed} km/h")
            .build()

        val rpmRow = Row.Builder()
            .setTitle("RPM")
            .addText("${d.rpm} rpm")
            .build()

        val coolantRow = Row.Builder()
            .setTitle("Coolant Temperature")
            .addText(d.coolantTemp?.let {
                if (it > 100) "${it}°C ⚠" else "${it}°C"
            } ?: "—")
            .build()

        val loadRow = Row.Builder()
            .setTitle("Engine Load")
            .addText(fmtOpt(d.engineLoad, "%", 0))
            .build()

        val voltageRow = Row.Builder()
            .setTitle("Battery Voltage")
            .addText(d.voltage?.let {
                val s = fmt(it, "V")
                if (it < 12.5) "$s ⚠" else s
            } ?: "—")
            .build()

        val pane = Pane.Builder()
            .addRow(speedRow)
            .addRow(rpmRow)
            .addRow(coolantRow)
            .addRow(loadRow)
            .addRow(voltageRow)
            .build()

        return PaneTemplate.Builder(pane)
            .setTitle("Engine")
            .setHeaderAction(Action.BACK)
            .build()
    }

    private fun fmt(value: Double, unit: String, decimals: Int = 1) =
        "${String.format("%.${decimals}f", value)} $unit"

    private fun fmtOpt(value: Double?, unit: String, decimals: Int = 1): String =
        if (value == null || value < 0) "—" else fmt(value, unit, decimals)
}
