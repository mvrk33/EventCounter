package com.mvrk.event_counter

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate

/** One widget on the home screen: how large it is in dp, what it is to show, and where its taps lead. */
class WidgetPlace(
    val context: Context,
    val kind: WidgetKind,
    val id: Int,
    val width: Int,
    val height: Int,
    val today: LocalDate,
    /** The accent, the habits and what is coming up, as the older widgets have it. */
    val plan: WidgetPlan,
    /** Null before the app has sent one. */
    val board: WidgetBoard?,
    /** See [MoreWidgets.choiceOf]. */
    val choice: List<String>?,
) {
    /** How much larger than usual the user wants text. */
    val fontScale = context.resources.configuration.fontScale

    /** Whether the app is locked: then only days, no names, photos or notes. The app sends none either. */
    val isLocked get() = plan.hidden

    /** The accent of the app, on which white can be read. */
    val accent get() = OPAQUE or plan.accent

    fun views(layout: Int) = RemoteViews(context.packageName, layout)

    fun pixels(dp: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, dp, context.resources.displayMetrics).toInt()

    /** The picture with this [name] of assets/fluent. */
    fun picture(name: String, dp: Float): Bitmap? = FluentPictures.named(context, name, pixels(dp))

    // Drawing.

    /** The coloured card with its waves, for the image that all layouts have at the back. */
    fun setCard(views: RemoteViews, color: Int = accent, hasWaves: Boolean = true) =
        views.setImageViewBitmap(R.id.widget_card, WaveCard.bitmap(context, color, width, height, hasWaves))

    /** The night with its stars instead. */
    fun setNight(views: RemoteViews, seed: Int) =
        views.setImageViewBitmap(R.id.widget_card, WidgetArt.night(context, width, height, seed))

    /**
     * Shows [text] in one line, in [usual] sp or smaller, or hides it if it is null or would be too small
     * to read in [room] dp.
     */
    fun setLine(views: RemoteViews, view: Int, text: String?, usual: Float, room: Int = width - 28) {
        val size = text?.let { TextFit.line(it, usual, room, fontScale) }
        views.setViewVisibility(view, if (size == null) View.GONE else View.VISIBLE)
        views.setTextViewText(view, if (size == null) "" else text)
        if (size != null) views.setTextViewTextSize(view, TypedValue.COMPLEX_UNIT_SP, size)
    }

    // Instead of the widget.

    /** If the app has to run first. */
    fun openAppNote() = note(
        context.getString(R.string.widget_open), context.getString(R.string.widget_open_detail), "calendar"
    )

    /** If what was chosen is no longer there, such as "Event deleted". A tap asks again. */
    fun goneNote(title: Int) =
        note(context.getString(title), context.getString(R.string.widget_choose_again), tap = choose())

    /** While the app is locked: at most the number of days, such as "3 days". */
    fun lockedNote(days: String? = null, tap: PendingIntent = openApp()) =
        // Too low for a large number.
        if (days != null && height < 56) {
            note(days, context.getString(R.string.widget_lock_title), "locked", color = LOCKED, tap = tap)
        } else note(
            context.getString(R.string.widget_lock_title), context.getString(R.string.widget_lock_detail),
            "locked", days, LOCKED, tap
        )

    fun note(
        title: String, detail: String? = null, picture: String? = null, number: String? = null,
        color: Int = accent, tap: PendingIntent = openApp(),
    ): RemoteViews {
        val views = views(R.layout.widget_note)
        setCard(views, color)
        // Smaller, if a number would have no words otherwise.
        val (fit, scale) = fitText(fontScale, { NoteFit.of(width, height, it, number != null) }) { it.hasTitle }
        val sp = scale / fontScale
        val image = if (fit.hasPicture) picture?.let { this.picture(it, 34f) } else null
        views.setViewVisibility(R.id.note_picture, if (image == null) View.GONE else View.VISIBLE)
        if (image != null) views.setImageViewBitmap(R.id.note_picture, image)
        val room = width - 24 - if (image == null) 0 else 46
        // For a single line in a low one, in sp.
        fun low(space: Int) = maxOf(9f, (height - 24 - space) / 1.3f) / fontScale
        // Alone, the number says more.
        views.setViewVisibility(R.id.note_title, if (fit.hasTitle) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.note_title, title)
        views.setTextViewTextSize(
            R.id.note_title, TypedValue.COMPLEX_UNIT_SP,
            minOf(TextFit.words(title, 15f * sp, room, fontScale), low(0))
        )
        views.setViewVisibility(
            R.id.note_detail, if (fit.hasDetail && detail != null) View.VISIBLE else View.GONE
        )
        views.setTextViewText(R.id.note_detail, detail)
        views.setTextViewTextSize(R.id.note_detail, TypedValue.COMPLEX_UNIT_SP, 13f * sp)
        setLine(views, R.id.note_number, number, if (fit.hasTitle) 30f * sp else minOf(30f * sp, low(8)), width - 24)
        views.setContentDescription(
            R.id.widget_root, listOfNotNull(title, number, detail).joinToString(". ")
        )
        views.setOnClickPendingIntent(R.id.widget_root, tap)
        return views
    }

    // Taps. Each says what it opens in its action, as Android does not tell intents apart by extras, and
    // has the number of the widget, so that two of a kind with other choices do not mix up.

    fun openApp(): PendingIntent = open("app") {}

    /** The page of an event, or of a milestone if [event] is the id of one, as in [ComingEntry]. */
    fun openEvent(event: String): PendingIntent =
        open("event/$event") { putExtra(EventCounterWidgetProvider.EXTRA_EVENT, event) }

    fun openReminder(task: String): PendingIntent =
        open("reminder/$task") { putExtra(CareNotifications.EXTRA_TASK, task) }

    /** One of those in widget_pages.dart: "folder/<id>", "great/<id>", "sky", "today", "discover", "reminders". */
    fun openPage(page: String): PendingIntent = open("page/$page") { putExtra(EXTRA_PAGE, page) }

    /** The small sheet for a new event over the home screen. */
    fun newEvent(): PendingIntent = WidgetReceiver.newEvent(context)

    /** The page for the choice of this widget. */
    fun choose(): PendingIntent = PendingIntent.getActivity(
        context, id,
        Intent(context, WidgetChoiceActivity::class.java)
            .setAction("$ACTION:choose")
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun open(what: String, extras: Intent.() -> Unit) = PendingIntent.getActivity(
        context, id,
        Intent(context, AppActivity::class.java)
            // Not in the data, which Flutter would take for a page of its own.
            .setAction("$ACTION:$what")
            .apply(extras)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    companion object {
        /** The page that a tap opens in the app, see [openPage]. */
        const val EXTRA_PAGE = "widget_page"
        const val OPAQUE = 0xFF000000.toInt()

        /** The ground of what has no colour of its own, or may not show it. */
        const val LOCKED = 0xFF4C5561.toInt()
        private const val ACTION = "com.mvrk.event_counter.WIDGET"
    }
}

/** What [WidgetPlace.note] has room for, in dp. */
data class NoteFit(val hasTitle: Boolean, val hasPicture: Boolean, val hasDetail: Boolean) {
    companion object {
        fun of(width: Int, height: Int, fontScale: Float, hasNumber: Boolean): NoteFit {
            val number = if (hasNumber) 8 + 38 * fontScale else 0f
            // Narrow, the words need two lines each.
            val lines = if (width < 220 * fontScale) 2 else 1
            val title = 20 * fontScale * lines
            val room = height - 24 - number
            return NoteFit(
                hasTitle = !hasNumber || room >= title,
                hasPicture = width >= 200 && room >= 34,
                hasDetail = width >= 100 && room >= title + 18 * fontScale * lines,
            )
        }
    }
}

/** How large text can be, worked out without the phone: a letter is about so wide as this. */
object TextFit {
    private const val LETTER = 0.57f

    /** Smaller than this in sp, or in dp for those who want it larger, nobody reads it. */
    private const val SMALLEST = 9.5f

    /** For one line in [room] dp. Null if it does not fit. */
    fun line(text: String, usual: Float, room: Int, fontScale: Float): Float? {
        if (text.isEmpty()) return null
        val fitting = room / (text.length * LETTER) / fontScale
        return if (fitting * fontScale < SMALLEST) null else fitting.coerceAtMost(usual)
    }

    /** For several lines, so that no word is broken. */
    fun words(text: String, usual: Float, room: Int, fontScale: Float): Float =
        (room / ((text.split(" ").maxOf { it.length }.coerceAtLeast(1)) * 0.62f) / fontScale)
            .coerceAtMost(usual)
}
