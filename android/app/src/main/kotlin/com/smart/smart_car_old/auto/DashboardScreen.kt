package com.smart.smart_car_old.auto

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.*
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import android.content.Intent
import com.smart.smart_car_old.MainActivity

/**
 * Root screen of the Android Auto UI.
 * - Not connected: shows a waiting pane with a Connect button.
 * - Connected: shows a navigation menu (ListTemplate) with links to detail screens.
 */
class DashboardScreen(carContext: CarContext) : Screen(carContext) {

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
        return if (!CarDataRepository.isConnected) {
            buildWaitingTemplate()
        } else {
            buildMenuTemplate()
        }
    }

    // ─── Disconnected / waiting ───────────────────────────────────────────
    private fun buildWaitingTemplate(): Template {
        val d = CarDataRepository
        val statusTitle = if (d.isConnecting) "Connecting to OBD…" else "Not connected"
        val statusText  = if (d.isConnecting) "Please wait…" else "Tap Connect to start an OBD session"

        val paneBuilder = Pane.Builder()
            .addRow(Row.Builder().setTitle(statusTitle).addText(statusText).build())

        // Show actionable hint when Flutter reports a connection problem
        d.connectionError?.let { error ->
            paneBuilder.addRow(
                Row.Builder()
                    .setTitle("Connection issue")
                    .addText(error)
                    .build()
            )
        }

        val connectAction = Action.Builder()
            .setTitle(if (d.isConnecting) "Connecting…" else "Connect to OBD")
            .setOnClickListener {
                // Bring the phone app to the foreground so Flutter receives the event
                val intent = Intent(carContext, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                carContext.startActivity(intent)
                CarDataRepository.requestConnect()
            }
            .build()

        return PaneTemplate.Builder(paneBuilder.addAction(connectAction).build())
            .setTitle("Smart Car")
            .setHeaderAction(Action.APP_ICON)
            .build()
    }

    // ─── Connected: navigation menu ───────────────────────────────────────
    private fun buildMenuTemplate(): Template {
        val d = CarDataRepository

        val engineRow = Row.Builder()
            .setTitle("Engine")
            .addText("${d.speed} km/h  •  ${d.rpm} rpm  •  ${d.coolantTemp?.let { "${it}°C" } ?: "—"}")
            .setBrowsable(true)
            .setOnClickListener { screenManager.push(EngineScreen(carContext)) }
            .build()

        val fuelRow = Row.Builder()
            .setTitle("Fuel")
            .addText(
                "${d.fuelLevel?.let { "${it.toInt()}%" } ?: "—"}  •  " +
                "${fmtOpt(d.instantFuelL100, "L/100")}  •  " +
                fmtOpt(d.avgFuelL100, "L/100 avg")
            )
            .setBrowsable(true)
            .setOnClickListener { screenManager.push(FuelScreen(carContext)) }
            .build()

        val tripRow = Row.Builder()
            .setTitle("Trip & Scores")
            .addText(
                "${String.format("%.1f", d.tripDistance)} km  •  " +
                "Eco ${d.ecoScore?.let { String.format("%.0f", it) } ?: "—"}  •  " +
                "Smooth ${d.smoothScore?.let { String.format("%.0f", it) } ?: "—"}"
            )
            .setBrowsable(true)
            .setOnClickListener { screenManager.push(TripStatsScreen(carContext)) }
            .build()

        val items = ItemList.Builder()
            .addItem(engineRow)
            .addItem(fuelRow)
            .addItem(tripRow)
            .build()

        return ListTemplate.Builder()
            .setTitle("Smart Car")
            .setHeaderAction(Action.APP_ICON)
            .setSingleList(items)
            .build()
    }

    private fun fmtOpt(value: Double?, unit: String): String =
        if (value == null || value < 0) "—" else "${String.format("%.1f", value)} $unit"
}
