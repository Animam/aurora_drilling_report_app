package com.tenga.kibare

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent

/**
 * Receiver d'administration requis par Android pour que l'application puisse
 * etre designee "device owner" d'une tablette (mode kiosque complet).
 *
 * Ne fait rien de particulier : sa simple existence + sa declaration dans le
 * manifeste permettent la commande de provisionnement :
 *
 *   adb shell dpm set-device-owner com.tenga.kibare/.KioskAdminReceiver
 */
class KioskAdminReceiver : DeviceAdminReceiver() {

    override fun onEnabled(context: Context, intent: Intent) {
        // Rien a faire : le kiosque est gere par MainActivity.
    }

    override fun onDisabled(context: Context, intent: Intent) {
        // Rien a faire.
    }
}
