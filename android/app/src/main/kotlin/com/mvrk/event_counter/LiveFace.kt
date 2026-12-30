package com.mvrk.event_counter

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/** A bar and what it counts, such as "1 of 3 done". */
data class LiveBar(val done: Int, val total: Int, val words: String) {
    /** The lengths of its parts: one for each item, unless they would be too small. */
    val segments: List<Int> get() = if (total <= MAX_SEGMENTS) List(total) { 1 } else listOf(total)

    private companion object {
        const val MAX_SEGMENTS = 10
    }
}

/**
 * All that a live or an ordinary notification says, whichever way Android lets it be drawn. The words are
 * here and not with the others in strings.xml, as they depend on each other and are tested together. Like
 * those of the app they are English, with its digits on every phone.
 */
data class LiveFace(
    val event: String,
    /** For everything that is not drawn by the app: Android 16, watches, screen readers. */
    val title: String,
    val text: String,
    /** Folded: "1000 days" above "Our wedding, today!". */
    val big: String,
    val line: String,
    /** Opened: "1000" above "days, today!" above "Our wedding". The last can be empty. */
    val huge: String,
    val under: String,
    val third: String,
    /** At the top of the screen, at most [MAX_CHIP] letters. */
    val chip: String,
    val bar: LiveBar?,
    val items: List<LiveItem>,
    val next: String?,
    /** Null while the app is locked. */
    val look: LiveLook?,
    val hasMedal: Boolean,
) {
    val isHidden get() = look == null

    /** On the button that ticks the next item. */
    val nextLabel: String?
        get() = next?.let { "✓ " + if (it.length <= MAX_LABEL) it else it.take(MAX_LABEL - 1).trimEnd() + "…" }

    /** The folded one without its bar, where large text leaves no room for it. */
    val lineWithCount: String
        get() = if (bar == null || items.isEmpty()) line else "${bar.words}, ${look?.name ?: line}"

    /** Which [items] to list if there is room for [most]: the last one done, and those that come next. */
    fun shown(most: Int): List<LiveItem> {
        if (items.size <= most) return items
        val open = items.indexOfFirst { !it.done }.let { if (it < 0) items.size else it }
        return items.drop((open - 1).coerceIn(0, items.size - most)).take(most)
    }

    companion object {
        const val MAX_CHIP = 7
        private const val MAX_LABEL = 22
        private val OLD_MILESTONE = Regex("(?!Today: )(.*): (\\d+ (?:day|year)s?) today")
        private val DAY = DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.ENGLISH)
        private val SHORT = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)
        private val YEAR = DateTimeFormatter.ofPattern("d MMM yyyy", Locale.ENGLISH)

        fun of(view: LiveView): LiveFace {
            val card = view.card
            val date = view.day.format(DAY)
            if (card.hidden) {
                val open = "Open the app to see it"
                return LiveFace(
                    event = card.id, title = "An event is today", text = "$open.",
                    big = "Today", line = "An event. $open.",
                    huge = "Today", under = "An event", third = "$open.",
                    chip = "Today", bar = null, items = emptyList(), next = null, look = null, hasMedal = false
                )
            }
            // From a version that sent only a title: "Today: Party" or "Our wedding: 1000 days today".
            val old = if (card.look == null) OLD_MILESTONE.matchEntire(card.title)?.groupValues else null
            val look = card.look ?: LiveLook(
                old?.get(1) ?: card.title.removePrefix("Today: "), WidgetPlan.DEFAULT_ACCENT, "", "", "",
                // It may be, as nothing says that it is not.
                isCalm = true
            )
            val name = look.name
            val end = if (look.isCalm) "" else "!"
            val head = old?.get(2) ?: card.heads[view.day]?.takeIf { it.isNotEmpty() }
            val (number, unit) = split(head)
            val bar = if (!view.hasProgress) null else counted(view.done, view.total)
            val doing = when {
                view.next != null -> "next: ${view.next}"
                view.isDone -> "all done"
                else -> null
            }
            val about = listOf(date, card.detail).filter { it.isNotEmpty() }.joinToString(" · ")
            return LiveFace(
                event = card.id,
                title = if (head == null) "Today: $name" else "$head today$end",
                text = when {
                    head != null -> "$name, ${doing ?: about}"
                    else -> doing?.replaceFirstChar(Char::uppercaseChar) ?: about
                },
                big = head ?: "Today",
                line = if (head == null) name else "$name, today$end",
                huge = if (number != null) number else head ?: "Today",
                under = when {
                    unit != null -> "$unit, today$end"
                    head != null -> "$name, today$end"
                    else -> name
                },
                third = when {
                    unit != null -> name
                    // The list says the rest.
                    bar != null -> date
                    else -> about
                },
                chip = when {
                    view.isDone -> "Done"
                    head != null -> if (head.length <= MAX_CHIP) head else head.filter(Char::isDigit).take(MAX_CHIP)
                    bar != null -> listOf(
                        "${view.done} of ${view.total}", "${view.done}/${view.total}", "${view.done * 100 / view.total}%"
                    ).first { it.length <= MAX_CHIP }
                    else -> "Today"
                },
                bar = bar,
                items = if (view.hasProgress) card.items else emptyList(),
                next = view.next,
                look = look,
                hasMedal = card.isMilestone && !look.isCalm,
            )
        }

        fun of(kept: LiveKept): LiveFace {
            val card = kept.keep.card
            val look = card.look
            val name = look?.name ?: "An event"
            // While the app is locked nothing says that it is not, and saying so would tell something.
            val isCalm = look?.isCalm ?: true
            val isAhead = kept.date != null
            val day = kept.date ?: kept.from ?: kept.today
            val days = Math.abs(ChronoUnit.DAYS.between(kept.today, day)).toInt()
            val count = if (days == 1) "1 day" else "$days days"
            val isNear = day.year == kept.today.year || Math.abs(ChronoUnit.DAYS.between(kept.today, day)) < 200
            val date = day.format(if (isNear) SHORT else YEAR)
            val unit = if (days == 1) "day" else "days"
            val big = when {
                days == 0 -> "Today"
                !isAhead -> count
                days == 1 -> "Tomorrow"
                // Nobody waits for the day of a death.
                isCalm -> "In $count"
                else -> "$count to go"
            }
            val since = if (isAhead) date else "since $date"
            val hasUnit = days > 0 && !(isAhead && (isCalm || days == 1))
            val done = card.items.count { it.done }
            val total = if (kept.date == null || kept.from == null) 0
            else ChronoUnit.DAYS.between(kept.from, kept.date).toInt()
            return LiveFace(
                event = card.id,
                title = big,
                text = "$name, $since",
                big = big,
                line = "$name, $since",
                huge = if (hasUnit) "$days" else big,
                under = when {
                    !hasUnit -> name
                    isAhead -> "$unit to go"
                    else -> "$unit $since"
                },
                third = if (hasUnit && isAhead) "$name, $date" else if (hasUnit) name else since,
                chip = "",
                bar = when {
                    card.items.isNotEmpty() -> counted(done, card.items.size)
                    // The time that went by. Not for what nobody waits for, or without a beginning.
                    isCalm || total <= days || days == 0 -> null
                    else -> LiveBar(total - days, total, "${total - days} of $total days")
                },
                items = card.items,
                next = card.items.firstOrNull { !it.done }?.text,
                look = look,
                hasMedal = false,
            )
        }

        private fun counted(done: Int, total: Int) = LiveBar(done, total, "$done of $total done")

        /** "1000 days" in its two parts. Not "Turns 60". */
        private fun split(head: String?): Pair<String?, String?> {
            val parts = head?.split(" ").orEmpty()
            return if (parts.size == 2 && parts[0].all(Char::isDigit)) parts[0] to parts[1] else null to null
        }
    }
}

/** How much a card has room for, as Android cuts off what is too high for it. In dp. */
object LiveRoom {
    /** Of an opened card. Android gives 256, and from 12 on a little less, as the buttons are its own. */
    private const val OPENED = 252f
    private const val OPENED_FRAMED = 232f
    private const val TOP = 100f
    private const val BUTTONS = 58f
    private const val ROW = 23f
    private const val PADDING = 10f

    /** Android's frame from 12 on: 52 before the card and 16 after it. */
    private const val FRAME = 68f
    /** On both sides of a notification. */
    private const val SHADE = 32f
    /** Beside the words of the opened card: their padding, and the space after the picture. */
    private const val WORDS_PADDING = 20f
    private const val PICTURE_MARGIN = 8f

    /** How much larger the words of the folded card are at most with [fontScale]. */
    fun foldedScale(fontScale: Float, isFramed: Boolean) =
        fontScale.coerceIn(0.85f, if (isFramed) 1.35f else 1.5f)

    /** Whether the folded card has room for the bar below its two lines. */
    fun hasBar(fontScale: Float, isFramed: Boolean) = fontScale <= if (isFramed) 1.06f else 1.2f

    fun openedScale(fontScale: Float) = fontScale.coerceIn(0.85f, 1.6f)

    /** Whether the opened card has room for its picture beside the words. */
    fun hasPicture(fontScale: Float) = fontScale <= 1.4f

    /** How many items the opened card lists. */
    fun rows(fontScale: Float, isFramed: Boolean): Int {
        val scale = openedScale(fontScale)
        val rest = if (isFramed) OPENED_FRAMED - TOP * maxOf(1f, scale * 0.85f) - PADDING
        else OPENED - TOP * maxOf(1f, scale * 0.85f) - BUTTONS
        return (rest / (ROW * scale)).toInt().coerceIn(1, 4)
    }

    /** How wide the picture of the opened card is on a phone that is [screen] wide. */
    fun sceneWidth(screen: Int, isFramed: Boolean): Int = if (!isFramed) 122 else if (screen < 350) 72 else 104

    /** What is left for the words of the opened card. */
    fun wordsWidth(screen: Int, fontScale: Float, isFramed: Boolean): Float =
        screen - SHADE - WORDS_PADDING - (if (isFramed) FRAME else 0f) -
            if (hasPicture(fontScale)) sceneWidth(screen, isFramed) + PICTURE_MARGIN else 0f

    /** [size], or as much smaller as it takes for words that are [width] wide in it to fit into [room]. */
    fun fit(size: Float, width: Float, room: Float): Float = if (width <= room) size else size * room / width

    /** Of the large words of the opened card, beside its picture, if they [fit]. */
    fun hugeSize(text: String, fontScale: Float, isFramed: Boolean): Float = when {
        text.length <= 5 -> 40f
        text.length <= 8 -> if (isFramed) 25f else 30f
        else -> if (isFramed) 20f else 24f
    } * fontScale.coerceIn(0.85f, if (isFramed) 1.1f else 1.2f)
}
