package com.naseh.app

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges the Flutter auto-capture screen to [NasehNotificationListener]:
 * saves the user's private capture link and opens Android's "notification access" page.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "naseh/capture").setMethodCallHandler { call, result ->
            when (call.method) {
                "setCaptureUrl" -> {
                    NasehNotificationListener.saveUrl(this, call.argument<String>("url"))
                    result.success(true)
                }
                "hasAccess" -> result.success(hasNotificationAccess())
                "openAccessSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasNotificationAccess(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val me = ComponentName(this, NasehNotificationListener::class.java).flattenToString()
        return enabled.split(":").any { it == me }
    }
}
