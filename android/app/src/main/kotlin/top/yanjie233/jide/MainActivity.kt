package top.yanjie233.jide

import android.appwidget.AppWidgetManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jide/glass")
            .setMethodCallHandler { call, result ->
                if (call.method == "supported") {
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jide/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pinWidget" -> {
                        try {
                            result.success(pinWidget())
                        } catch (_: IllegalStateException) {
                            result.success(false)
                        } catch (_: SecurityException) {
                            result.success(false)
                        }
                    }
                    "openBatterySettings" -> result.success(openBatterySettings())
                    else -> result.notImplemented()
                }
            }
    }

    private fun pinWidget(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(this)
        if (!manager.isRequestPinAppWidgetSupported) return false
        val provider = ComponentName(this, JideWidgetProvider::class.java)
        val preview = JideWidgetProvider.createViews(this, HomeWidgetPlugin.getData(this))
        val extras = android.os.Bundle().apply {
            putParcelable(AppWidgetManager.EXTRA_APPWIDGET_PREVIEW, preview)
        }
        // A true result means the launcher accepted the request; the user still confirms it.
        return manager.requestPinAppWidget(provider, extras, null)
    }

    private fun openBatterySettings(): Boolean {
        val appDetails = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:$packageName"),
        )
        // Opening this list lets the user choose. It does not request an exemption.
        val intents = listOf(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            appDetails,
        )
        for (intent in intents) {
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Some device vendors only expose app details.
            } catch (_: SecurityException) {
                // Fall back to the next settings screen.
            }
        }
        return false
    }
}
