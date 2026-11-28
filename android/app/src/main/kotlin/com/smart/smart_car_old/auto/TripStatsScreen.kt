package com.smart.smart_car_old.auto

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.*
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner

/** Trip & Scores screen: Distance, Average Consumption, Eco Score, Smooth Score + Start Trip. */
class TripStatsScreen(carContext: CarContext) : Screen(carContext) {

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

        val distanceRow = Row.Builder()
            .setTitle("Distance")
            .addText("${String.format("%.2f", d.tripDistance)} km")
            .build()

        val avgFuelRow = Row.Builder()
            .setTitle("Average Consumption")
            .addText(fmtOpt(d.avgFuelL100, "L/100"))
            .build()

        val ecoRow = Row.Builder()
            .setTitle("Eco Score")
            .addText(d.ecoScore?.let { String.format("%.0f", it) } ?: "—")
            .build()

        val smoothRow = Row.Builder()
            .setTitle("Smooth Score")
            .addText(d.smoothScore?.let { String.format("%.0f", it) } ?: "—")
            .build()

        val startTripAction = Action.Builder()
            .setTitle("Start Trip")
            .setOnClickListener { CarDataRepository.requestStartTrip() }
            .build()

        val pane = Pane.Builder()
            .addRow(distanceRow)
            .addRow(avgFuelRow)
            .addRow(ecoRow)
            .addRow(smoothRow)
            .addAction(startTripAction)
            .build()

        return PaneTemplate.Builder(pane)
            .setTitle("Trip & Scores")
            .setHeaderAction(Action.BACK)
            .build()
    }

    private fun fmtOpt(value: Double?, unit: String, decimals: Int = 1): String =
        if (value == null || value < 0) "—" else "${String.format("%.${decimals}f", value)} $unit"
}

