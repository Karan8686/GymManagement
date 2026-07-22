package com.example.classes

import android.content.Intent
import android.os.Bundle
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.security.ProviderInstaller
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity(), ProviderInstaller.ProviderInstallListener {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            ProviderInstaller.installIfNeededAsync(this, this)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onProviderInstallFailed(errorCode: Int, recoveryIntent: Intent?) {
        try {
            GoogleApiAvailability.getInstance().showErrorNotification(this, errorCode)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onProviderInstalled() {
        // Provider is up-to-date, app can make secure network calls.
    }
}
