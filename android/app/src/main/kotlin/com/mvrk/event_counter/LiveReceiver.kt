package com.mvrk.event_counter

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import java.io.IOException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * Starts, changes and ends the live notifications without starting Flutter, in the same way as
 * [CareReceiver] does with reminders: there is one alarm for when something changes next, and what
 * Android sends after a restart, an update and changes of the clock ends here too.
 */
class LiveReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val pending = goAsync()
        CareReceiver.work.execute {
            try {
                handle(app, intent)
            } catch (e: Exception) {
                // The notification stays, so the user can press the button again.
                Log.w("EventCounter", "Handling a live notification failed", e)
            } finally {
                pending.finish()
            }
        }
    }

    private fun handle(context: Context, intent: Intent) {
        val event = intent.getStringExtra(EXTRA_EVENT)
        val day = LivePlan.dayOf(intent.getStringExtra(EXTRA_DAY))
        val item = intent.getStringExtra(EXTRA_ITEM)
        val files = files(context)
        if (event != null && item != null && intent.action == ACTION_DONE) {
            val time = System.currentTimeMillis()
            files.add(LiveTick(CareReceiver.newId(time), event, item, time))
        } else if (event != null && day != null && intent.action == ACTION_END) {
            files.locked { writePlan(readPlan().ended(event, day)) }
        } else if (event != null && intent.action == ACTION_AWAY) {
            files.locked { writePlan(readPlan().putAway(event, intent.getStringExtra(EXTRA_DAY).orEmpty())) }
        }
        refresh(context)
        if (event != null) onChanged?.invoke()
    }

    companion object {
        const val ACTION_DONE = "com.mvrk.event_counter.LIVE_DONE"

        /**
         * For "End" and for swiping it away, which Android also reports when its time is over. It does not
         * when it removes one for another reason, such as a forced stop, and then it is shown again.
         */
        const val ACTION_END = "com.mvrk.event_counter.LIVE_END"

        /** For swiping away an ordinary one, which Android allows since version 14. */
        const val ACTION_AWAY = "com.mvrk.event_counter.LIVE_AWAY"
        const val EXTRA_EVENT = "live_event"
        const val EXTRA_DAY = "live_day"
        const val EXTRA_ITEM = "live_item"
        private const val ACTION_ALARM = "com.mvrk.event_counter.LIVE_ALARM"
        private val RETRY = Duration.ofMinutes(15)

        /** Called on another thread while the app is open, after a button was pressed. */
        @Volatile
        var onChanged: (() -> Unit)? = null

        fun files(context: Context) = LiveFiles(context.noBackupFilesDir)

        /** Takes over new cards from the app, and answers as [answer]. */
        fun setCards(context: Context, json: String): Map<String, List<String>> = files(context).locked {
            replaceCards(json)
            answer(refresh(context))
        }

        fun start(context: Context, event: String): Map<String, List<String>> = files(context).locked {
            writePlan(readPlan().started(event, LocalDate.now()))
            answer(refresh(context))
        }

        fun end(context: Context, event: String): Map<String, List<String>> = files(context).locked {
            writePlan(readPlan().ended(event, LocalDate.now()))
            answer(refresh(context))
        }

        /** The events that are shown now, and those that were ended today. */
        private fun answer(step: LivePlan.Step?): Map<String, List<String>> {
            val today = LocalDate.now()
            return mapOf(
                "running" to step?.show.orEmpty().map { it.card.id },
                "ended" to step?.plan?.states.orEmpty()
                    .filter { it.ended && it.day == today }.map { it.event },
            )
        }

        /** Brings what is on the screen in line with the plan, and sets the next alarm. */
        private fun refresh(context: Context): LivePlan.Step? {
            val now = Instant.now()
            val zone = ZoneId.systemDefault()
            val notifications = LiveNotifications(context)
            return files(context).locked {
                val plan = try {
                    readPlan()
                } catch (e: IOException) {
                    Log.w("EventCounter", "Reading the live notifications failed", e)
                    // Try again, as nothing else would.
                    setAlarm(context, now + RETRY)
                    return@locked null
                }
                val step = plan.step(now, zone, notifications.canShow(), notifications.isAllowed())
                notifications.update(step.show, now)
                notifications.keep(step.keeps)
                try {
                    writePlan(step.plan)
                } catch (e: IOException) {
                    Log.w("EventCounter", "Saving the live notifications failed", e)
                }
                setAlarm(context, step.nextTime)
                step
            }
        }

        private fun setAlarm(context: Context, time: Instant?) =
            CareReceiver.setAlarm(context, time, alarmIntent(context, 0), alarmIntent(context, 1))

        private fun alarmIntent(context: Context, code: Int): PendingIntent = PendingIntent.getBroadcast(
            context, code,
            Intent(context, LiveReceiver::class.java)
                .setAction(ACTION_ALARM)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
