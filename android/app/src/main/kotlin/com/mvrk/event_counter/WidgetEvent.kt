package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** How far away an event is: "72" and "days". */
data class EventDays(
    val number: Int, val unit: String, val day: LocalDate, val isToday: Boolean, val isPast: Boolean,
) {
    /** "72 days", or "Today". */
    val text get() = if (isToday) "Today" else "$number $unit"

    /** "in 72 days", "today", or "72 days ago". */
    val sentence get() = if (isToday) "today" else if (isPast) "$text ago" else "in $text"
}

/** An event for the widgets that show some of them, see widget_events.dart. */
data class WidgetEvent(
    val id: String,
    val first: LocalDate,
    val repeats: String = "once",
    /** Whether it counts up from its first day, although it repeats. */
    val isUp: Boolean = false,
    /** "days", or the largest of "months" and "years" that is not zero. */
    val unit: String = "days",
    /** Empty while the app is locked, as is all that follows. */
    val title: String = "",
    /** Dark enough for white words. */
    val color: Int? = null,
    val picture: String = "",
    val emoji: String = "",
    /** A death or a hard time: nothing to celebrate. */
    val isCalm: Boolean = false,
) {
    val isReminder get() = id.startsWith(ComingEntry.REMINDER)

    fun on(today: LocalDate): EventDays {
        val day = if (isUp) first else WidgetSchedule.nextDay(first, repeats, today)
        val isPast = day.isBefore(today)
        val (number, unit) = if (isPast) WidgetSchedule.count(day, today, unit)
            else WidgetSchedule.count(today, day, unit)
        return EventDays(number, if (number == 1) unit.removeSuffix("s") else unit, day, day == today, isPast)
    }

    companion object {
        fun parse(json: JSONObject?): WidgetEvent? = WidgetEvent(
            id = json?.optString("i")?.ifEmpty { null } ?: return null,
            first = WidgetPlan.dayOf(json.optString("d")) ?: return null,
            repeats = json.optString("r"),
            isUp = json.optBoolean("up"),
            unit = json.optString("n", "days"),
            title = json.optString("t"),
            color = if (json.has("c")) json.optInt("c") else null,
            picture = json.optString("p"),
            emoji = json.optString("e"),
            isCalm = json.optBoolean("q"),
        )

        fun all(list: JSONArray?): List<WidgetEvent> = if (list == null) emptyList()
            else (0 until list.length()).mapNotNull { parse(list.optJSONObject(it)) }

        /** Those of [events] that are ahead of [today], the next one first. Of one day, in their order. */
        fun ahead(events: List<WidgetEvent>, today: LocalDate): List<WidgetEvent> = events
            // Also a wedding that counts up comes back every year.
            .map { it.copy(isUp = false) }
            .map { it to it.on(today) }
            .filterNot { (_, days) -> days.isPast }
            .sortedBy { (_, days) -> days.day }
            .map { it.first }

        /**
         * What comes next, for a widget that moves on by itself. With those that were added in a widget
         * since the app has run, and only from the [plan] if there is no [board] yet. Null if the app has
         * sent neither.
         */
        fun next(board: WidgetBoard?, plan: WidgetPlan, today: LocalDate): List<WidgetEvent>? {
            val sent = board?.json?.optJSONArray("next")?.let(::all)
            if (sent == null && !plan.isKnown) return null
            val known = sent.orEmpty().map { it.id }.toSet()
            val others = plan.rows
                .filter { !it.isReminder && it.id == it.event && it.id !in known }
                .filter { sent == null || it.order == Int.MAX_VALUE }
                .map {
                    if (plan.hidden) WidgetEvent(it.id, it.first, it.repeats, unit = plan.unit)
                    else WidgetEvent(
                        it.id, it.first, it.repeats, unit = plan.unit, title = it.title, color = it.color,
                        picture = it.picture, emoji = it.emoji
                    )
                }
            return ahead(sent.orEmpty() + others, today)
        }
    }
}

/** What was chosen, as the app sent it: with its board, or before that with the [list] to choose from. */
fun WidgetPlace.chosen(list: String, id: String): JSONObject? =
    board?.of(id)?.json ?: choices(list)?.find { it.optString("i") == id }?.optJSONObject("w")

/** The first one to choose from, for one that moves on by itself before it has a board. */
fun WidgetPlace.firstOf(list: String): JSONObject? = choices(list)?.firstOrNull()?.optJSONObject("w")

/** Whether the app has said since that [id] is not there any more. While it is locked, nobody knows. */
fun WidgetPlace.isGone(list: String, id: String): Boolean =
    !isLocked && choices(list) != null && chosen(list, id) == null

/** Null if the app has not sent any. */
private fun WidgetPlace.choices(list: String): List<JSONObject>? =
    MoreWidgets.files(context).read(BoardFiles.CHOICES, isLocked)?.json?.optJSONArray(list)
        ?.let { all -> (0 until all.length()).mapNotNull(all::optJSONObject) }

/** Instead of what was chosen, if it is not here. */
fun WidgetPlace.missing(list: String, id: String?, gone: Int): RemoteViews = when {
    isLocked -> lockedNote()
    id != null && isGone(list, id) -> goneNote(gone)
    else -> openAppNote()
}

/** The colour of the card of [event], also if the app has not sent any. */
fun WidgetPlace.colorOf(event: WidgetEvent) = event.color?.let { WidgetPlace.OPAQUE or it } ?: accent

fun WidgetPlace.open(event: WidgetEvent) =
    if (event.isReminder) openReminder(event.id.removePrefix(ComingEntry.REMINDER)) else openEvent(event.id)

/**
 * What [of] says of the largest text with which it [isEnough], and that scale: the one of the user, or a
 * smaller one if a widget has no room for it. A number without its name would help nobody.
 */
fun <T> fitText(fontScale: Float, of: (Float) -> T, isEnough: (T) -> Boolean): Pair<T, Float> {
    val scales = listOf(fontScale) + listOf(1.6f, 1.3f, 1f).filter { it < fontScale }
    val fits = scales.map { of(it) to it }
    return fits.find { isEnough(it.first) } ?: fits.last()
}

/**
 * A name in one line of [room] dp. A long one is a little smaller, and then cut off by the layout: unlike
 * with [WidgetPlace.setLine] it always stays. Null hides it. [scale] is that of [fitText].
 */
fun WidgetPlace.setName(views: RemoteViews, view: Int, name: String?, usual: Float, room: Int, scale: Float = fontScale) {
    views.setViewVisibility(view, if (name.isNullOrEmpty()) View.GONE else View.VISIBLE)
    views.setTextViewText(view, name)
    // In sp, of which the phone makes more.
    val size = TextFit.line(name.orEmpty(), usual * scale / fontScale, room, fontScale) ?: 0f
    // Text that is enlarged by the phone has more to give.
    val least = usual * 0.85f * minOf(1f, scale) / fontScale
    views.setTextViewTextSize(view, TypedValue.COMPLEX_UNIT_SP, size.coerceAtLeast(least))
}
