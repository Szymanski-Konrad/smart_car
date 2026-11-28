package com.smart.smart_car_old.auto

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.*
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner

/** Fuel detail screen: Fuel Level, Instant Consumption, Average Consumption. */
class FuelScreen(carContext: CarContext) : Screen(carContext) {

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

        val fuelLevelRow = Row.Builder()
            .setTitle("Fuel Level")
            .addText(d.fuelLevel?.let {
                val s = "${it.toInt()}%"
                if (it < 10) "$s ⚠" else s
            } ?: "—")
            .build()

        val instantRow = Row.Builder()
            .setTitle("Instant Consumption")
            .addText(fmtOpt(d.instantFuelL100, "L/100"))
            .build()

        val avgRow = Row.Builder()
            .setTitle("Average Consumption")
            .addText(fmtOpt(d.avgFuelL100, "L/100"))
            .build()

        val pane = Pane.Builder()
            .addRow(fuelLevelRow)
            .addRow(instantRow)
            .addRow(avgRow)
            .build()

        return PaneTemplate.Builder(pane)
            .setTitle("Fuel")
            .setHeaderAction(Action.BACK)
            .build()
    }

    private fun fmtOpt(value: Double?, unit: String, decimals: Int = 1): String =
        if (value == null || value < 0) "—"
        else "${String.format("%.${decimals}f", value)} $unit"
}
