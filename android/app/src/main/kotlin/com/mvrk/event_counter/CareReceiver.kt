package com.mvrk.event_counter

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.IOException
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.random.Random

/**
 * Shows the care reminders and takes their buttons, without starting Flutter. There is only an alarm
 * for the next reminder; when it goes off, this shows all that is due and sets the next one. Android
 * drops alarms on a restart and some other occasions, listed in the manifest, which also end here.
 */
class CareReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val pending = goAsync()
        work.execute {
            try {
                if (intent.action in RESTARTS) AppIcons.repair(app)
                handle(app, intent)
            } catch (e: Exception) {
                // The notification stays, so the user can press the button again.
                Log.w("EventCounter", "Handling a care reminder failed", e)
            } finally {
                pending.finish()
            }
        }
    }

    private fun handle(context: Context, intent: Intent) {
        val task = intent.getStringExtra(CareNotifications.EXTRA_TASK)
        val slot = intent.getStringExtra(CareNotifications.EXTRA_SLOT)
        val action = intent.action
        if (task != null && slot != null) {
            val now = Instant.now()
            if (action == ACTION_DONE || action == ACTION_SKIP) {
                val time = now.toEpochMilli()
                val tick = CareTick(newId(time), task, slot, action == ACTION_SKIP, time)
                if (files(context).add(tick)) onInboxChanged?.invoke()
            } else if (action == ACTION_TICK || action == ACTION_UNDO) {
                val isChanged = if (action == ACTION_TICK) DueActions.tick(context, task, slot, now)
                    else DueActions.undo(context, task, slot, now)
                if (isChanged) onInboxChanged?.invoke()
                // When it can no longer be taken back. If the phone has stopped the app by then, the widget
                // stays as it is until it is drawn for another reason, and the tap still works.
                Handler(Looper.getMainLooper()).postDelayed({ drawDueLater(context) }, DueActions.MOMENT + 200)
            } else if (action == ACTION_SNOOZE) {
                files(context).locked {
                    val plan = readPlan(ZoneId.systemDefault())
                    writePlan(plan.snoozed(task, slot, now + CarePlan.SNOOZE))
                }
            }
        }
        refresh(context, isRestart = action in RESTARTS)
    }

    companion object {
        const val ACTION_DONE = "com.mvrk.event_counter.CARE_DONE"
        const val ACTION_SKIP = "com.mvrk.event_counter.CARE_SKIP"
        const val ACTION_SNOOZE = "com.mvrk.event_counter.CARE_SNOOZE"

        /** The same as [ACTION_DONE], but of the widget, where it can be taken back for a moment. */
        const val ACTION_TICK = "com.mvrk.event_counter.CARE_TICK"
        const val ACTION_UNDO = "com.mvrk.event_counter.CARE_UNDO"
        private const val ACTION_ALARM = "com.mvrk.event_counter.CARE_ALARM"

        /** After these, Android has also removed the notifications. */
        private val RESTARTS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON",
        )
        private val BACKUP_DELAY = Duration.ofMinutes(15)

        /**
         * Everything about care and the live notifications runs here, one after the other and in the
         * order it was asked for.
         */
        val work: ExecutorService = Executors.newSingleThreadExecutor()

        /** Called on another thread while the app is open. */
        @Volatile
        var onInboxChanged: (() -> Unit)? = null

        fun files(context: Context) = CareFiles(context.noBackupFilesDir)

        /** Sets the alarm again when the app starts, as it is gone after a forced stop. */
        fun refreshLater(context: Context) = work.execute {
            try {
                refresh(context)
            } catch (e: RuntimeException) {
                // The app must start all the same.
                Log.w("EventCounter", "Setting the care reminders again failed", e)
            }
        }

        private fun drawDueLater(context: Context) = work.execute {
            try {
                MoreWidgets.draw(context, WidgetKind.DUE)
            } catch (e: RuntimeException) {
                Log.w("EventCounter", "Drawing the reminders failed", e)
            }
        }

        /** Removes the ticks that the app has saved. */
        fun confirm(context: Context, ids: List<String>) {
            // First, or the widget would show them again until the app sends what is due now.
            DueActions.keep(context, ids)
            files(context).confirm(ids, ZoneId.systemDefault())
        }

        /** Takes over a new plan from the app. */
        fun setPlan(context: Context, json: String) {
            val files = files(context)
            files.locked {
                val before = readPlan(ZoneId.systemDefault())
                replacePlan(json, Instant.now(), ZoneId.systemDefault())
                refresh(context, before = before)
            }
        }

        /** Shows what is due, removes what no longer is, and sets the alarm for the next one. */
        fun refresh(context: Context, isRestart: Boolean = false, before: CarePlan? = null) {
            val now = Instant.now()
            val zone = ZoneId.systemDefault()
            files(context).locked {
                val plan = try {
                    readPlan(zone)
                } catch (e: IOException) {
                    Log.w("EventCounter", "Reading the care plan failed", e)
                    // Try again, as nothing else would.
                    return@locked setAlarm(context, now + BACKUP_DELAY)
                }
                val due = plan.due(now, zone)
                val lost = if (isRestart) plan.lost(now, zone) else emptyList()
                CareNotifications(context, zone).update(due.plan, before ?: plan, due, lost, now)
                try {
                    // After showing them: twice is better than not at all.
                    writePlan(due.plan)
                } catch (e: IOException) {
                    Log.w("EventCounter", "Saving the care plan failed", e)
                }
                setAlarm(context, due.plan.nextTime(now, zone))
            }
            MoreWidgets.draw(context, WidgetKind.DUE)
        }

        fun canBeExact(context: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

        private fun setAlarm(context: Context, time: Instant?) =
            setAlarm(context, time, alarmIntent(context, 0), alarmIntent(context, 1))

        /** Replaces the alarms [exact] and [inexact] by one at [time], or none. */
        fun setAlarm(context: Context, time: Instant?, exact: PendingIntent, inexact: PendingIntent) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            alarms.cancel(exact)
            alarms.cancel(inexact)
            if (time == null) return
            val millis = time.toEpochMilli()
            var backup = time
            if (canBeExact(context)) {
                try {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, exact)
                    // When the user takes back the permission, Android drops exact alarms without a
                    // word. This one stays and takes over. Normally it is replaced before its time.
                    backup = time + BACKUP_DELAY
                } catch (e: SecurityException) {
                    Log.w("EventCounter", "Exact alarms are not allowed", e)
                }
            }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, backup.toEpochMilli(), inexact)
        }

        private fun alarmIntent(context: Context, code: Int): PendingIntent = PendingIntent.getBroadcast(
            context, code,
            Intent(context, CareReceiver::class.java)
                .setAction(ACTION_ALARM)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        fun newId(time: Long) = "$time-" +
            (1..4).map { "0123456789abcdefghijklmnopqrstuvwxyz"[Random.nextInt(36)] }.joinToString("")
    }
}
