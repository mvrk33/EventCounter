package com.mvrk.event_counter

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * Does what is tapped in the widgets without starting Flutter, as [CareReceiver] does for reminders: it
 * goes into an inbox, and the app takes it over when it runs. There is an alarm for reminders of new
 * events, and one that does not wake the phone for the new day.
 */
class WidgetReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val pending = goAsync()
        CareReceiver.work.execute {
            try {
                if (intent.action == ACTION_TICK) tick(app, intent)
                refresh(app)
            } catch (e: Exception) {
                Log.w("EventCounter", "Handling a widget failed", e)
            } finally {
                pending.finish()
            }
        }
    }

    private fun tick(context: Context, intent: Intent) {
        val habit = intent.getStringExtra(EXTRA_HABIT) ?: return
        val day = WidgetPlan.dayOf(intent.getStringExtra(EXTRA_DAY)) ?: return
        val now = Instant.now()
        val isNew = files(context).locked {
            readPlan().tick(
                CareReceiver.newId(now.toEpochMilli()), habit, day, LocalDate.now(),
                intent.getBooleanExtra(EXTRA_DONE, true), now
            )?.also(::add) != null
        }
        if (isNew) onChanged?.invoke()
    }

    companion object {
        const val ACTION_TICK = "com.mvrk.event_counter.HABIT_TICK"
        const val EXTRA_HABIT = "habit"
        const val EXTRA_DAY = "day"

        /** What the tap makes of it, so that the same tap twice does not take it back. */
        const val EXTRA_DONE = "done"
        private const val ACTION_ALARM = "com.mvrk.event_counter.WIDGET_ALARM"

        /** The one that flutter_local_notifications uses for events, see notification_service.dart. */
        private const val EVENT_CHANNEL = "event_counter_events"

        /** Called on another thread while the app is open. */
        @Volatile
        var onChanged: (() -> Unit)? = null

        fun files(context: Context) = WidgetFiles(context.noBackupFilesDir)

        fun setPlan(context: Context, json: String) {
            MoreWidgets.takeOver(context, json)
            files(context).replacePlan(json)
            refresh(context)
            NewEventWidgetProvider.drawAll(context)
            EventCounterWidgetProvider.redraw(context)
        }

        fun confirm(context: Context, ids: List<String>) {
            files(context).confirm(ids)
            refresh(context)
        }

        /** Keeps a new event until the app takes it over. [entry] is for the widgets with the next one. */
        fun addEvent(context: Context, item: JSONObject, entry: JSONObject) {
            files(context).add(item)
            try {
                EventCounterWidgetProvider.addToSchedules(context, entry)
                refresh(context)
            } catch (e: RuntimeException) {
                // It is saved all the same.
                Log.w("EventCounter", "Showing a new event failed", e)
            }
            onChanged?.invoke()
        }

        /** Draws the habits and the kinds of [WidgetKind], reminds of new events and sets the alarm for what comes next. */
        fun refresh(context: Context) {
            val now = Instant.now()
            val zone = ZoneId.systemDefault()
            val next = files(context).locked {
                val entries = readInbox()
                val step = QuickReminders.step(entries, now, zone)
                step.show.forEach { remind(context, it) }
                if (step.show.isNotEmpty()) writeInbox(step.entries)
                step.nextTime
            }
            HabitWidgetProvider.drawAll(context)
            MoreWidgets.drawAll(context)
            CareReceiver.setAlarm(context, next, alarmIntent(context, 0), alarmIntent(context, 1))
            setNewDay(context)
        }

        /**
         * Draws them again soon after tomorrow has begun, if there are any. This does not wake the phone:
         * asleep, nobody sees the widget, and a tap before it is drawn again changes nothing.
         */
        fun setNewDay(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val intent = alarmIntent(context, 2)
            if (idsOf(context, HabitWidgetProvider::class.java).isEmpty() && !MoreWidgets.isAny(context)) {
                return alarms.cancel(intent)
            }
            val zone = ZoneId.systemDefault()
            val day = LocalDate.now(zone).plusDays(1)
            alarms.setWindow(
                AlarmManager.RTC, day.atStartOfDay(zone).toInstant().toEpochMilli() + 1000,
                10 * 60 * 1000L, intent
            )
        }

        private fun remind(context: Context, reminder: QuickReminder) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) return
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                // Does nothing if the app has made it already.
                manager.createNotificationChannel(
                    NotificationChannel(
                        EVENT_CHANNEL, "Event Reminders", NotificationManager.IMPORTANCE_HIGH
                    ).apply { description = "Scheduled reminders before your events" }
                )
            }
            manager.notify(
                reminder.id,
                NotificationCompat.Builder(context, EVENT_CHANNEL)
                    .setSmallIcon(R.drawable.ic_notification)
                    .setContentTitle(reminder.title)
                    .setContentText(reminder.body)
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setAutoCancel(true)
                    .setContentIntent(openApp(context))
                    .build()
            )
        }

        fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0,
            Intent(context, AppActivity::class.java)
                .setAction("com.mvrk.event_counter.OPEN")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        /** The small sheet for a new event. */
        fun newEvent(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0,
            Intent(context, QuickEventActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        fun idsOf(context: Context, provider: Class<*>): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, provider))

        private fun alarmIntent(context: Context, code: Int): PendingIntent = PendingIntent.getBroadcast(
            context, code,
            Intent(context, WidgetReceiver::class.java)
                .setAction(ACTION_ALARM)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
