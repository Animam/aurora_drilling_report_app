package com.tenga.kibare

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Relance automatiquement l'application apres chaque demarrage (ou
 * redemarrage) de la tablette : apres le boot, c'est l'application qui
 * s'ouvre, sans intervention de l'utilisateur.
 */
class BootUpReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                addCategory(Intent.CATEGORY_LAUNCHER)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            context.startActivity(launchIntent)
        }
    }
}
