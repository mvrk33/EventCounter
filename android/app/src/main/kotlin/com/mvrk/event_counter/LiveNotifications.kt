package com.mvrk.event_counter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.IconCompat
import java.time.Duration
import java.time.Instant

/**
 * Shows the live notifications, and the ordinary ones of the days before. From Android 16 on the live ones
 * are also at the top of the screen, unless the user has switched that off. For that they must be drawn by
 * Android, see https://developer.android.com/develop/ui/views/notifications/live-update. All others are
 * the coloured card of [LiveCardViews].
 */
class LiveNotifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val isPromoted = Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA && !isPromotionOff(context)

    /** The events whose notification is on the screen. */
    fun showing(): Set<String> = manager.activeNotifications.mapNotNull { it.tag }
        .filter { it.startsWith(TAG) }.map { it.removePrefix(TAG) }.toSet()

    fun isAllowed(): Boolean = manager.areNotificationsEnabled()

    fun canShow(): Boolean = isAllowed() &&
        (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)

    /** Shows [views] and removes all others. */
    fun update(views: List<LiveView>, now: Instant) {
        val shown = shown()
        for (event in showing() - views.map { it.card.id }.toSet()) manager.cancel(TAG + event, ID)
        if (views.isNotEmpty()) createChannel()
        for (view in views) {
            val face = LiveFace.of(view)
            val state = stateOf(face, "$isPromoted ${view.day} ${view.until}")
            if (shown[TAG + view.card.id to ID] != state) {
                manager.notify(TAG + view.card.id, ID, notification(view, face, state, now))
            }
            // The ordinary one of the same event.
            view.card.old?.let(manager::cancel)
        }
    }

    /** Shows the ordinary notifications [all], with the numbers the app knows them by, and removes others. */
    fun keep(all: List<LiveKept>) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (all.isNotEmpty()) manager.createNotificationChannel(
                NotificationChannel(REST_CHANNEL, "Live Progress", NotificationManager.IMPORTANCE_LOW)
                    .apply { description = "Ongoing countdown progress for your events" }
            )
            val wanted = all.map { it.keep.card.old }.toSet()
            manager.activeNotifications
                .filter { it.tag == null && it.notification.channelId == REST_CHANNEL && it.id !in wanted }
                .forEach { manager.cancel(it.id) }
        }
        val shown = shown()
        for (kept in all) {
            val number = kept.keep.card.old ?: continue
            val face = LiveFace.of(kept)
            val state = stateOf(face, kept.key)
            if (shown[null to number] == state) continue
            manager.notify(number, ordinary(kept, face, state))
        }
    }

    /**
     * Those on the screen with what they show, so that one that says the same is not sent again: Android
     * drops some if there are too many at a time.
     */
    private fun shown(): Map<Pair<String?, Int>, String?> =
        manager.activeNotifications.associate { (it.tag to it.id) to it.notification.extras.getString(EXTRA_STATE) }

    private fun stateOf(face: LiveFace, more: String): String {
        val screen = context.resources.configuration
        // Not the words themselves, which other apps with access to notifications have no need of twice.
        return "${face.hashCode()} $more ${screen.fontScale} ${screen.densityDpi} ${screen.smallestScreenWidthDp}"
    }

    private fun ordinary(kept: LiveKept, face: LiveFace, state: String): Notification {
        val pictures = LivePictures(context, face.look)
        return builder(REST_CHANNEL, face, pictures, state).run {
            setDeleteIntent(intent(LiveReceiver.ACTION_AWAY, face.event, kept.key, null))
            setCard(face, pictures, face.next?.let { intent(LiveReceiver.ACTION_DONE, face.event, kept.key, it) }, null)
            build()
        }
    }

    private fun notification(view: LiveView, face: LiveFace, state: String, now: Instant): Notification {
        val pictures = LivePictures(context, face.look)
        return builder(CHANNEL, face, pictures, state).run {
            // Android 8 and later then remove it without the app. Before that, only the alarm does.
            setTimeoutAfter(Duration.between(now, view.until).toMillis())
            val day = view.day.toString()
            val end = intent(LiveReceiver.ACTION_END, face.event, day, null)
            setDeleteIntent(end)
            val next = face.next?.let { intent(LiveReceiver.ACTION_DONE, face.event, day, it) }
            if (isPromoted) {
                setRequestPromotedOngoing(true)
                setShortCriticalText(face.chip)
                setLargeIcon(pictures.tile(face.hasMedal && face.bar != null))
                if (face.bar != null) {
                    // Says what the bar counts.
                    setSubText(face.bar.words)
                    setStyle(
                        NotificationCompat.ProgressStyle()
                            .setProgressSegments(face.bar.segments.map {
                                NotificationCompat.ProgressStyle.Segment(it).setColor(pictures.color)
                            })
                            .setProgressTrackerIcon(IconCompat.createWithBitmap(pictures.tracker()))
                            .setProgress(face.bar.done)
                    )
                } else {
                    setStyle(NotificationCompat.BigTextStyle().bigText(face.text))
                }
                addButtons(face, next, end)
            } else {
                setCard(face, pictures, next, end)
            }
            build()
        }
    }

    private fun NotificationCompat.Builder.setCard(
        face: LiveFace, pictures: LivePictures, next: PendingIntent?, end: PendingIntent?,
    ) {
        val views = LiveCardViews(context, face, pictures)
        setCustomContentView(views.folded())
        if (LiveCardViews.isFramed) {
            setStyle(NotificationCompat.DecoratedCustomViewStyle())
            setCustomBigContentView(views.opened(null, null, null))
            addButtons(face, next, end)
        } else {
            setCustomBigContentView(views.opened(next, shareIntent(face), end))
        }
    }

    /** Only what is marked can be ticked, so that needs the phone unlocked, as for reminders. */
    private fun NotificationCompat.Builder.addButtons(face: LiveFace, next: PendingIntent?, end: PendingIntent?) {
        if (next != null) {
            addAction(
                NotificationCompat.Action.Builder(0, face.nextLabel, next).setAuthenticationRequired(true).build()
            )
        }
        shareIntent(face)?.let { addAction(0, context.getString(R.string.live_share), it) }
        if (end != null) addAction(0, context.getString(R.string.live_end), end)
    }

    /** For both kinds. On a lock screen that hides private content, nothing tells which event it is. */
    private fun builder(channel: String, face: LiveFace, pictures: LivePictures, state: String) =
        plain(channel, face.title, pictures)
            .setContentText(face.text)
            .setContentIntent(openIntent(face.event))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(
                plain(
                    channel,
                    context.getString(if (channel == CHANNEL) R.string.live_hidden else R.string.live_rest_hidden),
                    LivePictures(context, null)
                ).build()
            )
            .addExtras(Bundle().apply { putString(EXTRA_STATE, state) })

    private fun plain(channel: String, title: String, pictures: LivePictures) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(pictures.smallIcon)
            .setColor(pictures.color)
            .setContentTitle(title)
            .setCategory(NotificationCompat.CATEGORY_EVENT)
            .setOngoing(true)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            // For Android 7, which has no channels. Not setSilent, which would put all into one group.
            .setPriority(NotificationCompat.PRIORITY_LOW)

    /**
     * The address holds the event, the day and the item, as Android does not tell intents apart by
     * extras. So a button that is pressed just before it changes still means the item it was shown with.
     */
    private fun intent(name: String, event: String, day: String, item: String?): PendingIntent =
        PendingIntent.getBroadcast(
            context, ID,
            Intent(context, LiveReceiver::class.java)
                .setAction(name)
                .setData(Uri.fromParts("live", "$event/$day", item))
                .putExtra(LiveReceiver.EXTRA_EVENT, event)
                .putExtra(LiveReceiver.EXTRA_DAY, day)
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

    /** Opens the page of the app for its card. None while it is locked, as nothing says what is shared. */
    private fun shareIntent(face: LiveFace) = if (face.isHidden) null else openIntent(SHARE_MARK + face.event)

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
        private const val EXTRA_STATE = "event_counter.state"

        /** As shareMark in care_reminders_provider.dart. */
        private const val SHARE_MARK = "share:"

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
