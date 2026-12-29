package com.mvrk.event_counter

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.time.Duration
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Draws the live notifications. From Android 16 on they are also at the top of the screen, unless the
 * user has switched that off, and before that they are ordinary ones that stay. See
 * https://developer.android.com/develop/ui/views/notifications/live-update for what Android asks for.
 */
class LiveNotifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** The events whose notification is on the screen. */
    fun showing(): Set<String> = manager.activeNotifications.mapNotNull { it.tag }
        .filter { it.startsWith(TAG) }.map { it.removePrefix(TAG) }.toSet()

    fun isAllowed(): Boolean = manager.areNotificationsEnabled()

    fun canShow(): Boolean = isAllowed() &&
        (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)

    /** Shows [views] and removes all others. */
    fun update(views: List<LiveView>, now: Instant) {
        for (event in showing() - views.map { it.card.id }.toSet()) manager.cancel(TAG + event, ID)
        if (views.isNotEmpty()) createChannel()
        for (view in views) {
            manager.notify(TAG + view.card.id, ID, notification(view, now))
            // The ordinary one of the same event, from flutter_local_notifications.
            view.card.old?.let(manager::cancel)
        }
    }

    /**
     * The ordinary notification of an event, as notification_service.dart shows it, with the same number
     * and channel: the app changes or removes it like its own.
     */
    fun showRest(rest: LiveRest) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Does nothing if the app has made it already.
            manager.createNotificationChannel(
                NotificationChannel(REST_CHANNEL, "Live Progress", NotificationManager.IMPORTANCE_LOW)
                    .apply { description = "Ongoing countdown progress for your events" }
            )
        }
        val title = rest.title.ifEmpty { context.getString(R.string.live_rest_hidden) }
        manager.notify(
            rest.id,
            NotificationCompat.Builder(context, REST_CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(rest.text)
                .setStyle(
                    NotificationCompat.BigTextStyle().bigText(rest.text).setBigContentTitle(title)
                        .setSummaryText("Event Counter")
                )
                .setProgress(100, rest.progress, false)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setContentIntent(openIntent(rest.event))
                .build()
        )
    }

    private fun notification(view: LiveView, now: Instant) = builder(titleOf(view)).run {
        val text = textOf(view)
        setContentText(text)
        // Without the name, for a lock screen that hides private content.
        setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        setPublicVersion(builder(context.getString(R.string.live_hidden)).build())
        setRequestPromotedOngoing(true)
        setShortCriticalText(
            if (view.isDone) context.getString(R.string.care_done)
            else view.count ?: context.getString(R.string.live_today)
        )
        if (view.hasProgress && Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            setStyle(
                NotificationCompat.ProgressStyle()
                    .setProgressSegments(view.segments.map { NotificationCompat.ProgressStyle.Segment(it) })
                    .setProgress(view.done)
            )
        } else {
            setStyle(NotificationCompat.BigTextStyle().bigText(text))
            if (view.hasProgress) setProgress(view.total, view.done, false)
        }
        // Android 8 and later then remove it without the app. Before that, only the alarm does.
        setTimeoutAfter(Duration.between(now, view.until).toMillis())
        setContentIntent(openIntent(view.card.id))
        setDeleteIntent(intent(LiveReceiver.ACTION_END, view, null))
        view.next?.let { addAction(action(R.string.care_done, LiveReceiver.ACTION_DONE, view, it)) }
        addAction(action(R.string.live_end, LiveReceiver.ACTION_END, view, null))
        build()
    }

    private fun titleOf(view: LiveView) =
        if (view.card.hidden) context.getString(R.string.live_hidden) else view.card.title

    private fun textOf(view: LiveView): String = when {
        view.card.hidden -> context.getString(R.string.live_hidden_text)
        view.next != null -> context.getString(R.string.live_next, view.next)
        view.isDone -> context.getString(R.string.live_done)
        else -> listOf(view.day.format(DAY), view.card.detail).filter { it.isNotEmpty() }.joinToString(" · ")
    }

    private fun builder(title: String) = NotificationCompat.Builder(context, CHANNEL)
        .setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(title)
        .setCategory(NotificationCompat.CATEGORY_EVENT)
        .setOngoing(true)
        .setShowWhen(false)
        .setOnlyAlertOnce(true)
        // For Android 7, which has no channels. Not setSilent, which would put all into one group.
        .setPriority(NotificationCompat.PRIORITY_LOW)

    /** Only what is marked can be ticked, so "Done" needs the phone unlocked, as for reminders. */
    private fun action(label: Int, name: String, view: LiveView, item: String?) =
        NotificationCompat.Action.Builder(0, context.getString(label), intent(name, view, item))
            .setAuthenticationRequired(item != null).build()

    /**
     * The address holds the event, the day and the item, as Android does not tell intents apart by
     * extras. So a button that is pressed just before it changes still means the item it was shown with.
     */
    private fun intent(name: String, view: LiveView, item: String?): PendingIntent =
        PendingIntent.getBroadcast(
            context, ID,
            Intent(context, LiveReceiver::class.java)
                .setAction(name)
                .setData(Uri.fromParts("live", "${view.card.id}/${view.day}", item))
                .putExtra(LiveReceiver.EXTRA_EVENT, view.card.id)
                .putExtra(LiveReceiver.EXTRA_DAY, view.day.toString())
                .putExtra(LiveReceiver.EXTRA_ITEM, item)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    /** Opens the event in the same way as a widget does. */
    private fun openIntent(event: String): PendingIntent = PendingIntent.getActivity(
        context, ID,
        Intent(context, AppActivity::class.java)
            .setAction("com.mvrk.event_counter.OPEN_LIVE:$event")
            .putExtra(EventCounterWidgetProvider.EXTRA_EVENT, event)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // Low is quiet. The lowest one would keep it from the top of the screen.
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL, context.getString(R.string.live_channel), NotificationManager.IMPORTANCE_LOW
            ).apply { description = context.getString(R.string.live_channel_detail) }
        )
    }

    companion object {
        /** The one of the app for its ordinary notifications. */
        private const val REST_CHANNEL = "event_counter_progress"
        private const val CHANNEL = "event_counter_live_day"
        private const val TAG = "live:"
        private const val ID = 1
        private val DAY = DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.ENGLISH)

        /** Whether the user has switched off that these are shown at the top of the screen. */
        fun isPromotionOff(context: Context) = Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA &&
            !NotificationManagerCompat.from(context).canPostPromotedNotifications()

        /** Opens Android's page for that. Returns false if there is none. */
        fun openPromotionSettings(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.BAKLAVA) return false
            return try {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                )
                true
            } catch (_: ActivityNotFoundException) {
                false
            }
        }
    }
}
