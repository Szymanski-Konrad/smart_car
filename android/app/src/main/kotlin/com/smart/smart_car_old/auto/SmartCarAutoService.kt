package com.smart.smart_car_old.auto

import androidx.car.app.CarAppService
import androidx.car.app.Session
import androidx.car.app.validation.HostValidator
import com.smart.smart_car_old.R

/**
 * Entry point for Android Auto.  Declared in AndroidManifest.xml.
 */
class SmartCarAutoService : CarAppService() {

    override fun createHostValidator(): HostValidator {
        return HostValidator.Builder(applicationContext)
                .addAllowedHosts(R.array.hosts_allowlist)
                .build()
    }

    override fun onCreateSession(): Session = SmartCarSession()
}
