package com.mvrk.event_counter

/** Finds the settings of widgets that were restored on a new phone, where they have other numbers. */
object WidgetMove {
    /**
     * What to change in [data], the values stored for all widgets, if those in [moves] have the second
     * number instead of the first. Null means to remove a value.
     *
     * Android tells each size of the widget separately, right after each other. So a new number can be
     * the old one of a widget whose turn is still to come, and its values are put aside until then.
     */
    fun changes(data: Map<String, *>, moves: List<Pair<Int, Int>>, now: Long): Map<String, Any?> {
        val changes = mutableMapOf<String, Any?>()
        fun values(prefix: String) =
            data.filterKeys { it.startsWith(prefix) }.mapKeys { it.key.removePrefix(prefix) }
        /** Not if it was left over from moving to the phone before this one. */
        fun isAside(id: Int) = (data[aside(id) + TIME] as? Long)?.let { now - it in 0..HOUR } ?: false

        // All read before anything is changed, as the numbers can overlap here too.
        val found = moves.map { (old, new) -> new to values(if (isAside(old)) aside(old) else own(old)) }
        // With values put aside, its old number belongs to another widget by now.
        val free = moves.map { it.first }.filterNot(::isAside).toSet()
        val taken = moves.map { it.second }.toSet()
        val known = (data[KNOWN_IDS] as? String).orEmpty().split(",").filter { it.isNotEmpty() }

        for ((old, _) in moves) values(aside(old)).keys.forEach { changes[aside(old) + it] = null }
        for (old in free) values(own(old)).keys.forEach { changes[own(old) + it] = null }
        for (new in taken - free) {
            val others = values(own(new))
            if (others.isEmpty() && "$new" !in known) continue
            others.forEach { (field, value) ->
                changes[aside(new) + field] = value
                changes[own(new) + field] = null
            }
            changes[aside(new) + TIME] = now
        }
        for ((new, fields) in found) {
            (fields - TIME).forEach { (field, value) -> changes[own(new) + field] = value }
        }
        changes[KNOWN_IDS] = (known - free.map(Int::toString).toSet() + taken.map(Int::toString))
            .distinct().joinToString(",")
        return changes
    }

    /**
     * The same for a widget of [WidgetKind], which has its values beside those of the widgets for events
     * but must not be counted as one of them: the app writes to all in [KNOWN_IDS].
     */
    fun kindChanges(data: Map<String, *>, moves: List<Pair<Int, Int>>, now: Long): Map<String, Any?> {
        val changes = changes(data, moves, now)
        val own = moves.map { "${it.second}" }
        val known = (changes[KNOWN_IDS] as String).split(",").filter { it.isNotEmpty() && it !in own }
        return changes + (KNOWN_IDS to known.joinToString(","))
    }

    const val KNOWN_IDS = "known_widget_ids"
    private const val TIME = "put_aside"
    private const val HOUR = 60 * 60 * 1000L

    private fun own(id: Int) = "w_${id}_"
    private fun aside(id: Int) = "restored_${id}_"
}
