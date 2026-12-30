package com.mvrk.event_counter

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.drawable.BitmapDrawable
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.CheckedTextView
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.TextView
import android.widget.Toast
import kotlin.concurrent.thread

/**
 * Lets the user pick what a widget of [WidgetKind] shows, when it is added, later from its menu, and by a
 * tap if what was chosen is gone. Native, so that it opens at once: as [WidgetConfigActivity], which is
 * for the widgets with an event.
 */
class WidgetChoiceActivity : Activity() {
    private var widget = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var kind: WidgetKind

    /** What was chosen, while a second step is open. */
    private var chosen: List<String> = emptyList()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Backing out leaves the widget as it is, or does not add it.
        setResult(RESULT_CANCELED)
        widget = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget)
        val info = AppWidgetManager.getInstance(this).getAppWidgetInfo(widget)
        val found = info?.provider?.className?.let { name ->
            WidgetKind.entries.find { it.provider.name == name }
        }
        val list = found?.view?.choice
        if (found == null || list == null) {
            finish()
            return
        }
        kind = found
        chosen = savedInstanceState?.getStringArrayList(CHOSEN) ?: emptyList()
        title = if (list.most > 1) getString(list.question, list.most) else getString(list.question)
        show(list)
    }

    override fun onSaveInstanceState(state: Bundle) {
        super.onSaveInstanceState(state)
        state.putStringArrayList(CHOSEN, ArrayList(chosen))
    }

    private fun show(list: ChoiceList) {
        val isHidden = WidgetReceiver.files(this).readPlan().hidden
        val auto = WidgetChoice("", getString(list.auto), getString(R.string.widget_auto_detail))
        val board = MoreWidgets.files(this).read(BoardFiles.CHOICES, isHidden)
        val choices = listOf(auto) + WidgetChoice.all(board, list.list)
        val rows = ListView(this)
        val note = when {
            choices.size > 1 -> null
            isHidden -> R.string.widget_choice_locked
            else -> R.string.widget_choice_empty
        }
        if (note != null) {
            rows.addFooterView(TextView(this).apply {
                setText(note)
                textSize = 14f
                val space = dp(20)
                setPadding(space, dp(12), space, space)
            }, null, false)
        }
        rows.adapter = object : ArrayAdapter<WidgetChoice>(
            this,
            if (list.most > 1) android.R.layout.simple_list_item_multiple_choice
            else android.R.layout.simple_list_item_2,
            android.R.id.text1, choices
        ) {
            override fun getView(position: Int, old: View?, parent: ViewGroup): View =
                super.getView(position, old, parent).also { fill(it, choices[position]) }
        }
        if (list.most == 1) {
            rows.setOnItemClickListener { _, _, position, _ -> choose(choices.idsAt(position)) }
            setContentView(rows)
            return
        }
        rows.choiceMode = ListView.CHOICE_MODE_MULTIPLE
        val before = MoreWidgets.choiceOf(this, widget).orEmpty()
        choices.forEachIndexed { i, choice -> rows.setItemChecked(i, i > 0 && choice.id in before) }
        if (rows.checkedItemCount == 0) rows.setItemChecked(0, true)
        rows.setOnItemClickListener { _, _, position, _ ->
            val picked = WidgetChoice.after(position, checked(rows), list.most)
            choices.indices.forEach { rows.setItemChecked(it, it in picked) }
        }
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(rows, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
            addView(Button(this@WidgetChoiceActivity).apply {
                setText(R.string.widget_done)
                setOnClickListener { choose(checked(rows).flatMap { choices.idsAt(it) }) }
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        })
    }

    private fun List<WidgetChoice>.idsAt(position: Int) =
        listOfNotNull(getOrNull(position)?.id?.takeIf { it.isNotEmpty() })

    private fun checked(rows: ListView): Set<Int> {
        val all = rows.checkedItemPositions
        return (0 until all.size()).filter(all::valueAt).map(all::keyAt).toSortedSet()
    }

    private fun fill(row: View, choice: WidgetChoice) {
        val name = row.findViewById<TextView>(android.R.id.text1)
        val size = (name.textSize * 1.4f).toInt()
        val picture = FluentPictures.named(this, choice.picture, size)
        val words = if (picture == null) "${choice.emoji} ${choice.title}".trim() else choice.title
        name.text = if (name is CheckedTextView && choice.detail.isNotEmpty()) "$words\n${choice.detail}" else words
        name.compoundDrawablePadding = (name.textSize / 2).toInt()
        val image = picture?.let { BitmapDrawable(resources, it) }
        name.setCompoundDrawablesRelativeWithIntrinsicBounds(image, null, null, null)
        // Rows with a box for the tick have only one text.
        if (name !is CheckedTextView) row.findViewById<TextView>(android.R.id.text2).text = choice.detail
    }

    private fun choose(ids: List<String>) {
        chosen = ids
        val next = kind.view.next(this, widget, ids) ?: return finishWith()
        try {
            startActivityForResult(next, NEXT)
        } catch (_: ActivityNotFoundException) {
            finishWith()
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        if (request != NEXT) return
        // A photo may have to be fetched from the cloud first, which nothing else should wait for.
        thread {
            val isDone = if (result == RESULT_OK) kind.view.onResult(this, widget, data)
                else kind.view.isSetUp(this, widget)
            runOnUiThread {
                if (isDestroyed) return@runOnUiThread
                if (isDone) finishWith()
                else if (result == RESULT_OK) Toast.makeText(this, R.string.widget_try_another, Toast.LENGTH_LONG).show()
            }
        }
    }

    private fun finishWith() {
        MoreWidgets.choose(this, widget, chosen)
        val app = applicationContext
        CareReceiver.work.execute { MoreWidgets.draw(app, kind, intArrayOf(widget)) }
        // The app may be open behind this, and sends what belongs to the choice.
        WidgetReceiver.onChanged?.invoke()
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget))
        finish()
    }

    private fun dp(size: Int) = (size * resources.displayMetrics.density).toInt()

    private companion object {
        const val CHOSEN = "chosen"
        const val NEXT = 1
    }
}

/** One line of [WidgetChoiceActivity]. Without an [id], the widget moves on by itself. */
data class WidgetChoice(
    val id: String, val title: String, val detail: String = "",
    /** Of assets/fluent, or the [emoji] if there is none. */
    val picture: String = "", val emoji: String = "",
) {
    companion object {
        /** What the app sent as [list]: [{i: id, t: title, d: detail, p: picture, e: emoji}]. */
        fun all(board: WidgetBoard?, list: String): List<WidgetChoice> {
            val all = board?.json?.optJSONArray(list) ?: return emptyList()
            return (0 until all.length()).mapNotNull(all::optJSONObject).filter { it.optString("i").isNotEmpty() }
                .map {
                    WidgetChoice(
                        it.optString("i"), it.optString("t"), it.optString("d"), it.optString("p"), it.optString("e")
                    )
                }
        }

        /**
         * Which lines are ticked after a tap on [tapped] made it [picked]: the first line goes with no
         * other, and more than [most] are not possible.
         */
        fun after(tapped: Int, picked: Set<Int>, most: Int): Set<Int> = when {
            tapped == 0 || picked.isEmpty() -> setOf(0)
            (picked - 0).size > most -> picked - 0 - tapped
            else -> picked - 0
        }
    }
}
