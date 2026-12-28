package com.mvrk.event_counter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.format.DateUtils
import androidx.core.app.NotificationCompat
import java.time.Instant
import java.time.ZoneId

/**
 * Draws the care reminders. They all have the same number and differ in their tag, so they cannot
 * meet those of flutter_local_notifications, which have numbers and no tag.
 */
class CareNotifications(private val context: Context, private val zone: ZoneId) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /**
     * Shows [due] with a sound and [lost] without. What is showing already is removed if it no longer
     * counts in [plan], and drawn again if its task differs from that in [before].
     */
    fun update(
        plan: CarePlan, before: CarePlan, due: CarePlan.Due, lost: List<CareReminder>, now: Instant,
    ) {
        val current = plan.current(now, zone)
        val tags = mutableSetOf<String>()
        val changed = mutableListOf<CareReminder>()
        for (active in manager.activeNotifications) {
            val tag = active.tag ?: continue
            if (!tag.startsWith(TASK_TAG)) continue
            val task = tag.removePrefix(TASK_TAG)
            val reminder = current[task]
            if (reminder == null || reminder.snooze != null ||
                reminder.slot != active.notification.extras.getString(EXTRA_SLOT)
            ) {
                manager.cancel(tag, ID)
            } else {
                tags += tag
                if (plan.tasks[task] != before.tasks[task]) changed += reminder
            }
        }
        if (plan.end == null || !plan.endShown) manager.cancel(END_TAG, ID)

        if (due.reminders.isNotEmpty() || due.isEnd || lost.isNotEmpty()) createChannel()
        val quiet = (lost + changed).associateBy { it.task } - due.reminders.map { it.task }.toSet()
        for (reminder in quiet.values + due.reminders) {
            show(plan, reminder, isSilent = reminder.task in quiet)
            tags += TASK_TAG + reminder.task
        }
        if (due.isEnd) showEnd()

        // Android does not remove the frame around the group by itself.
        if (tags.isEmpty()) manager.cancel(GROUP_TAG, ID) else showGroup()
    }

    private fun show(plan: CarePlan, reminder: CareReminder, isSilent: Boolean) {
        val task = plan.tasks[reminder.task] ?: return
        val at = CarePlan.momentOf(reminder.at, zone).toEpochMilli()
        val isToday = DateUtils.isToday(at)
        val time = DateUtils.formatDateTime(
            context, at,
            (if (reminder.isWholeDay) 0 else DateUtils.FORMAT_SHOW_TIME) or
                (if (isToday) 0 else DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH)
        )
        val text = when {
            !reminder.isWholeDay -> context.getString(R.string.care_due_at, time)
            isToday -> context.getString(R.string.care_due_today)
            else -> context.getString(R.string.care_due_since, time)
        }
        val title = when {
            !task.hidden -> "${task.emoji} ${task.title}".trim()
            task.folder != null -> context.getString(R.string.care_hidden_folder, task.folder)
            else -> context.getString(R.string.care_hidden)
        }
        val notification = builder(title, text)
            // Without the name, for a lock screen that hides private content.
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(builder(context.getString(R.string.care_hidden), text).build())
            .setWhen(at)
            .setShowWhen(true)
            .setSilent(isSilent)
            .setGroup(GROUP_TAG)
            .setGroupAlertBehavior(
                if (isSilent) NotificationCompat.GROUP_ALERT_SUMMARY
                else NotificationCompat.GROUP_ALERT_CHILDREN
            )
            .addExtras(Bundle().apply { putString(EXTRA_SLOT, reminder.slot) })
            .setContentIntent(openIntent(reminder.task))
            .addAction(action(CareReceiver.ACTION_DONE, R.string.care_done, reminder, true))
            .addAction(action(CareReceiver.ACTION_SKIP, R.string.care_skip, reminder, true))
            .addAction(action(CareReceiver.ACTION_SNOOZE, R.string.care_snooze, reminder, false))
            .build()
        manager.notify(TASK_TAG + reminder.task, ID, notification)
    }

    private fun showEnd() = manager.notify(
        END_TAG, ID,
        builder(context.getString(R.string.care_end_title), context.getString(R.string.care_end_text))
            .setStyle(
                NotificationCompat.BigTextStyle().bigText(context.getString(R.string.care_end_text))
            )
            .setContentIntent(openIntent(null))
            .build()
    )

    private fun showGroup() = manager.notify(
        GROUP_TAG, ID,
        builder(context.getString(R.string.care_channel), null)
            .setGroup(GROUP_TAG)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setOnlyAlertOnce(true)
            .setContentIntent(openIntent(null))
            .build()
    )

    private fun builder(title: String, text: String?) =
        NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            // The next two are for Android 7, which has no channels.
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_ALL)
            .setAutoCancel(true)

    /** The names of the actions hold the task, as Android does not tell intents apart by extras. */
    private fun openIntent(task: String?): PendingIntent = PendingIntent.getActivity(
        context, ID,
        Intent(context, AppActivity::class.java)
            .setAction("com.mvrk.event_counter.OPEN_CARE:${task.orEmpty()}")
            .putExtra(EXTRA_TASK, task)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun action(name: String, label: Int, reminder: CareReminder, needsUnlock: Boolean) =
        NotificationCompat.Action.Builder(
            0, context.getString(label),
            PendingIntent.getBroadcast(
                context, ID,
                Intent(context, CareReceiver::class.java)
                    .setAction(name)
                    .setData(Uri.fromParts("care", reminder.task, null))
                    .putExtra(EXTRA_TASK, reminder.task)
                    .putExtra(EXTRA_SLOT, reminder.slot)
                    .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        ).setAuthenticationRequired(needsUnlock).build()

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // Android keeps the importance a channel was first created with.
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL, context.getString(R.string.care_channel), NotificationManager.IMPORTANCE_HIGH
            ).apply { description = context.getString(R.string.care_channel_detail) }
        )
    }

    companion object {
        const val EXTRA_TASK = "care_task"
        const val EXTRA_SLOT = "care_slot"
        private const val CHANNEL = "event_counter_care"
        private const val TASK_TAG = "care:"
        private const val GROUP_TAG = "care_group"
        private const val END_TAG = "care_end"
        private const val ID = 1
    }
}
