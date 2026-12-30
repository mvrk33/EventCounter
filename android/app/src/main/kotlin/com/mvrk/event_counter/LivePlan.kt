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
 * over [cards] with what they show, and this decides from when until when. The same for [keeps], the
 * ordinary notifications that are there on all other days. It has no Android code, so that it can be
 * tested.
 */
data class LivePlan(
    val cards: List<LiveCard> = emptyList(),
    val keeps: List<LiveKeep> = emptyList(),
    /** One for each event and day on which it was started. Those that ended stay, so none returns. */
    val states: List<LiveState> = emptyList(),
    /** What the user did with the [keeps]. */
    val touched: List<LiveTouched> = emptyList(),
) {
    /** What to show now, the ordinary ones too, the plan after that, and when to look again. */
    class Step(
        val show: List<LiveView>, val keeps: List<LiveKept>, val plan: LivePlan, val nextTime: Instant?,
    )

    private fun cardOf(event: String, day: LocalDate) = cards.find { it.id == event && day in it.days }

    /**
     * What to do [now]. Without [canShow], the user does not allow the live notifications now, and without
     * [canKeep] none at all.
     *
     * What has not ended is shown again if it is missing, for example after a restart of the phone or
     * while it was not allowed. Only "End" and swiping it away end it early, and Android tells of both.
     */
    fun step(now: Instant, zone: ZoneId, canShow: Boolean, canKeep: Boolean = canShow): Step {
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
        val after = (known + started).map(::next)

        // The ordinary one gives way to the live one, and stays away for that day if it was ended.
        fun givesWay(event: String) = after.any { it.isOf(event, today) } ||
            cards.any { it.id == event && it.auto && today in it.days }
        val kept = if (!canKeep) emptyList() else keeps
            .filterNot { givesWay(it.card.id) }
            .mapNotNull { it.on(today) }
            .filter { kept -> touched.none { it.event == kept.keep.card.id && it.away == kept.key } }

        val later = cards.filter { it.auto }.flatMap { card ->
            card.days.filter { day -> day.isAfter(today) && after.none { it.isOf(card.id, day) } }
        } + after.filter { !it.ended && it.day.isAfter(today) }.map { it.day }
        val times = show.map { it.until } + later.map { it.atStartOfDay(zone).toInstant() } +
            // The days are counted.
            listOfNotNull(tomorrow.takeIf { canKeep && keeps.isNotEmpty() })
        return Step(show, kept, copy(states = after), times.filter { it.isAfter(now) }.minOrNull())
    }

    /** The user wants to keep [event] in view, also if it was ended today. */
    fun started(event: String, today: LocalDate): LivePlan =
        if (cardOf(event, today) == null) this
        else copy(states = states.filterNot { it.isOf(event, today) } + LiveState(event, today))

    /** With "End", or by swiping it away. */
    fun ended(event: String, day: LocalDate) = copy(
        states = states.filterNot { it.isOf(event, day) } + LiveState(event, day, ended = true)
    )

    /** The user swiped the ordinary one of [event] away. It stays away until the day with that [key] is over. */
    fun putAway(event: String, key: String) = touch(event) { it.copy(away = key) }

    private fun touch(event: String, change: (LiveTouched) -> LiveTouched) =
        if (keeps.none { it.card.id == event }) this
        else copy(
            touched = touched.filterNot { it.event == event } +
                change(touched.find { it.event == event } ?: LiveTouched(event))
        )

    /** Takes over what the app sends. Switched off and on again, an ordinary one is back. */
    fun with(cards: List<LiveCard>, keeps: List<LiveKeep>) = copy(
        cards = cards, keeps = keeps,
        touched = touched.filter { done -> keeps.any { it.card.id == done.event } },
    )

    /**
     * Whether [tick] is for something that is still to do. An item that was ticked, renamed or removed
     * meanwhile is not, and neither is the second of two quick taps, which would tick the item that has
     * just appeared.
     */
    fun accepts(tick: LiveTick) =
        (cards + keeps.map { it.card })
            .any { it.id == tick.event && LiveItem(tick.item, false) in it.items } &&
            (states.filter { it.event == tick.event }.map { it.ticked } +
                touched.filter { it.event == tick.event }.map { it.ticked })
                .none { tick.at - it in 0 until TAP_TIME.toMillis() }

    fun after(tick: LiveTick) = touch(tick.event) { it.copy(ticked = maxOf(it.ticked, tick.at)) }.copy(
        cards = cards.map { it.after(tick) },
        keeps = keeps.map { it.copy(card = it.card.after(tick)) },
        states = states.map {
            if (it.event == tick.event && !it.ended) it.copy(ticked = maxOf(it.ticked, tick.at)) else it
        },
    )

    fun toJson(): JSONObject = JSONObject()
        .put("cards", JSONArray().also { all -> cards.forEach { all.put(it.toJson()) } })
        .put("keeps", JSONArray().also { all -> keeps.forEach { all.put(it.toJson()) } })
        .put("states", JSONArray().also { all -> states.forEach { all.put(it.toJson()) } })
        .put("touched", JSONArray().also { all -> touched.forEach { all.put(it.toJson()) } })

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
                // An older version has none.
                keeps = plan.optJSONArray("keeps")?.objects().orEmpty().mapNotNull(LiveKeep::parse),
                states = plan.optJSONArray("states")?.objects().orEmpty().mapNotNull(LiveState::parse),
                touched = plan.optJSONArray("touched")?.objects().orEmpty().mapNotNull(LiveTouched::parse),
            )
        }

        fun dayOf(text: String?): LocalDate? = try {
            text?.let(LocalDate::parse)
        } catch (_: DateTimeException) {
            null
        }

        internal fun daysOf(json: JSONArray?): List<LocalDate> =
            if (json == null) emptyList() else (0 until json.length()).mapNotNull { dayOf(json.optString(it)) }

        internal fun JSONArray.objects(): List<JSONObject> = (0 until length()).mapNotNull(::optJSONObject)
    }
}

data class LiveItem(val text: String, val done: Boolean)

/** What the card of an event looks like, from LiveLook in live_cards.dart. */
data class LiveLook(
    val name: String,
    /** Without the part for how opaque it is. White words can be read on it. */
    val color: Int,
    /** Both of assets/fluent. The second is a small one, or empty. */
    val picture: String,
    val beside: String,
    /** What the event is about, as a Scene of scene_art.dart. */
    val scene: String,
    /** Whether it is nothing to celebrate. */
    val isCalm: Boolean,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("name", name).put("color", color).put("picture", picture).put("beside", beside)
        .put("scene", scene).put("calm", isCalm)

    companion object {
        fun parse(json: JSONObject) = LiveLook(
            name = json.optString("name"),
            color = json.optInt("color", WidgetPlan.DEFAULT_ACCENT),
            picture = json.optString("picture"),
            beside = json.optString("beside"),
            scene = json.optString("scene"),
            isCalm = json.optBoolean("calm"),
        )
    }
}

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
    /** Null if it is [hidden], or from a version of the app that did not know it. */
    val look: LiveLook? = null,
    /** What is large on some of the [days], such as "1000 days" or "Turns 60". */
    val heads: Map<LocalDate, String> = emptyMap(),
    /** Whether the day is that of a milestone. */
    val isMilestone: Boolean = false,
) {
    fun after(tick: LiveTick) =
        if (id != tick.event) this
        else copy(items = items.map { if (it.text == tick.item) it.copy(done = true) else it })

    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("days", JSONArray(days.map { it.toString() }))
        .put("title", title)
        .put("detail", detail)
        .put("items", JSONArray(items.map { JSONObject().put("text", it.text).put("done", it.done) }))
        .put("hidden", hidden)
        .put("auto", auto)
        .putOpt("old", old)
        .putOpt("look", look?.toJson())
        .put("heads", JSONObject().also { all -> heads.forEach { (day, head) -> all.put("$day", head) } })
        .put("milestone", isMilestone)

    companion object {
        fun parse(json: JSONObject): LiveCard? {
            val days = json.optJSONArray("days") ?: return null
            val items = json.optJSONArray("items") ?: JSONArray()
            val id = json.optString("id").ifEmpty { return null }
            val heads = json.optJSONObject("heads") ?: JSONObject()
            return LiveCard(
                id = id,
                days = LivePlan.daysOf(days).toSet(),
                title = json.optString("title"),
                detail = json.optString("detail"),
                items = (0 until items.length()).mapNotNull(items::optJSONObject)
                    .map { LiveItem(it.optString("text"), it.optBoolean("done")) },
                hidden = json.optBoolean("hidden"),
                auto = json.optBoolean("auto"),
                old = if (json.has("old")) json.optInt("old") else null,
                look = json.optJSONObject("look")?.let(LiveLook::parse),
                heads = heads.keys().asSequence().mapNotNull { key ->
                    LivePlan.dayOf(key)?.let { it to heads.optString(key) }
                }.toMap(),
                isMilestone = json.optBoolean("milestone"),
            )
        }
    }
}

/** The ordinary notification of an event, which is there on the days before and after. */
data class LiveKeep(
    /** Has no days. Its "old" is the number of this notification. */
    val card: LiveCard,
    /** The next ones, soonest first. */
    val dates: List<LocalDate>,
    /** When the time before the first of the [dates] began. */
    val from: LocalDate?,
    /** What the days are counted from once the [dates] are over. */
    val since: LocalDate?,
) {
    /** What it shows on [today]. Null if it has nothing to say, as the app has not run for too long. */
    fun on(today: LocalDate): LiveKept? {
        val next = dates.indexOfFirst { !it.isBefore(today) }
        return when {
            next >= 0 -> LiveKept(this, today, dates[next], (if (next == 0) from else dates[next - 1]))
            since != null && !since.isAfter(today) -> LiveKept(this, today, null, since)
            else -> null
        }
    }

    fun toJson(): JSONObject = card.toJson()
        .put("dates", JSONArray(dates.map { it.toString() }))
        .putOpt("from", from?.toString())
        .putOpt("since", since?.toString())

    companion object {
        fun parse(json: JSONObject): LiveKeep? = LiveKeep(
            card = LiveCard.parse(json.put("days", JSONArray()))?.takeIf { it.old != null } ?: return null,
            dates = LivePlan.daysOf(json.optJSONArray("dates")),
            from = LivePlan.dayOf(json.optString("from")),
            since = LivePlan.dayOf(json.optString("since")),
        )
    }
}

/** An ordinary one on [today]: before [date], or since [from] if there is none. */
data class LiveKept(val keep: LiveKeep, val today: LocalDate, val date: LocalDate?, val from: LocalDate?) {
    /** By which it is known what was put away. */
    val key: String get() = date?.toString() ?: "since"
}

/** What the user did with an ordinary one. */
data class LiveTouched(
    val event: String,
    /** Which was put away, see [LiveKept.key]. */
    val away: String = "",
    /** When an item was ticked in it last. */
    val ticked: Long = 0,
) {
    fun toJson(): JSONObject = JSONObject().put("event", event).put("away", away).put("ticked", ticked)

    companion object {
        fun parse(json: JSONObject): LiveTouched? = LiveTouched(
            json.optString("event").ifEmpty { return null }, json.optString("away"), json.optLong("ticked")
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

    companion object {
        fun parse(json: JSONObject): LiveState? = LiveState(
            event = json.optString("event").ifEmpty { return null },
            day = LivePlan.dayOf(json.optString("day")) ?: return null,
            ended = json.optBoolean("ended"),
            auto = json.optBoolean("auto"),
            hadOpen = json.optBoolean("hadOpen"),
            doneAt = json.optLong("doneAt"),
            ticked = json.optLong("ticked"),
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
        val sent = LivePlan.parse(json)
        writePlan(readPlan().with(sent.cards, sent.keeps))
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
