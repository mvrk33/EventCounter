package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.time.DateTimeException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * The care reminders the app worked out in advance, and which of them were shown. The app decides
 * what is due when; this only delivers it. The one thing worked out here is what follows "Done" for
 * a task that counts from the day it was done, see [CareRepeat].
 *
 * Times are clock times such as 2026-12-28T08:00, so 8:00 stays 8:00 in another time zone. Only
 * tasks that repeat after hours have moments, which end with Z.
 */
data class CarePlan(
    val tasks: Map<String, CareTaskInfo> = emptyMap(),
    val reminders: List<CareReminder> = emptyList(),
    /** When to ask the user to open the app, because the app has not planned any further. */
    val end: String? = null,
    val endShown: Boolean = false,
    /** The latest moment known when this was planned or something in it was ticked. */
    val made: Long = 0,
) {
    /** What to show now, and the plan after that. */
    class Due(val reminders: List<CareReminder>, val isEnd: Boolean, val plan: CarePlan)

    /**
     * The reminder of each task that counts now: the latest that has begun. Those before it count as
     * missed, and the app shows them. None if the task was over before it was done, see [overAt].
     */
    fun current(now: Instant, zone: ZoneId): Map<String, CareReminder> = reminders
        .filter { it.snooze != null || !momentOf(it.at, zone).isAfter(now) }
        .groupBy { it.task }
        .mapValues { (_, begun) -> begun.maxBy { momentOf(it.at, zone) } }
        .filterValues { overAt(it, zone)?.isAfter(now) != false }

    /** When the wait for the last time of a course ends: then the app calls it finished. */
    fun overAt(reminder: CareReminder, zone: ZoneId): Instant? = tasks[reminder.task]?.let { task ->
        task.over?.let { momentOf(it, zone) } ?: task.repeat?.over(reminder, zone)
    }

    /**
     * Without what is remembered from later than now: the clock was ahead for a while. What was shown
     * then would never be shown at its real time.
     */
    private fun remembered(now: Instant): CarePlan {
        val limit = now.toEpochMilli() + 60_000
        val plan = copy(reminders = reminders.map {
            val isSnoozeWrong = (it.snooze ?: 0) > limit + SNOOZE.toMillis()
            if (it.last <= limit && !isSnoozeWrong) it else it.copy(shown = 0, last = 0, snooze = null)
        })
        // What was planned or ticked then leaves out the time from now until then, and only the app
        // knows what belongs there. So ask the user to open it. The app allows a day as well.
        return if (made <= now.toEpochMilli() + Duration.ofDays(1).toMillis()) plan
        else plan.copy(end = now.toString(), endShown = false, made = now.toEpochMilli())
    }

    /**
     * After a long time off, an old one is not shown any more if another one follows soon, as with a
     * medicine for every morning. Otherwise it is, however late: a monthly one would be silent for a
     * month, and a task that counts from the last time has no other.
     */
    private fun isTooLate(reminder: CareReminder, time: Instant, now: Instant, zone: ZoneId) =
        Duration.between(time, now) > MAX_DELAY && reminders.any {
            it.task == reminder.task &&
                momentOf(it.at, zone).let { at -> at.isAfter(now) && !at.isAfter(now + MAX_DELAY) }
        }

    fun due(now: Instant, zone: ZoneId): Due = remembered(now).dueNow(now, zone)

    private fun dueNow(now: Instant, zone: ZoneId): Due {
        val show = mutableListOf<CareReminder>()
        val changed = mutableMapOf<CareReminder, CareReminder>()
        for (reminder in current(now, zone).values) {
            val time = nextTime(reminder, zone) ?: continue
            if (time.isAfter(now)) continue
            if (isTooLate(reminder, time, now, zone)) {
                changed[reminder] = reminder.passed(now)
            } else {
                changed[reminder] =
                    reminder.copy(shown = reminder.shown + 1, last = now.toEpochMilli(), snooze = null)
                show += reminder
            }
        }
        val isEnd = !endShown && end != null && !momentOf(end, zone).isAfter(now)
        val plan = copy(reminders = reminders.map { changed[it] ?: it }, endShown = endShown || isEnd)
        return Due(show, isEnd, plan)
    }

    /** What a restart of the phone removed from the screen: shown before, but not ticked. */
    fun lost(now: Instant, zone: ZoneId): List<CareReminder> = current(now, zone).values.filter {
        it.shown > 0 && it.snooze == null && !isTooLate(it, momentOf(it.at, zone), now, zone)
    }

    /** When to look again. To be asked after [due]. */
    fun nextTime(now: Instant, zone: ZoneId): Instant? {
        val current = current(now, zone).values
        val times = current.mapNotNull { nextTime(it, zone) } +
            // To take the last one of a course from the screen.
            current.mapNotNull { overAt(it, zone) } +
            reminders.map { momentOf(it.at, zone) } +
            listOfNotNull(end?.takeIf { !endShown }?.let { momentOf(it, zone) })
        return times.filter { it.isAfter(now) }.minOrNull()
    }

    private fun nextTime(reminder: CareReminder, zone: ZoneId): Instant? {
        reminder.snooze?.let { return Instant.ofEpochMilli(it) }
        val at = momentOf(reminder.at, zone)
        val last = Instant.ofEpochMilli(reminder.last)
        // Shown before its time: the user has travelled west since, and it is not that late here.
        if (reminder.shown == 0 || last.isBefore(at)) return at
        return when (tasks[reminder.task]?.again) {
            "halfHour" -> if (reminder.shown == 1) last + Duration.ofMinutes(30) else null
            "daily" -> {
                val day = last.atZone(zone).toLocalDate()
                val time = at.atZone(zone).toLocalTime()
                day.atTime(time).atZone(zone).toInstant().takeIf { it.isAfter(last) }
                    ?: day.plusDays(1).atTime(time).atZone(zone).toInstant()
            }
            else -> null
        }
    }

    /** The plan after "Done" or "Skip". Nothing changes if the app already knew of it. */
    fun after(tick: CareTick, zone: ZoneId): CarePlan {
        val ticked = reminders.find { it.task == tick.task && it.slot == tick.slot } ?: return this
        val repeat = tasks[tick.task]?.repeat
        if (repeat != null) {
            val next = repeat.next(tick.task, Instant.ofEpochMilli(tick.at), zone)
            return copy(
                reminders = reminders.filter { it.task != tick.task } + listOfNotNull(next),
                made = maxOf(made, tick.at),
            )
        }
        // Without the earlier ones, or a missed one would come back.
        val at = momentOf(ticked.at, zone)
        return copy(
            reminders = reminders.filter { it.task != tick.task || momentOf(it.at, zone).isAfter(at) }
        )
    }

    fun snoozed(task: String, slot: String, until: Instant) = copy(
        reminders = reminders.map {
            if (it.task != task || it.slot != slot) it
            else it.copy(shown = 0, snooze = until.toEpochMilli())
        }
    )

    /** This new plan of the app, with what is known from the [old] one about those it had already. */
    fun replacing(old: CarePlan, now: Instant, zone: ZoneId): CarePlan {
        val known = old.remembered(now).reminders.associateBy { it.task to it.slot }
        return copy(
            reminders = reminders.map {
                val before = known[it.task to it.slot]
                val at = momentOf(it.at, zone)
                if (before != null && momentOf(before.at, zone) == at) {
                    it.copy(shown = before.shown, last = before.last, snooze = before.snooze)
                } else if (at.isBefore(now - Duration.ofMinutes(1))) {
                    // Already late when it was planned, for example a new task or one that was undone.
                    // The user is in the app and sees it there. The only one of its task still comes
                    // again, if the user wants that.
                    if (tasks[it.task]?.repeat == null) it.passed(now)
                    else it.copy(shown = 1, last = now.toEpochMilli())
                } else it
            },
            endShown = old.endShown && end == old.end,
            made = if (tasks.isEmpty()) 0 else now.toEpochMilli(),
        )
    }

    fun toJson() = JSONObject()
        .put("tasks", JSONObject().also { all -> tasks.forEach { (id, task) -> all.put(id, task.toJson()) } })
        .put("reminders", JSONArray().also { all -> reminders.forEach { all.put(it.toJson()) } })
        .putOpt("end", end)
        .put("endShown", endShown)
        .put("made", made)

    companion object {
        /** Older ones are not shown any more if another one follows within this time. */
        val MAX_DELAY: Duration = Duration.ofHours(12)

        /** For "In 1 hour". */
        val SNOOZE: Duration = Duration.ofHours(1)

        /** Leaves out what cannot be read. Throws a [JSONException] if that is everything. */
        fun parse(json: String): CarePlan {
            val plan = JSONObject(json)
            val tasks = plan.getJSONObject("tasks")
            val list = plan.getJSONArray("reminders")
            val infos = tasks.keys().asSequence()
                .mapNotNull { id -> tasks.optJSONObject(id)?.let { id to CareTaskInfo.parse(it) } }
                .toMap()
            return CarePlan(
                tasks = infos,
                reminders = (0 until list.length())
                    .mapNotNull { list.optJSONObject(it)?.let(CareReminder::parse) }
                    .filter { it.task in infos }
                    .distinctBy { it.task to it.slot },
                end = plan.optString("end").takeIf(::isTime),
                endShown = plan.optBoolean("endShown"),
                made = plan.optLong("made"),
            )
        }

        fun momentOf(time: String, zone: ZoneId): Instant =
            if (time.endsWith("Z")) OffsetDateTime.parse(time).toInstant()
            else LocalDateTime.parse(time).atZone(zone).toInstant()

        fun isTime(text: String) = try {
            momentOf(text, ZoneId.of("UTC"))
            true
        } catch (_: DateTimeException) {
            false
        }
    }
}

/** What the notification of a task needs. */
data class CareTaskInfo(
    val title: String,
    val emoji: String,
    /** Whether the name must not be shown. The app then does not hand it over either. */
    val hidden: Boolean,
    /** May be named when the task is hidden. */
    val folder: String?,
    /** Whether to remind again if it is not done: off, halfHour (once) or daily (until it is done). */
    val again: String,
    /** Only for tasks that count from the day they were done. */
    val repeat: CareRepeat?,
    /** From when on the last one does not count any more either. Not for tasks that [repeat]. */
    val over: String? = null,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("title", title)
        .put("emoji", emoji)
        .put("hidden", hidden)
        .putOpt("folder", folder)
        .put("again", again)
        .putOpt("repeat", repeat?.toJson())
        .putOpt("over", over)

    companion object {
        fun parse(json: JSONObject) = CareTaskInfo(
            title = json.optString("title"),
            emoji = json.optString("emoji"),
            hidden = json.optBoolean("hidden"),
            folder = json.optString("folder").ifEmpty { null },
            again = json.optString("again"),
            repeat = json.optJSONObject("repeat")?.let(CareRepeat::parse),
            over = json.optString("over").takeIf(CarePlan::isTime),
        )
    }
}

/** The rhythm of a task that counts from the day it was done, or from the moment for hours. */
data class CareRepeat(
    val every: Long,
    val unit: String,
    /** When to remind, in minutes after midnight. */
    val minute: Int,
    /** Whether the task has this time itself. Otherwise it is due some time that day. */
    val hasTime: Boolean,
    val until: String?,
) {
    /** The app works this out in the same way. test/features/care/care_reminders.json is for both. */
    fun next(task: String, done: Instant, zone: ZoneId): CareReminder? = try {
        val day = done.atZone(zone).toLocalDate()
        val (slot, at) = if (unit == "hours") {
            val minutes = Math.addExact(done.epochSecond / 60, Math.multiplyExact(every, 60L))
            "h$minutes" to Instant.ofEpochSecond(minutes * 60).toString()
        } else {
            val next = when (unit) {
                "weeks" -> day.plusWeeks(every)
                "months" -> day.plusMonths(every)
                "years" -> day.plusYears(every)
                else -> day.plusDays(every)
            }.atTime(minute / 60, minute % 60)
            // The app has no names for later ones either.
            if (next.year > 9999) return null
            next.format(if (hasTime) SLOT else DateTimeFormatter.BASIC_ISO_DATE) to next.toString()
        }
        val nextDay = CarePlan.momentOf(at, zone).atZone(zone).toLocalDate()
        if (until != null && nextDay.isAfter(LocalDate.parse(until))) null
        else CareReminder(task, slot, at)
    } catch (_: DateTimeException) {
        null
    } catch (_: ArithmeticException) {
        null
    }

    /**
     * When the wait for [last] ends, if that is the last one up to [until]: when the one after it would
     * be due, which is the start of the day if it has no time. The app does the same.
     */
    fun over(last: CareReminder, zone: ZoneId): Instant? {
        val end = LocalDate.parse(until ?: return null)
        val next = copy(until = null).next(last.task, CarePlan.momentOf(last.at, zone), zone) ?: return null
        val at = CarePlan.momentOf(next.at, zone)
        val day = at.atZone(zone).toLocalDate()
        return if (!day.isAfter(end)) null
        else if (next.isWholeDay) day.atStartOfDay(zone).toInstant()
        else at
    }

    fun toJson(): JSONObject = JSONObject()
        .put("every", every)
        .put("unit", unit)
        .put("minute", minute)
        .put("hasTime", hasTime)
        .putOpt("until", until)

    companion object {
        private val SLOT = DateTimeFormatter.ofPattern("uuuuMMddHHmm", java.util.Locale.ROOT)

        fun parse(json: JSONObject) = CareRepeat(
            every = json.optLong("every"),
            unit = json.optString("unit"),
            minute = json.optInt("minute"),
            hasTime = json.optBoolean("hasTime"),
            until = json.optString("until").takeIf { CarePlan.isTime("${it}T00:00") },
        ).takeIf { it.every > 0 && it.unit in listOf("hours", "days", "weeks", "months", "years") }
    }
}

data class CareReminder(
    val task: String,
    /** The name of the time it is due, the same on every phone: 202612280800, 20261228 or h29448000. */
    val slot: String,
    val at: String,
    /** How often it was shown, and when last. */
    val shown: Int = 0,
    val last: Long = 0,
    /** Set by "In 1 hour". */
    val snooze: Long? = null,
) {
    val isWholeDay get() = slot.length == 8 && slot[0] != 'h'

    /**
     * The day it is due, such as "Tuesday 29 December", as in the app and in the reminders of events.
     * Not "today": the notification can stay on the screen for days, and nothing updates it.
     */
    fun dayText(zone: ZoneId, today: LocalDate): String {
        val day = CarePlan.momentOf(at, zone).atZone(zone).toLocalDate()
        return day.format(if (day.year == today.year) DAY else DAY_AND_YEAR)
    }

    /** Not shown, as it is too late for that. More than once, so that no half hour follows. */
    fun passed(now: Instant) =
        copy(shown = maxOf(shown + 1, 2), last = now.toEpochMilli(), snooze = null)

    fun toJson(): JSONObject {
        val json = JSONObject().put("task", task).put("slot", slot).put("at", at)
        if (last > 0) json.put("shown", shown).put("last", last)
        return json.putOpt("snooze", snooze)
    }

    companion object {
        private val DAY = DateTimeFormatter.ofPattern("EEEE d MMMM", java.util.Locale.ENGLISH)
        private val DAY_AND_YEAR = DateTimeFormatter.ofPattern("EEEE d MMMM y", java.util.Locale.ENGLISH)

        fun parse(json: JSONObject) = CareReminder(
            task = json.optString("task"),
            slot = json.optString("slot"),
            at = json.optString("at"),
            shown = json.optInt("shown"),
            last = json.optLong("last"),
            snooze = json.optLong("snooze").takeIf { it > 0 },
        ).takeIf { it.task.isNotEmpty() && it.slot.isNotEmpty() && CarePlan.isTime(it.at) }
    }
}

/** One press of "Done" or "Skip" that the app has not saved yet, or of a widget that takes it back. */
data class CareTick(
    /** The key in the log of the task: <milliseconds>-<4 random characters>. */
    val id: String,
    val task: String,
    val slot: String,
    val skipped: Boolean,
    val at: Long,
    /** Takes back what was done about the [slot] before. */
    val isUndo: Boolean = false,
    /** Is in the plan already, or was taken back there. It only waits for the app. */
    val isSettled: Boolean = false,
) {
    fun isAbout(task: String, slot: String) = this.task == task && this.slot == slot

    /** The same, but later than [other]: the app sorts them by the time in their ids. */
    fun after(other: CareTick): CareTick {
        val time = other.id.substringBefore('-').toLongOrNull() ?: other.at
        return if (at > time) this else copy(id = "${time + 1}-${id.substringAfter('-')}", at = time + 1)
    }

    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("task", task)
        .put("slot", slot)
        .put("action", if (isUndo) "undo" else if (skipped) "skip" else "done")
        .put("at", at)
        .putOpt("settled", if (isSettled) true else null)

    companion object {
        fun parse(line: String): CareTick? = try {
            val json = JSONObject(line)
            CareTick(
                id = json.getString("id"),
                task = json.getString("task"),
                slot = json.getString("slot"),
                skipped = json.getString("action") == "skip",
                at = json.getLong("at"),
                isUndo = json.getString("action") == "undo",
                isSettled = json.optBoolean("settled"),
            )
        } catch (_: JSONException) {
            null
        }
    }
}

/** What a tick in a widget has changed, so that it can be taken back for a moment. */
data class CareUndo(
    val tick: CareTick,
    /** The reminders of the task before it. None if the plan has none, as they are switched off. */
    val reminders: List<CareReminder>,
    /** What the widget knew of the task. Only for the widget. */
    val shown: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("tick", tick.toJson())
        .put("reminders", JSONArray().also { all -> reminders.forEach { all.put(it.toJson()) } })
        .put("shown", shown)

    companion object {
        fun parse(line: String): CareUndo? = try {
            val json = JSONObject(line)
            val list = json.getJSONArray("reminders")
            CareTick.parse("${json.getJSONObject("tick")}")?.let { tick ->
                CareUndo(
                    tick,
                    (0 until list.length()).mapNotNull { list.optJSONObject(it)?.let(CareReminder::parse) },
                    json.optString("shown")
                )
            }
        } catch (_: JSONException) {
            null
        }
    }
}

/**
 * The only owner of the three files in [folder]: the plan of the app, the inbox with what was
 * ticked in notifications and widgets, and what can still be taken back. The folder is noBackupFilesDir, as both belong to this phone.
 */
class CareFiles(folder: File) {
    private val planFile = File(folder, "care_plan.json")
    private val inboxFile = File(folder, "care_inbox.jsonl")
    private val undoFile = File(folder, "care_undo.jsonl")

    fun <T> locked(action: CareFiles.() -> T): T = synchronized(lock) { action() }

    /** The plan without what is in the inbox. */
    fun readPlan(zone: ZoneId): CarePlan = locked {
        val plan = try {
            planFile.readIfThere()?.let(CarePlan::parse) ?: CarePlan()
        } catch (_: JSONException) {
            // Damaged. Only the app can make a new one, so ask the user to open it.
            CarePlan(end = Instant.EPOCH.toString())
        }
        pending().fold(plan) { rest, tick -> rest.after(tick, zone) }
    }

    fun writePlan(plan: CarePlan) = locked {
        if (plan != CarePlan() || planFile.exists()) planFile.replaceWith(plan.toJson().toString())
    }

    /** Takes over a new [json] from the app. Throws a [JSONException] if it is not a plan. */
    fun replacePlan(json: String, now: Instant, zone: ZoneId) = locked {
        writePlan(CarePlan.parse(json).replacing(readPlan(zone), now, zone))
    }

    fun readInbox(): List<CareTick> = locked {
        inboxFile.readIfThere()?.lines()?.mapNotNull(CareTick::parse) ?: emptyList()
    }

    /** What was ticked and is not in the plan yet. */
    fun pending(): List<CareTick> = readInbox().filter { !it.isSettled && !it.isUndo }

    /** Returns whether it is new, and not the second press of the same button. */
    fun add(tick: CareTick): Boolean = locked {
        val all = readInbox()
        if (all.lastOrNull { it.isAbout(tick.task, tick.slot) }?.isUndo == false) return@locked false
        writeInbox(all + tick)
        true
    }

    /** Like [add], for a widget. [undo] can take it back. [shown] is what it knew of the task. */
    fun addFromWidget(tick: CareTick, shown: String, zone: ZoneId): Boolean = locked {
        val before = readPlan(zone).reminders.filter { it.task == tick.task }
        // Also later than an undo in the same moment, or with a clock that was set back.
        val new = readInbox().lastOrNull { it.isAbout(tick.task, tick.slot) }
            ?.let { tick.after(it) } ?: tick
        if (!add(new)) return@locked false
        writeUndo(readUndo().filterNot { it.tick.isAbout(tick.task, tick.slot) } + CareUndo(new, before, shown))
        true
    }

    /** What can still be taken back. */
    fun readUndo(): List<CareUndo> = locked {
        undoFile.readIfThere()?.lines()?.mapNotNull(CareUndo::parse) ?: emptyList()
    }

    /** From now on, only [kept] can be taken back. */
    fun writeUndo(kept: List<CareUndo>) = locked {
        if (kept.isEmpty()) undoFile.delete()
        else undoFile.replaceWith(kept.joinToString("") { "${it.toJson()}\n" })
    }

    /**
     * Takes back what a widget has ticked, and returns what that was. The app gets both, in this order, as
     * it may have saved the tick already. Null if it is too late, or was done before.
     */
    fun undo(id: String, task: String, slot: String, now: Instant, zone: ZoneId): CareUndo? = locked {
        val all = readUndo()
        val undo = all.lastOrNull { it.tick.isAbout(task, slot) } ?: return@locked null
        val plan = readPlan(zone)
        if (undo.reminders.isNotEmpty()) {
            writePlan(plan.copy(reminders = plan.reminders.filter { it.task != task } + undo.reminders))
        }
        writeInbox(
            // The plan is as before, so the tick must not count there again.
            readInbox().map { if (it.isAbout(task, slot)) it.copy(isSettled = true) else it } +
                CareTick(id, task, slot, false, now.toEpochMilli(), isUndo = true, isSettled = true)
                    .after(undo.tick)
        )
        writeUndo(all - undo)
        undo
    }

    /** Removes the ticks that the app has saved, and no others. */
    fun confirm(ids: Collection<String>, zone: ZoneId) = locked {
        // First, or the plan would no longer know that they were done.
        writePlan(readPlan(zone))
        writeInbox(readInbox().filter { it.id !in ids })
    }

    private fun writeInbox(ticks: List<CareTick>) =
        inboxFile.replaceWith(ticks.joinToString("") { "${it.toJson()}\n" })

    companion object {
        private val lock = Any()
    }
}

internal fun File.readIfThere(): String? = if (exists()) readText() else null

/** A new file takes the place of the old one, so there is always a complete one. */
internal fun File.replaceWith(text: String) {
    val new = File("$path.new")
    FileOutputStream(new).use {
        it.write(text.toByteArray())
        it.fd.sync()
    }
    if (!new.renameTo(this)) throw IOException("Could not replace $name")
}
