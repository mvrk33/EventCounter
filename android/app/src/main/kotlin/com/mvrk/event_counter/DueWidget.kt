package com.mvrk.event_counter

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.text.format.DateFormat
import android.text.format.DateUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Offered by the phone once widget_due_ready in values/widget_due.xml is true. */
class DueWidgetProvider : KindWidgetProvider()

/** The reminders that are due today, to tick right there. See due_widget.dart for what the app sends. */
object DueWidget : KindView() {
    private val DAY = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)
    private val DAY_AND_YEAR = DateTimeFormatter.ofPattern("EEE d MMM y", Locale.ENGLISH)
    private val TIME = DateTimeFormatter.ofPattern("H:mm", Locale.ENGLISH)

    override fun draw(at: WidgetPlace): RemoteViews {
        val zone = ZoneId.systemDefault()
        val now = at.today.atTime(LocalTime.now()).atZone(zone).toInstant()
        val reminders = at.openPage("reminders")
        if (at.board?.on(at.today) == null) {
            return if (at.isLocked) at.lockedNote(tap = reminders) else at.openAppNote()
        }
        val files = CareReceiver.files(at.context)
        val due = DueBoard.parse(at.board.json).after(files.pending(), zone)
        val waiting = due.items(now, zone)
        if (at.isLocked) return at.lockedNote(
            if (waiting.isEmpty()) at.context.getString(R.string.due_count_none)
            else at.context.getString(R.string.due_count, waiting.size), reminders
        )
        val undo = files.readUndo()
        val done = undo.filter { DueActions.isNow(it.tick, now) }
        if (done.size < undo.size) files.writeUndo(done)
        val items = DueBoard.withDone(waiting, done, zone)
        val views = at.views(R.layout.widget_due)
        views.setOnClickPendingIntent(R.id.widget_root, reminders)
        views.setViewVisibility(R.id.due_list, if (items.isEmpty()) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.due_rest, if (items.isEmpty()) View.VISIBLE else View.GONE)
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.due_rows)
        if (items.isEmpty()) setRest(at, views, due, now, zone) else setList(at, views, items, zone)
        return views
    }

    private fun setList(at: WidgetPlace, views: RemoteViews, items: List<DueItem>, zone: ZoneId) {
        val (fit, scale) = fitText(at.fontScale, { DueFit.of(at.width, at.height, it, items.size) }) { it.hasDetail }
        val more = items.size - fit.rows
        val moreText = if (more > 0) at.context.getString(R.string.due_more, more) else null
        views.setViewVisibility(R.id.due_top, if (fit.hasHeading) View.VISIBLE else View.GONE)
        val beside = at.width - 28 - if (more > 0) 14 + (moreText.orEmpty().length * 7 * scale).toInt() else 0
        val heading = DueFit.size(listOf(at.context.getString(R.string.due_heading)), 14f * scale, 11.5f, beside)
        views.setTextViewTextSize(R.id.due_heading, TypedValue.COMPLEX_UNIT_SP, heading / at.fontScale)
        at.setName(views, R.id.due_more, moreText, 12f, 70, scale)
        views.setContentDescription(
            R.id.widget_root,
            listOfNotNull(at.context.getString(R.string.due_heading), "${items.size}").joinToString(": ")
        )
        val shown = items.take(fit.rows)
        // Without the edge, the picture and the button.
        val room = at.width - 12 - 70 - if (fit.tile == null) 0 else fit.tile.toInt() + 10
        val details = shown.map { detail(at, it, zone, fit.hasHeading, room) }
        val size = DueFit.size(shown.map { nameOf(at, it.task) }, 14f * scale, if (fit.tile == null) 11.5f else 14f * scale * 0.8f, room)
        val small = minOf(size, DueFit.size(details, 12f * scale, DueFit.SMALLEST, room))
        shown.zip(details) { item, detail ->
            views.addView(R.id.due_rows, row(at, item, detail, fit, size / at.fontScale, small / at.fontScale))
        }
    }

    private fun detail(at: WidgetPlace, item: DueItem, zone: ZoneId, isBelowHeading: Boolean, room: Int): String {
        if (!item.isDone) return whenText(at, item, zone, isBelowHeading)
        val long = at.context.getString(R.string.due_undo)
        return if (DueFit.fits(long, room)) long else at.context.getString(R.string.due_undo_short)
    }

    /** The sizes of the name and the [detail] are in sp. */
    private fun row(
        at: WidgetPlace, item: DueItem, detail: String, fit: DueFit, size: Float, small: Float,
    ): RemoteViews {
        val task = item.task
        val views = at.views(if (fit.rows == 1 && !fit.hasHeading) R.layout.widget_due_row_small else R.layout.widget_due_row)
        val title = nameOf(at, task)
        views.setViewVisibility(R.id.due_tile, if (fit.tile == null) View.GONE else View.VISIBLE)
        if (fit.tile != null) {
            val picture = at.picture(if (task.isHidden) "bell" else task.picture, fit.tile * 0.66f)
            views.setImageViewBitmap(R.id.due_picture, tile(at, fit.tile, task.color, picture))
            views.setViewVisibility(R.id.due_emoji, if (picture == null) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.due_emoji, task.emoji)
        }
        views.setTextViewText(R.id.due_title, title)
        views.setTextViewTextSize(R.id.due_title, TypedValue.COMPLEX_UNIT_SP, size)
        views.setViewVisibility(R.id.due_detail, if (fit.hasDetail) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.due_detail, detail)
        views.setTextViewTextSize(R.id.due_detail, TypedValue.COMPLEX_UNIT_SP, small)
        views.setImageViewResource(
            R.id.due_mark, if (item.isDone) R.drawable.widget_due_undo else R.drawable.widget_due_tick
        )
        views.setContentDescription(R.id.due_row, "$title, $detail")
        views.setOnClickPendingIntent(R.id.due_row, at.openReminder(task.id))
        views.setContentDescription(
            R.id.due_tick,
            at.context.getString(if (item.isDone) R.string.due_take_back else R.string.due_tick, title)
        )
        views.setOnClickPendingIntent(R.id.due_tick, DueActions.intent(at.context, item))
        return views
    }

    /** What is there instead of the list: that all is done, and what comes next. */
    private fun setRest(at: WidgetPlace, views: RemoteViews, due: DueBoard, now: Instant, zone: ZoneId) {
        val isDone = due.last == at.today
        val next = due.next(now, zone)
        val title = at.context.getString(
            if (due.tasks.isEmpty() && !isDone) R.string.due_none
            else if (isDone) R.string.due_all_done
            else R.string.due_nothing
        )
        val detail = when {
            next != null -> at.context.getString(R.string.due_next, dayText(at, next.begin, zone), nameOf(at, next.task))
            isDone -> at.context.getString(R.string.due_all_done_detail)
            due.tasks.isEmpty() -> at.context.getString(R.string.due_none_detail)
            else -> null
        }
        val size = minOf(40f, at.height - 14f)
        val picture = if (at.width < 200) null else at.picture(if (isDone) "sparkles" else "bell", size)
        views.setViewVisibility(R.id.due_rest_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.due_rest_picture, picture)
        val room = at.width - 28 - if (picture == null) 0 else size.toInt() + 12
        val hasDetail = at.height >= 12 + (16 + 13) * 1.4f * minOf(at.fontScale, 1.3f)
        val scale = if (at.height >= 12 + 29 * 1.4f * at.fontScale) at.fontScale else minOf(at.fontScale, 1.3f)
        at.setName(views, R.id.due_rest_title, title, 16f, room, scale)
        at.setName(views, R.id.due_rest_detail, detail.takeIf { hasDetail }, 13f, room, scale)
        views.setContentDescription(R.id.widget_root, listOfNotNull(title, detail).joinToString(". "))
    }

    private fun nameOf(at: WidgetPlace, task: DueTask) = when {
        !task.isHidden -> task.title
        task.folder.isEmpty() -> at.context.getString(R.string.care_hidden)
        else -> at.context.getString(R.string.care_hidden_folder, task.folder)
    }

    /** "3 days late", "Since yesterday, 20:00" or "8:00". */
    private fun whenText(at: WidgetPlace, item: DueItem, zone: ZoneId, isBelowHeading: Boolean): String {
        val late = ChronoUnit.DAYS.between(item.begin.atZone(zone).toLocalDate(), at.today).toInt()
        val time = if (item.reminder.isWholeDay) null else timeText(at.context, item.begin, zone)
        return when {
            late == 1 && time != null -> at.context.getString(R.string.due_since_yesterday, time)
            late > 0 -> at.context.resources.getQuantityString(R.plurals.due_late, late, late)
            else -> time ?: at.context.getString(if (isBelowHeading) R.string.due_any_time else R.string.due_today)
        }
    }

    /** As the phone writes it, but 8:00 without a zero in front, as in the app. */
    private fun timeText(context: Context, at: Instant, zone: ZoneId): String =
        if (DateFormat.is24HourFormat(context)) TIME.format(at.atZone(zone))
        else DateUtils.formatDateTime(context, at.toEpochMilli(), DateUtils.FORMAT_SHOW_TIME)

    private fun dayText(at: WidgetPlace, moment: Instant, zone: ZoneId): String {
        val day = moment.atZone(zone).toLocalDate()
        return when {
            day == at.today.plusDays(1) -> at.context.getString(R.string.due_tomorrow)
            // The next one of a day in the year needs no year.
            day.isBefore(at.today.plusDays(330)) -> DAY.format(day)
            else -> DAY_AND_YEAR.format(day)
        }
    }

    /** Clear enough for the light card and the dark one. */
    private fun tile(at: WidgetPlace, size: Float, color: Int?, picture: Bitmap?): Bitmap =
        WidgetArt.bitmap(at.context, size, size) {
            val ground = WidgetArt.paint(WidgetPlace.OPAQUE or (color ?: at.accent)).apply { alpha = 0x2B }
            drawRoundRect(RectF(0f, 0f, size, size), size * 0.36f, size * 0.36f, ground)
            if (picture != null) {
                val side = size * 0.17f
                drawBitmap(
                    picture, null, RectF(side, side, size - side, size - side), Paint(Paint.FILTER_BITMAP_FLAG)
                )
            }
        }
}

/** A reminder as the widget shows it. */
data class DueTask(
    val id: String,
    /** Empty if the names of its folder are hidden, or the app is locked. */
    val title: String = "",
    val emoji: String = "",
    val picture: String = "",
    val color: Int? = null,
    val isHidden: Boolean = false,
    val folder: String = "",
)

/** A time at which something is due, from [begin] on: for one without a time, that is the start of the day. */
data class DueItem(
    val task: DueTask, val reminder: CareReminder, val begin: Instant,
    /** Ticked a moment ago, and can still be taken back. */
    val isDone: Boolean = false,
)

/**
 * All reminders of the app with their times ahead. What was ticked is worked out as for the
 * notifications, by [CarePlan]. Its times are those of the plan, but it also has the reminders that
 * do not ring.
 */
class DueBoard(val tasks: Map<String, DueTask>, private val plan: CarePlan, val last: LocalDate?) {

    /** With what was ticked since the app has sent it. */
    fun after(ticks: List<CareTick>, zone: ZoneId): DueBoard = if (ticks.isEmpty()) this else DueBoard(
        tasks, ticks.fold(plan) { rest, tick -> rest.after(tick, zone) },
        ticks.map { Instant.ofEpochMilli(it.at).atZone(zone).toLocalDate() }.fold(last) { a, b ->
            if (a == null || b.isAfter(a)) b else a
        }
    )

    fun has(task: String, slot: String) = plan.reminders.any { it.task == task && it.slot == slot }

    /**
     * What is due by the end of the day at [now]: of each task what is open, or else what comes later
     * today. The oldest first.
     */
    fun items(now: Instant, zone: ZoneId): List<DueItem> {
        val today = now.atZone(zone).toLocalDate()
        return all(zone).groupBy { it.task.id }.values.mapNotNull { times ->
            val open = times.lastOrNull { !it.begin.isAfter(now) }
            if (open == null) {
                times.firstOrNull()?.takeIf { it.begin.atZone(zone).toLocalDate() == today }
            } else {
                // The time for the last one of a course can be over.
                open.takeUnless { plan.overAt(it.reminder, zone)?.isAfter(now) == false }
            }
        }.sortedBy { it.begin }
    }

    /** The first one after today. To be asked if there are no [items]. */
    fun next(now: Instant, zone: ZoneId): DueItem? = all(zone).firstOrNull { it.begin.isAfter(now) }

    private fun all(zone: ZoneId): List<DueItem> = plan.reminders.mapNotNull { reminder ->
        DueItem(tasks[reminder.task] ?: return@mapNotNull null, reminder, beginOf(reminder, zone))
    }.sortedBy { it.begin }

    companion object {
        fun parse(json: JSONObject): DueBoard {
            val all = json.optJSONObject("tasks") ?: JSONObject()
            val tasks = mutableMapOf<String, DueTask>()
            val infos = mutableMapOf<String, CareTaskInfo>()
            val reminders = mutableListOf<CareReminder>()
            for (id in all.keys()) {
                val task = all.optJSONObject(id) ?: continue
                tasks[id] = DueTask(
                    id = id,
                    title = task.optString("t"),
                    emoji = task.optString("e"),
                    picture = task.optString("p"),
                    color = if (task.has("c")) task.optInt("c") else null,
                    isHidden = !task.has("t"),
                    folder = task.optString("f"),
                )
                infos[id] = CareTaskInfo.parse(task)
                val slots = task.optJSONArray("s") ?: JSONArray()
                (0 until slots.length()).mapNotNullTo(reminders) { reminderOf(id, slots.optString(it)) }
            }
            val board = DueBoard(tasks, CarePlan(infos, reminders), WidgetPlan.dayOf(json.optString("last")))
            return board.after(ticksOf(json), ZoneId.systemDefault())
        }

        /** Those that the app has saved after it had sent this. */
        fun ticksOf(json: JSONObject): List<CareTick> = json.optJSONArray(TICKS)?.let { all ->
            (0 until all.length()).mapNotNull { CareTick.parse("${all.optJSONObject(it)}") }
        } ?: emptyList()

        const val TICKS = "ticks"

        /** The name of a time says when it is. Null if it is none. */
        fun reminderOf(task: String, slot: String): CareReminder? = try {
            when {
                slot.startsWith("h") ->
                    slot.drop(1).toLongOrNull()?.let { CareReminder(task, slot, "${Instant.ofEpochSecond(it * 60)}") }
                slot.length == 8 -> CareReminder(task, slot, "${dayOf(slot).atTime(9, 0)}")
                slot.length == 12 -> CareReminder(
                    task, slot,
                    "${dayOf(slot).atTime(slot.substring(8, 10).toInt(), slot.substring(10).toInt())}"
                )
                else -> null
            }
        } catch (_: DateTimeException) {
            null
        } catch (_: NumberFormatException) {
            null
        }

        private fun dayOf(slot: String) = LocalDate.parse(slot.take(8), DateTimeFormatter.BASIC_ISO_DATE)

        /** Without a time, something is due from midnight on. The notification comes at 9:00. */
        private fun beginOf(reminder: CareReminder, zone: ZoneId): Instant {
            val at = CarePlan.momentOf(reminder.at, zone)
            return if (!reminder.isWholeDay) at
                else at.atZone(zone).toLocalDate().atStartOfDay(zone).toInstant()
        }

        /**
         * [items] with those that were ticked a moment ago, where they were before, so that nothing moves
         * below the finger. Of their tasks nothing else is shown meanwhile.
         */
        fun withDone(items: List<DueItem>, done: List<CareUndo>, zone: ZoneId): List<DueItem> {
            val ticked = done.mapNotNull { undo ->
                val tick = undo.tick
                val task = taskOf(tick.task, undo.shown) ?: return@mapNotNull null
                val reminder = reminderOf(tick.task, tick.slot) ?: return@mapNotNull null
                DueItem(task, reminder, beginOf(reminder, zone), isDone = true)
            }.associateBy { it.task.id }
            return (items.filter { it.task.id !in ticked } + ticked.values).sortedBy { it.begin }
        }

        private fun taskOf(id: String, shown: String): DueTask? = try {
            parse(JSONObject().put("tasks", JSONObject().put(id, JSONObject(shown)))).tasks[id]
        } catch (_: JSONException) {
            null
        }
    }
}

/**
 * What the buttons of the widget do. The ticks go into the inbox of the notifications, [CareFiles]. For a
 * moment, another tap takes them back.
 */
object DueActions {
    /** So long a tick is shown and can be taken back, in milliseconds. */
    const val MOMENT = 6000L

    /** Also not if the clock was set back since. */
    fun isNow(tick: CareTick, now: Instant) = now.toEpochMilli() - tick.at in -1000 until MOMENT

    /** Returns whether it counts. Not if it was done meanwhile, for example in the notification. */
    fun tick(context: Context, task: String, slot: String, now: Instant): Boolean {
        val zone = ZoneId.systemDefault()
        return CareReceiver.files(context).locked {
            val board = MoreWidgets.files(context).read(WidgetKind.DUE.key, isLocked(context)) ?: return@locked false
            if (isLocked(context) || !DueBoard.parse(board.json).after(pending(), zone).has(task, slot)) {
                return@locked false
            }
            val shown = board.json.optJSONObject("tasks")?.optJSONObject(task) ?: return@locked false
            val time = now.toEpochMilli()
            addFromWidget(CareTick(CareReceiver.newId(time), task, slot, false, time), "$shown", zone)
        }
    }

    /** Returns whether there was something to take back. */
    fun undo(context: Context, task: String, slot: String, now: Instant): Boolean {
        if (isLocked(context)) return false
        val undo = CareReceiver.files(context).undo(
            CareReceiver.newId(now.toEpochMilli()), task, slot, now, ZoneId.systemDefault()
        ) ?: return false
        // The app may have sent a board since in which it is done.
        MoreWidgets.files(context).change(WidgetKind.DUE.key) { restore(it, undo) }
        return true
    }

    /** Puts what [undo] knows of its task back into a board. */
    fun restore(board: JSONObject, undo: CareUndo) {
        val tasks = board.optJSONObject("tasks") ?: return
        tasks.put(undo.tick.task, JSONObject(undo.shown))
        val left = DueBoard.ticksOf(board).filterNot { it.isAbout(undo.tick.task, undo.tick.slot) }
        board.put(DueBoard.TICKS, JSONArray(left.map { it.toJson() }))
    }

    /** Notes in the board which ticks with these [ids] the app has saved, as the inbox forgets them. */
    fun keep(context: Context, ids: List<String>) {
        val saved = CareReceiver.files(context).pending().filter { it.id in ids }
        if (saved.isEmpty()) return
        MoreWidgets.files(context).change(WidgetKind.DUE.key) { board ->
            board.put(DueBoard.TICKS, JSONArray((DueBoard.ticksOf(board) + saved).map { it.toJson() }))
        }
    }

    private fun isLocked(context: Context) = WidgetReceiver.files(context).readPlan().hidden

    /** The address holds all of it, as Android does not tell intents apart by extras. */
    fun intent(context: Context, item: DueItem): PendingIntent = PendingIntent.getBroadcast(
        context, 0,
        Intent(context, CareReceiver::class.java)
            .setAction(if (item.isDone) CareReceiver.ACTION_UNDO else CareReceiver.ACTION_TICK)
            .setData(Uri.fromParts("care", "${item.task.id}/${item.reminder.slot}", null))
            .putExtra(CareNotifications.EXTRA_TASK, item.task.id)
            .putExtra(CareNotifications.EXTRA_SLOT, item.reminder.slot)
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}

/** What fits in a list of so many dp. */
data class DueFit(
    val hasHeading: Boolean, val rows: Int,
    /** Whether a detail fits below the name, such as "3 days late". */
    val hasDetail: Boolean,
    /** How large the picture is, or null without one. */
    val tile: Float?,
) {
    companion object {
        private const val ROW = 48f
        private const val LINE = 1.2f
        private const val LETTER = 0.56f

        /** Of a line that can still be read, in dp. */
        const val SMALLEST = 10f

        fun fits(text: String, room: Int) = text.length * LETTER * SMALLEST <= room

        /** For all [lines] the same, in dp: [usual], or as much smaller as they need, down to [least]. */
        fun size(lines: List<String>, usual: Float, least: Float, room: Int): Float =
            (room / (maxOf(1, lines.maxOf { it.length }) * LETTER)).coerceIn(minOf(least, usual), usual)

        fun of(width: Int, height: Int, fontScale: Float, count: Int): DueFit {
            val text = (14 + 12) * LINE * fontScale + 2
            val row = maxOf(ROW, text + 4)
            val heading = 10 + 14 * 1.4f * fontScale
            val hasHeading = height - 2 - heading >= row
            val room = height - 2 - if (hasHeading) heading else 0f
            // Then the only one there is.
            val isLow = room < row
            return DueFit(
                hasHeading, (room / row).toInt().coerceIn(1, minOf(maxOf(1, count), 12)),
                hasDetail = !isLow || room >= text,
                tile = if (width < 220) null else if (isLow) minOf(38f, room - 6) else 38f
            )
        }
    }
}
