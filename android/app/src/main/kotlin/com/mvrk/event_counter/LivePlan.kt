package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.time.DateTimeException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * The live notifications: one for each event that the user keeps in view on its day. The app hands
 * over [cards] with what they show, and this decides from when until when. It has no Android code, so
 * that it can be tested.
 */
data class LivePlan(
    val cards: List<LiveCard> = emptyList(),
    /** One for each event and day on which it was started. Those that ended stay, so none returns. */
    val states: List<LiveState> = emptyList(),
) {
    /**
     * What to show now, the ordinary notifications that come back, the plan after that, and when to look
     * again.
     */
    class Step(
        val show: List<LiveView>, val rests: List<LiveRest>, val plan: LivePlan, val nextTime: Instant?,
    )

    private fun cardOf(event: String, day: LocalDate) = cards.find { it.id == event && day in it.days }

    /**
     * What to do [now]. Without [canShow], the user does not allow the live notifications now, and without
     * [canRest] none at all.
     *
     * What has not ended is shown again if it is missing, for example after a restart of the phone or
     * while it was not allowed. Only "End" and swiping it away end it early, and Android tells of both.
     */
    fun step(now: Instant, zone: ZoneId, canShow: Boolean, canRest: Boolean = canShow): Step {
        val today = now.atZone(zone).toLocalDate()
        val tomorrow = today.plusDays(1).atStartOfDay(zone).toInstant()
        val show = mutableListOf<LiveView>()

        fun next(state: LiveState): LiveState {
            // One of a later day comes again then: the user has travelled west, or the clock was ahead.
            if (state.ended || state.day.isAfter(today)) return state
            val card = cardOf(state.event, state.day).takeIf { state.day == today }
                ?: return state.copy(ended = true)
            val isOpen = card.items.any { !it.done }
            val isDone = state.hadOpen && card.items.isNotEmpty() && !isOpen
            val doneAt = if (!isDone) 0 else if (state.doneAt > 0) state.doneAt else now.toEpochMilli()
            val until = if (!isDone) tomorrow
            else minOf(tomorrow, Instant.ofEpochMilli(doneAt) + DONE_TIME)
            if (!until.isAfter(now)) return state.copy(ended = true)
            if (canShow) show += LiveView(card, today, isDone, until)
            return state.copy(hadOpen = state.hadOpen || isOpen, doneAt = doneAt)
        }

        val known = states
            // As long as the app has not run since, its day is still in the plan.
            .filter {
                it.day in today.minusDays(KEPT_DAYS)..today.plusDays(KEPT_DAYS) ||
                    cardOf(it.event, it.day) != null
            }
            // Switched off for this event. Not ended, as it may be switched on again.
            .filterNot { state ->
                state.auto && !state.ended && state.day == today &&
                    cardOf(state.event, today)?.auto == false
            }
        val started = if (!canShow) emptyList() else cards
            .filter { card -> card.auto && today in card.days && known.none { it.isOf(card.id, today) } }
            .map { LiveState(it.id, today, auto = true) }
        var after = (known + started).map(::next)

        // The ordinary notification had to go for the live one. It is back from the next day on, once, as
        // the user may put it away as well.
        fun gaveWay(card: LiveCard, day: LocalDate) =
            card.rests[day] != null && (card.auto || after.any { it.isOf(card.id, day) })
        val rests = mutableListOf<LiveRest>()
        if (canRest) for ((event, all) in cards.groupBy { it.id }) {
            if (all.any { it.auto && today in it.days }) continue
            val (card, day) = all
                .flatMap { card -> card.days.filter { it.isBefore(today) && gaveWay(card, it) }.map { card to it } }
                .maxByOrNull { it.second } ?: continue
            val state = after.find { it.isOf(event, day) }
            if (state?.rested == true) continue
            rests += card.rests.getValue(day)
            after = after.filterNot { it.isOf(event, day) } +
                (state ?: LiveState(event, day, auto = true)).copy(ended = true, rested = true)
        }

        val later = cards.filter { it.auto }.flatMap { card ->
            card.days.filter { day -> day.isAfter(today) && after.none { it.isOf(card.id, day) } }
        } + after.filter { !it.ended && it.day.isAfter(today) }.map { it.day }
        val times = show.map { it.until } + later.map { it.atStartOfDay(zone).toInstant() } +
            listOfNotNull(tomorrow.takeIf { cards.any { today in it.days && gaveWay(it, today) } })
        return Step(show, rests, copy(states = after), times.filter { it.isAfter(now) }.minOrNull())
    }

    /** The user wants to keep [event] in view, also if it was ended today. */
    fun started(event: String, today: LocalDate): LivePlan =
        if (cardOf(event, today) == null) this
        else copy(states = states.filterNot { it.isOf(event, today) } + LiveState(event, today))

    /** With "End", or by swiping it away. */
    fun ended(event: String, day: LocalDate) = copy(
        states = states.filterNot { it.isOf(event, day) } + LiveState(event, day, ended = true)
    )

    /**
     * Whether [tick] is for something that is still to do. An item that was ticked, renamed or removed
     * meanwhile is not, and neither is the second of two quick taps, which would tick the item that has
     * just appeared.
     */
    fun accepts(tick: LiveTick) =
        cards.any { it.id == tick.event && LiveItem(tick.item, false) in it.items } &&
            states.none { it.event == tick.event && tick.at - it.ticked in 0 until TAP_TIME.toMillis() }

    fun after(tick: LiveTick) = copy(
        cards = cards.map { card ->
            if (card.id != tick.event) card
            else card.copy(items = card.items.map { if (it.text == tick.item) it.copy(done = true) else it })
        },
        states = states.map {
            if (it.event == tick.event && !it.ended) it.copy(ticked = maxOf(it.ticked, tick.at)) else it
        },
    )

    fun toJson(): JSONObject = JSONObject()
        .put("cards", JSONArray().also { all -> cards.forEach { all.put(it.toJson()) } })
        .put("states", JSONArray().also { all -> states.forEach { all.put(it.toJson()) } })

    companion object {
        /** How long "All done" stays. Long enough to take back the last tick in the app. */
        val DONE_TIME: Duration = Duration.ofMinutes(10)

        private val TAP_TIME = Duration.ofSeconds(1)

        /** More than a day, as another time zone can bring back a day. */
        private const val KEPT_DAYS = 2L

        /** Leaves out what cannot be read. Throws a [JSONException] if that is everything. */
        fun parse(json: String): LivePlan {
            val plan = JSONObject(json)
            return LivePlan(
                cards = plan.getJSONArray("cards").objects().mapNotNull(LiveCard::parse),
                states = plan.optJSONArray("states")?.objects().orEmpty().mapNotNull(LiveState::parse),
            )
        }

        fun dayOf(text: String?): LocalDate? = try {
            text?.let(LocalDate::parse)
        } catch (_: DateTimeException) {
            null
        }

        internal fun JSONArray.objects(): List<JSONObject> = (0 until length()).mapNotNull(::optJSONObject)
    }
}

data class LiveItem(val text: String, val done: Boolean)

/** What the notification of an event shows on certain [days]. */
data class LiveCard(
    val id: String,
    val days: Set<LocalDate>,
    val title: String,
    /** Shown after the date if there is nothing to tick: the folder, or the first line of the notes. */
    val detail: String,
    val items: List<LiveItem>,
    /** Whether the app is locked. It then does not hand over any names either. */
    val hidden: Boolean,
    /** Whether it starts by itself on its day. */
    val auto: Boolean,
    /** The number of the ordinary notification of the event, whose place it takes. */
    val old: Int?,
    /** What that one says after each of the [days]. Empty if the event has none. */
    val rests: Map<LocalDate, LiveRest> = emptyMap(),
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("days", JSONArray(days.map { it.toString() }))
        .put("title", title)
        .put("detail", detail)
        .put("items", JSONArray(items.map { JSONObject().put("text", it.text).put("done", it.done) }))
        .put("hidden", hidden)
        .put("auto", auto)
        .putOpt("old", old)
        .put("rests", JSONObject().also { all -> rests.forEach { (day, rest) -> all.put("$day", rest.toJson()) } })

    companion object {
        fun parse(json: JSONObject): LiveCard? {
            val days = json.optJSONArray("days") ?: return null
            val items = json.optJSONArray("items") ?: JSONArray()
            val id = json.optString("id").ifEmpty { return null }
            val old = if (json.has("old")) json.optInt("old") else null
            val rests = json.optJSONObject("rests") ?: JSONObject()
            return LiveCard(
                id = id,
                days = (0 until days.length()).mapNotNull { LivePlan.dayOf(days.optString(it)) }.toSet(),
                title = json.optString("title"),
                detail = json.optString("detail"),
                items = (0 until items.length()).mapNotNull(items::optJSONObject)
                    .map { LiveItem(it.optString("text"), it.optBoolean("done")) },
                hidden = json.optBoolean("hidden"),
                auto = json.optBoolean("auto"),
                old = old,
                rests = if (old == null) emptyMap() else rests.keys().asSequence().mapNotNull { key ->
                    val day = LivePlan.dayOf(key) ?: return@mapNotNull null
                    rests.optJSONObject(key)?.let { day to LiveRest.parse(it, id, old) }
                }.toMap(),
            )
        }
    }
}

/** The ordinary notification of an event, which stays on the days in between. */
data class LiveRest(
    val event: String,
    /** Its number. */
    val id: Int,
    /** Empty while the app is locked. */
    val title: String,
    val text: String,
    /** In percent. */
    val progress: Int,
) {
    fun toJson(): JSONObject = JSONObject().put("title", title).put("text", text).put("progress", progress)

    companion object {
        fun parse(json: JSONObject, event: String, id: Int) = LiveRest(
            event, id, json.optString("title"), json.optString("text"), json.optInt("progress")
        )
    }
}

/** What is known about the notification of an event on a day. */
data class LiveState(
    val event: String,
    val day: LocalDate,
    val ended: Boolean = false,
    /** Whether it came by itself, so that it goes if that is switched off. */
    val auto: Boolean = false,
    /** Whether there was something left to do while it was shown. Only then it can be "All done". */
    val hadOpen: Boolean = false,
    /** Since when all is done, or 0. */
    val doneAt: Long = 0,
    /** When an item was ticked in it last. */
    val ticked: Long = 0,
    /** Whether the ordinary notification is back since. */
    val rested: Boolean = false,
) {
    fun isOf(event: String, day: LocalDate) = this.event == event && this.day == day

    fun toJson(): JSONObject = JSONObject()
        .put("event", event)
        .put("day", day.toString())
        .put("ended", ended)
        .put("auto", auto)
        .put("hadOpen", hadOpen)
        .put("doneAt", doneAt)
        .put("ticked", ticked)
        .put("rested", rested)

    companion object {
        fun parse(json: JSONObject): LiveState? = LiveState(
            event = json.optString("event").ifEmpty { return null },
            day = LivePlan.dayOf(json.optString("day")) ?: return null,
            ended = json.optBoolean("ended"),
            auto = json.optBoolean("auto"),
            hadOpen = json.optBoolean("hadOpen"),
            doneAt = json.optLong("doneAt"),
            ticked = json.optLong("ticked"),
            rested = json.optBoolean("rested"),
        )
    }
}

/** What is on the screen for an event, until [until]. */
data class LiveView(val card: LiveCard, val day: LocalDate, val isDone: Boolean, val until: Instant) {
    val total = card.items.size
    val done = card.items.count { it.done }

    /** What "Done" ticks. Null if there is nothing to do, or it must not be shown. */
    val next: String? = card.items.firstOrNull { !it.done }?.text

    /** A list that was done before says nothing about today. */
    val hasProgress = next != null || isDone

    /** "3 of 8", or shorter if Android would cut it off. Null if there is no progress. */
    val count: String?
        get() = if (!hasProgress) null
        else listOf("$done of $total", "$done/$total", "${done * 100 / total}%")
            .first { it.length <= MAX_CHIP }

    /** The lengths of the parts of the bar: one for each item, unless they would be too small. */
    val segments: List<Int> get() = if (total <= MAX_SEGMENTS) List(total) { 1 } else listOf(total)

    companion object {
        const val MAX_CHIP = 7
        const val MAX_SEGMENTS = 10
    }
}

/** One press of "Done" that the app has not saved yet. Items are told apart by their text. */
data class LiveTick(val id: String, val event: String, val item: String, val at: Long) {
    fun toJson(): JSONObject =
        JSONObject().put("id", id).put("event", event).put("item", item).put("at", at)

    companion object {
        fun parse(line: String): LiveTick? = try {
            val json = JSONObject(line)
            LiveTick(
                json.getString("id"), json.getString("event"), json.getString("item"), json.getLong("at")
            )
        } catch (_: JSONException) {
            null
        }
    }
}

/** The only owner of the plan and the inbox in [folder], as [CareFiles] is of its two files. */
class LiveFiles(folder: File) {
    private val planFile = File(folder, "live_plan.json")
    private val inboxFile = File(folder, "live_inbox.jsonl")

    fun <T> locked(action: LiveFiles.() -> T): T = synchronized(lock) { action() }

    /** The plan without what is in the inbox. */
    fun readPlan(): LivePlan = locked {
        val plan = try {
            planFile.readIfThere()?.let(LivePlan::parse) ?: LivePlan()
        } catch (_: JSONException) {
            // Damaged. The app sends a new one when it is opened.
            LivePlan()
        }
        readInbox().fold(plan, LivePlan::after)
    }

    fun writePlan(plan: LivePlan) = locked {
        if (plan != LivePlan() || planFile.exists()) planFile.replaceWith(plan.toJson().toString())
    }

    /** Takes over new cards from the app. Throws a [JSONException] if [json] is not a plan. */
    fun replaceCards(json: String) = locked {
        writePlan(readPlan().copy(cards = LivePlan.parse(json).cards))
    }

    fun readInbox(): List<LiveTick> = locked {
        inboxFile.readIfThere()?.lines()?.mapNotNull(LiveTick::parse) ?: emptyList()
    }

    /** Returns whether [tick] was taken, see [LivePlan.accepts]. */
    fun add(tick: LiveTick): Boolean = locked {
        if (!readPlan().accepts(tick)) return@locked false
        writeInbox(readInbox() + tick)
        true
    }

    /** Removes the ticks that the app has saved, and no others. */
    fun confirm(ids: Collection<String>) = locked {
        // First, or the plan would no longer know that they were done.
        writePlan(readPlan())
        writeInbox(readInbox().filter { it.id !in ids })
    }

    private fun writeInbox(ticks: List<LiveTick>) =
        inboxFile.replaceWith(ticks.joinToString("") { "${it.toJson()}\n" })

    companion object {
        private val lock = Any()
    }
}
