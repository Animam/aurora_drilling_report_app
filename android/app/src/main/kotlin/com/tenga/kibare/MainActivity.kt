package com.tenga.kibare

import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Activite principale de l'application TENGA KIBARE.
 *
 * Met en oeuvre le mode kiosque :
 * - En tant que device owner (provisionne via ADB, voir README_DOC.md) :
 *   verrouillage complet (startLockTask silencieux, Accueil/Récents bloques)
 *   + application definie comme ecran d'accueil de la tablette.
 * - Sinon : epinglage simple de l'application (confirmation utilisateur
 *   necessaire une fois, sortie possible par Recents + Retour).
 *
 * L'arret du kiosque n'est possible que depuis l'option admin de l'application
 * (code PIN), qui appelle [stopKiosk] puis eventuellement [exitApp].
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "kiosk_channel"
    }

    private lateinit var adminComponent: ComponentName
    private lateinit var devicePolicyManager: DevicePolicyManager

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        adminComponent = ComponentName(this, KioskAdminReceiver::class.java)
        devicePolicyManager =
            getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager

        // Garde l'ecran allume : tablette de chantier utilisee toute la journee.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        if (isDeviceOwner) {
            configureDeviceOwnerKiosk()
        }
        hideSystemBars()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startKiosk" -> {
                        if (!isLockTaskActive) {
                            startLockTask()
                        }
                        hideSystemBars()
                        result.success(true)
                    }
                    "stopKiosk" -> {
                        if (isLockTaskActive) {
                            stopLockTask()
                        }
                        result.success(true)
                    }
                    "isDeviceOwner" -> {
                        result.success(isDeviceOwner)
                    }
                    "isLockTaskActive" -> {
                        result.success(isLockTaskActive)
                    }
                    "exitApp" -> {
                        exitApplication()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hideSystemBars()
        }
    }

    override fun onResume() {
        super.onResume()
        hideSystemBars()
    }

    /**
     * Configure le kiosque complet lorsque l'application est device owner :
     * - seule cette application est autorisee en mode tache verrouillee ;
     * - l'application devient l'ecran d'accueil (bouton Accueil) de la
     *   tablette : au demarrage de la tablette, c'est elle qui s'ouvre.
     */
    private fun configureDeviceOwnerKiosk() {
        // Autorise uniquement cette application en mode tache verrouillee.
        devicePolicyManager.setLockTaskPackages(adminComponent, arrayOf(packageName))

        // Fait de l'application le launcher par defaut de la tablette.
        val homeFilter = IntentFilter(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            addCategory(Intent.CATEGORY_DEFAULT)
        }
        devicePolicyManager.addPersistentPreferredActivity(
            adminComponent,
            homeFilter,
            ComponentName(this, MainActivity::class.java),
        )
    }

    /**
     * Sort completement de l'application (apres validation du code admin).
     * Rend le launcher normal de la tablette avant de fermer, pour que
     * l'utilisateur retombe sur l'ecran d'accueil standard.
     */
    private fun exitApplication() {
        if (isDeviceOwner) {
            // Retire le role "ecran d'accueil" de l'application.
            devicePolicyManager.clearPackagePersistentPreferredActivities(
                adminComponent,
                packageName,
            )
        }
        if (isLockTaskActive) {
            stopLockTask()
        }
        finishAffinity()
    }

    private val isDeviceOwner: Boolean
        get() = devicePolicyManager.isDeviceOwnerApp(packageName)

    @Suppress("DEPRECATION")
    private val isLockTaskActive: Boolean
        get() {
            val activityManager =
                getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            return activityManager.isInLockTaskMode
        }

    /**
     * Masque les barres systeme (mode immersif) : barre d'etat et barre de
     * navigation.
     */
    @Suppress("DEPRECATION")
    private fun hideSystemBars() {
        val decorView = window.decorView
        decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            )
    }
}
