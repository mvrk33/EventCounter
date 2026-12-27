package com.mvrk.event_counter

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONException
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.concurrent.thread

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "event_counter/app"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pinWidget" -> result.success(requestPinWidget(this))
                "scheduledMinuteOfDay" -> result.success(scheduledMinuteOfDay(call.arguments as Int))
                "rearmNotifications" -> rearmNotifications { result.success(null) }
                "moveToBackground" -> result.success(moveTaskToBack(true))
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Sets the alarms of all scheduled notifications again, as the plugin does after an update.
     * In the background, because there can be hundreds.
     */
    private fun rearmNotifications(done: () -> Unit) = thread {
        try {
            ScheduledNotificationBootReceiver()
                .onReceive(applicationContext, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
        } catch (e: RuntimeException) {
            Log.w("EventCounter", "Setting the alarms again failed", e)
        }
        runOnUiThread(done)
    }

    /** The local time of day of a daily notification, from flutter_local_notifications' storage. */
    private fun scheduledMinuteOfDay(id: Int): Int? = try {
        val stored = getSharedPreferences("scheduled_notifications", MODE_PRIVATE)
            .getString("scheduled_notifications", null)
        val all = JSONArray(stored ?: "[]")
        (0 until all.length()).map(all::getJSONObject).firstOrNull { it.optInt("id") == id }?.let {
            val time = if (it.has("scheduledDateTime")) {
                LocalDateTime.parse(it.getString("scheduledDateTime"))
                    .atZone(ZoneId.of(it.getString("timeZoneName")))
            } else {
                // Version 1.0.1 repeated from the moment the reminder was set.
                Instant.ofEpochMilli(it.getLong("calledAt")).atZone(ZoneId.systemDefault())
            }
            val local = time.withZoneSameInstant(ZoneId.systemDefault())
            local.hour * 60 + local.minute
        }
    } catch (_: JSONException) {
        null
    } catch (_: DateTimeException) {
        null
    }

    private fun requestPinWidget(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        val appWidgetManager = context.getSystemService(AppWidgetManager::class.java)
        val provider = ComponentName(context, EventCounterLargeWidgetProvider::class.java)

        if (!appWidgetManager.isRequestPinAppWidgetSupported) {
            return false
        }
        return appWidgetManager.requestPinAppWidget(provider, null, null)
    }
}
