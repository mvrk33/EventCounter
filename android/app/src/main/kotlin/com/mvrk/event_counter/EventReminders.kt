package com.mvrk.event_counter

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.time.DateTimeException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.concurrent.thread

/**
 * Corrects the list in which flutter_local_notifications keeps what is scheduled: the reminders of
 * events, and the daily ones. The plugin sets all alarms of the list again, whatever has changed.
 */
object ScheduledList {
    /** What the app writes for a reminder that comes every day, see notification_service.dart. */
    private const val DAILY = "daily"
    private val EVENT = Regex("""^(\d{4}-\d\d-\d\d)\|""")
    private val MAX_DELAY: Duration = Duration.ofHours(2)

    class Result(val json: String, val dropped: List<Int>)

    /**
     * [json] as it should be [now]:
     * - Times are what the clock says, so they follow the phone to another [zone]. Those of versions up
     *   to 1.6.0 are in UTC and stay as they are until the app replaces them.
     * - What is about a day that has passed is dropped: Android would show it at once.
     * - A daily one that is long past waits for its next time.
     * - Exact alarms are used if they are allowed, or the plugin would throw the reminder away.
     *
     * Throws a [JSONException] if it is not a list.
     */
    fun corrected(json: String, now: Instant, zone: ZoneId, canBeExact: Boolean): Result {
        val list = JSONArray(json)
        val kept = JSONArray()
        val dropped = mutableListOf<Int>()
        for (i in 0 until list.length()) {
            val item = list.optJSONObject(i)
            if (item == null || correct(item, now, zone, canBeExact)) kept.put(list.get(i))
            else dropped += item.optInt("id")
        }
        return Result(kept.toString(), dropped)
    }

    class Later(val json: String, val time: Instant, val isExact: Boolean)

    /**
     * [json] with the daily reminder [id] a day later, if its next time is on [day]. Null if it is not,
     * or if there is none. The plugin itself always takes the very next time.
     *
     * Throws a [JSONException] if [json] is not a list.
     */
    fun without(json: String, id: Int, day: LocalDate, zone: ZoneId): Later? {
        val list = JSONArray(json)
        val item = (0 until list.length()).mapNotNull(list::optJSONObject)
            .firstOrNull { it.optInt("id") == id && it.has("matchDateTimeComponents") } ?: return null
        return try {
            val clock = LocalDateTime.parse(item.getString("scheduledDateTime"))
            val place = ZoneId.of(item.getString("timeZoneName"))
            if (clock.atZone(place).withZoneSameInstant(zone).toLocalDate() != day) return null
            val later = clock.plusDays(1)
            item.put("scheduledDateTime", DateTimeFormatter.ISO_LOCAL_DATE_TIME.format(later))
            Later(
                list.toString(), later.atZone(place).toInstant(),
                item.optString("scheduleMode") == "exactAllowWhileIdle"
            )
        } catch (_: DateTimeException) {
            null
        }
    }

    /** Returns false if [item] is not needed any more. */
    private fun correct(item: JSONObject, now: Instant, zone: ZoneId, canBeExact: Boolean): Boolean {
        if (item.optString("scheduleMode") in listOf("exactAllowWhileIdle", "inexactAllowWhileIdle")) {
            item.put("scheduleMode", if (canBeExact) "exactAllowWhileIdle" else "inexactAllowWhileIdle")
        }
        try {
            val payload = item.optString("payload")
            val eventDay = EVENT.find(payload)?.let { LocalDate.parse(it.groupValues[1]) }
            var clock = LocalDateTime.parse(item.getString("scheduledDateTime"))
            var place = ZoneId.of(item.getString("timeZoneName"))
            if (eventDay != null || payload == DAILY) {
                place = zone
                item.put("timeZoneName", zone.id)
            }
            fun moment() = clock.atZone(place).toInstant()
            if (item.has("matchDateTimeComponents")) {
                if (moment().isBefore(now - MAX_DELAY)) {
                    clock = now.atZone(place).toLocalDate().atTime(clock.toLocalTime())
                    if (moment().isBefore(now)) clock = clock.plusDays(1)
                    item.put("scheduledDateTime", DateTimeFormatter.ISO_LOCAL_DATE_TIME.format(clock))
                }
                return true
            }
            // The old texts say "today" and "in 2 days", which is wrong from the next day on.
            val lastDay = eventDay ?: moment().atZone(zone).toLocalDate()
            return moment().isAfter(now) || !lastDay.isBefore(now.atZone(zone).toLocalDate())
        } catch (_: JSONException) {
        } catch (_: DateTimeException) {
        }
        // Not known here, so it is left to the plugin.
        return true
    }
}

/** Sets the alarms for the reminders of events and the daily ones, without starting Flutter. */
class EventReminders : BroadcastReceiver() {

    /** Not in the background: the plugin changes its list on this thread too. */
    override fun onReceive(context: Context, intent: Intent) {
        // Without that permission Android has dropped the exact alarms, and nothing else tells.
        if (intent.action == ACTION_CHECK && CareReceiver.canBeExact(context)) return
        try {
            save(context, stored(context), corrected(context))
            setAlarms(context)
        } catch (e: RuntimeException) {
            Log.w(TAG, "Setting the reminders again failed", e)
        }
    }

    companion object {
        private const val TAG = "EventCounter"
        private const val ACTION_CHECK = "com.mvrk.event_counter.CHECK_REMINDERS"

        /** Of flutter_local_notifications, for both the file and the entry in it. */
        const val LIST = "scheduled_notifications"

        /**
         * Leaves out the daily reminder [id] on [day]. It goes on the day after, also if the app is not
         * opened. Must run on the main thread, where the plugin changes its list.
         */
        fun skip(context: Context, id: Int, day: LocalDate) {
            val later = try {
                ScheduledList.without(stored(context) ?: return, id, day, ZoneId.systemDefault()) ?: return
            } catch (e: JSONException) {
                Log.w(TAG, "The list of reminders cannot be read", e)
                return
            }
            // The alarm that the plugin has set, so this one takes its place.
            val alarm = alarmOf(context, id) ?: return
            list(context).edit().putString(LIST, later.json).apply()
            val alarms = context.getSystemService(AlarmManager::class.java)
            val millis = later.time.toEpochMilli()
            if (later.isExact && CareReceiver.canBeExact(context)) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, alarm)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, alarm)
            }
        }

        /** The one of the plugin for the reminder [id], or null if it has set none. */
        private fun alarmOf(context: Context, id: Int): PendingIntent? = PendingIntent.getBroadcast(
            context, id, Intent(context, ScheduledNotificationReceiver::class.java),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )

        /** What [onReceive] does, while the app runs. In the background, because there can be hundreds. */
        fun refresh(context: Context, done: () -> Unit) {
            val main = Handler(Looper.getMainLooper())
            thread {
                val before = stored(context)
                val after = attempt { corrected(context) }
                main.post {
                    attempt { save(context, before, after) }
                    thread {
                        attempt { setAlarms(context) }
                        main.post(done)
                    }
                }
            }
        }

        private fun <T> attempt(action: () -> T): T? = try {
            action()
        } catch (e: RuntimeException) {
            Log.w(TAG, "Setting the reminders again failed", e)
            null
        }

        private fun list(context: Context): SharedPreferences =
            context.getSharedPreferences(LIST, Context.MODE_PRIVATE)

        private fun stored(context: Context): String? = list(context).getString(LIST, null)

        private fun corrected(context: Context): ScheduledList.Result? = try {
            stored(context)?.let {
                ScheduledList.corrected(
                    it, Instant.now(), ZoneId.systemDefault(), CareReceiver.canBeExact(context)
                )
            }
        } catch (e: JSONException) {
            Log.w(TAG, "The list of reminders cannot be read", e)
            null
        }

        /** Unless the plugin has changed the list since [before] was read. */
        private fun save(context: Context, before: String?, after: ScheduledList.Result?) {
            if (after == null || stored(context) != before) return
            val alarms = context.getSystemService(AlarmManager::class.java)
            for (id in after.dropped) alarmOf(context, id)?.let(alarms::cancel)
            list(context).edit().putString(LIST, after.json).apply()
        }

        private fun setAlarms(context: Context) {
            ScheduledNotificationBootReceiver()
                .onReceive(context, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
            setCheck(context)
        }

        /**
         * When the user takes back the permission for exact alarms, Android drops them without a word.
         * This inexact one stays. It comes once a day, soon after the time for events.
         */
        private fun setCheck(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val check = PendingIntent.getBroadcast(
                context, 0,
                Intent(context, EventReminders::class.java).setAction(ACTION_CHECK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val isNeeded = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                CareReceiver.canBeExact(context) && (stored(context) ?: "[]") != "[]"
            if (!isNeeded) return alarms.cancel(check)
            val zone = ZoneId.systemDefault()
            var next = LocalDate.now(zone).atTime(9, 15).atZone(zone)
            if (!next.toInstant().isAfter(Instant.now())) next = next.plusDays(1)
            alarms.setInexactRepeating(
                AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), AlarmManager.INTERVAL_DAY, check
            )
        }
    }
}
