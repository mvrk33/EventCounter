package com.mvrk.event_counter

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.time.LocalDate
import java.util.Calendar

/** Offered separately in the launcher, with a larger default size. */
class EventCounterLargeWidgetProvider : EventCounterWidgetProvider()

open class EventCounterWidgetProvider : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_NEW_DAY, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> {
                val ids = allWidgetIds(context)
                if (ids.isNotEmpty()) refresh(context, ids)
            }
        }
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        // Called for each size separately.
        if (allWidgetIds(context).isEmpty()) {
            alarmManager(context).cancel(newDayIntent(context))
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val data = HomeWidgetPlugin.getData(context)
        val knownIds = getKnownWidgetIds(data)
        var idsChanged = false

        for (appWidgetId in appWidgetIds) {
            val idStr = appWidgetId.toString()
            val isNew = !knownIds.contains(idStr)
            if (isNew) {
                // NEW widget — absorb pending config if Flutter set one up
                // A leftover from a widget that was not placed after all is too old.
                val pendingTitle = data.getString(PENDING_TITLE, null)
                    ?.takeIf { isRecent(data, PENDING_TIME, PENDING_MILLIS) }
                if (pendingTitle != null) {
                    val editor = data.edit()
                    editor.putString(perKey(idStr, "title"),      pendingTitle)
                    editor.putInt   (perKey(idStr, "count_num"),  data.getInt(PENDING_COUNT_NUM, 0))
                    editor.putString(perKey(idStr, "count_unit"), data.getString(PENDING_COUNT_UNIT, "days") ?: "days")
                    editor.putString(perKey(idStr, "count_dir"),  data.getString(PENDING_COUNT_DIR, "left") ?: "left")
                    editor.putString(perKey(idStr, "emoji"),      data.getString(PENDING_EMOJI, "📅") ?: "📅")
                    editor.putBoolean(perKey(idStr, "transparent"), data.getBoolean(PENDING_TRANSPARENT, false))
                    editor.putString(perKey(idStr, "bg_color"),   data.getString(PENDING_BG_COLOR, "#CC5E6AD2") ?: "#CC5E6AD2")
                    editor.putBoolean(perKey(idStr, "show_emoji"), data.getBoolean(PENDING_SHOW_EMOJI, true))
                    editor.putBoolean(perKey(idStr, "show_title"), data.getBoolean(PENDING_SHOW_TITLE, true))
                    editor.putString(perKey(idStr, "text_color"), data.getString(PENDING_TEXT_COLOR, "#FFFFFFFF") ?: "#FFFFFFFF")
                    editor.putString(perKey(idStr, "event_mode"), "specific")
                    editor.putString(perKey(idStr, "event_id"),   data.getString(PENDING_EVENT_ID, null))
                    editor.putString(perKey(idStr, "schedule"),   data.getString(PENDING_SCHEDULE, null))
                    editor.putLong  (perKey(idStr, "set_up_time"), System.currentTimeMillis())
                    // Clear pending keys so the next widget addition starts fresh
                    clearPendingKeys(editor)
                    editor.apply()
                }
                knownIds.add(idStr)
                idsChanged = true
            }
            if (!data.contains(perKey(idStr, LIST_FROM))) {
                // One that was placed by an older version looks as before until it is made larger.
                val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
                val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                if (isNew || width > 0 && height > 0) {
                    data.edit()
                        .putString(perKey(idStr, LIST_FROM), if (isNew) "0x0" else "${width}x$height").apply()
                }
            }
            updateWidget(context, appWidgetManager, appWidgetId, data)
        }

        if (idsChanged) {
            data.edit().putString(KNOWN_IDS_KEY, knownIds.joinToString(",")).apply()
        }
        scheduleNewDay(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        val data = HomeWidgetPlugin.getData(context)
        val knownIds = getKnownWidgetIds(data)
        val editor = data.edit()
        for (appWidgetId in appWidgetIds) {
            val idStr = appWidgetId.toString()
            knownIds.remove(idStr)
            listOf("title","count_num","count_unit","count_dir","emoji",
                   "transparent","bg_color","show_emoji","show_title",
                   "text_color","event_mode","event_id","schedule","set_up_time",
                   LIST_FROM).forEach { field ->
                editor.remove(perKey(idStr, field))
            }
        }
        editor.putString(KNOWN_IDS_KEY, knownIds.joinToString(","))
        editor.apply()
    }

    /** On a new phone, the widgets have other numbers. Android calls [onUpdate] after this. */
    override fun onRestored(context: Context, oldWidgetIds: IntArray, newWidgetIds: IntArray) {
        super.onRestored(context, oldWidgetIds, newWidgetIds)
        val data = HomeWidgetPlugin.getData(context)
        val editor = data.edit()
        val moves = oldWidgetIds.zip(newWidgetIds)
        WidgetMove.changes(data.all, moves, System.currentTimeMillis()).forEach { (key, value) ->
            when (value) {
                null -> editor.remove(key)
                is Boolean -> editor.putBoolean(key, value)
                is Int -> editor.putInt(key, value)
                is Long -> editor.putLong(key, value)
                is String -> editor.putString(key, value)
            }
        }
        editor.apply()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        // Or the home screen may ask to set them up again.
        val done = Bundle().apply {
            putBoolean(AppWidgetManager.OPTION_APPWIDGET_RESTORE_COMPLETED, true)
        }
        val manager = AppWidgetManager.getInstance(context)
        newWidgetIds.forEach { manager.updateAppWidgetOptions(it, done) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateWidget(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
    }

    companion object {
        private const val KNOWN_IDS_KEY     = WidgetMove.KNOWN_IDS
        private const val ACTION_NEW_DAY     = "com.mvrk.event_counter.WIDGET_NEW_DAY"
        private const val PENDING_EVENT_ID   = "pending_w_event_id"
        private const val PENDING_SCHEDULE   = "pending_w_schedule"
        private const val PENDING_TITLE      = "pending_w_title"
        private const val PENDING_COUNT_NUM  = "pending_w_count_num"
        private const val PENDING_COUNT_UNIT = "pending_w_count_unit"
        private const val PENDING_COUNT_DIR  = "pending_w_count_dir"
        private const val PENDING_EMOJI      = "pending_w_emoji"
        private const val PENDING_TRANSPARENT= "pending_w_transparent"
        private const val PENDING_BG_COLOR   = "pending_w_bg_color"
        private const val PENDING_SHOW_EMOJI = "pending_w_show_emoji"
        private const val PENDING_SHOW_TITLE = "pending_w_show_title"
        private const val PENDING_TEXT_COLOR = "pending_w_text_color"

        /** The choice of only the list. */
        const val LIST = "list"

        /** From which size on a widget has a list, see [EventLayout.isLarger]. */
        private const val LIST_FROM = "list_from"

        const val DEFAULT_COLOR = "#CC5E6AD2"

        /** The id of the event whose widget was tapped. */
        const val EXTRA_EVENT = "widget_event"

        private fun allWidgetIds(context: Context): IntArray {
            val manager = AppWidgetManager.getInstance(context)
            return manager.getAppWidgetIds(
                ComponentName(context, EventCounterWidgetProvider::class.java)
            ) + manager.getAppWidgetIds(
                ComponentName(context, EventCounterLargeWidgetProvider::class.java)
            )
        }

        private const val PENDING_TIME = "pending_w_time"
        private const val PENDING_MILLIS = 10 * 60 * 1000L

        private fun isRecent(data: SharedPreferences, key: String, millis: Long): Boolean {
            val time = (data.all[key] as? Number)?.toLong() ?: return false
            return System.currentTimeMillis() - time in 0..millis
        }

        /**
         * Whether the widget is being added from an event in the app, where it was already set up.
         * Only right after it was placed, so that it can be changed later.
         */
        fun isAlreadySetUp(context: Context, widgetId: Int): Boolean {
            val data = HomeWidgetPlugin.getData(context)
            if (widgetId.toString() !in getKnownWidgetIds(data)) refresh(context, intArrayOf(widgetId))
            return isRecent(data, perKey(widgetId.toString(), "set_up_time"), 15 * 1000L)
        }

        /** Lets the widgets with the next event count a new one, until the app has taken it over. */
        fun addToSchedules(context: Context, entry: JSONObject) {
            val data = HomeWidgetPlugin.getData(context)
            val isHidden = data.getBoolean("w_events_hidden", false)
            val keys = getKnownWidgetIds(data)
                .filter { data.getString(perKey(it, "event_mode"), null) in listOf("nearest", LIST) }
                .map { perKey(it, "schedule") } + "w_schedule"
            data.edit().apply {
                for (key in keys) {
                    putString(key, WidgetSchedule.with(data.getString(key, null), entry, isHidden))
                }
                apply()
            }
            val ids = allWidgetIds(context)
            if (ids.isNotEmpty()) refresh(context, ids)
        }

        /** After the app has sent what is coming up. */
        fun redraw(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            for (id in allWidgetIds(context)) updateWidget(context, manager, id)
        }

        fun refresh(context: Context, ids: IntArray) =
            EventCounterWidgetProvider().onUpdate(context, AppWidgetManager.getInstance(context), ids)

        private fun perKey(widgetId: String, field: String) = "w_${widgetId}_$field"

        private fun getKnownWidgetIds(data: SharedPreferences): MutableSet<String> {
            val str = data.getString(KNOWN_IDS_KEY, "") ?: ""
            return if (str.isEmpty()) mutableSetOf() else str.split(",").toMutableSet()
        }

        private fun clearPendingKeys(editor: SharedPreferences.Editor) {
            editor.remove(PENDING_EVENT_ID)
            editor.remove(PENDING_TIME)
            editor.remove(PENDING_SCHEDULE)
            editor.remove(PENDING_TITLE)
            editor.remove(PENDING_COUNT_NUM)
            editor.remove(PENDING_COUNT_UNIT)
            editor.remove(PENDING_COUNT_DIR)
            editor.remove(PENDING_EMOJI)
            editor.remove(PENDING_TRANSPARENT)
            editor.remove(PENDING_BG_COLOR)
            editor.remove(PENDING_SHOW_EMOJI)
            editor.remove(PENDING_SHOW_TITLE)
            editor.remove(PENDING_TEXT_COLOR)
        }

        private fun alarmManager(context: Context) =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        private fun newDayIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, EventCounterWidgetProvider::class.java).setAction(ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        /**
         * Redraw shortly after midnight. The alarm does not wake the phone: if it is asleep, the
         * widget updates as soon as it is next used, which is when it can be seen.
         */
        private fun scheduleNewDay(context: Context) {
            val midnight = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 5)
                set(Calendar.MILLISECOND, 0)
            }
            alarmManager(context).setWindow(
                AlarmManager.RTC, midnight.timeInMillis, 10 * 60 * 1000L, newDayIntent(context)
            )
        }

        /** Render a single widget instance, preferring per-widget keys, falling back to global. */
        fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            data: SharedPreferences
        ) {
            val idStr = appWidgetId.toString()
            val hasPerWidget = data.contains(perKey(idStr, "title"))

            var title: String; var countNum: Int; var countUnit: String
            var countDir: String; var emoji: String; val transparent: Boolean
            val bgColorStr: String; val showEmojiCfg: Boolean
            val showTitleCfg: Boolean; val textColorStr: String

            if (hasPerWidget) {
                title        = data.getString(perKey(idStr, "title"),      "No events") ?: "No events"
                countNum     = data.getInt   (perKey(idStr, "count_num"),  0)
                countUnit    = data.getString(perKey(idStr, "count_unit"), "days") ?: "days"
                countDir     = data.getString(perKey(idStr, "count_dir"),  "left") ?: "left"
                emoji        = data.getString(perKey(idStr, "emoji"),      "📅") ?: "📅"
                transparent  = data.getBoolean(perKey(idStr, "transparent"), false)
                bgColorStr   = data.getString(perKey(idStr, "bg_color"),   "#CC5E6AD2") ?: "#CC5E6AD2"
                showEmojiCfg = data.getBoolean(perKey(idStr, "show_emoji"), true)
                showTitleCfg = data.getBoolean(perKey(idStr, "show_title"), true)
                textColorStr = data.getString(perKey(idStr, "text_color"), "#FFFFFFFF") ?: "#FFFFFFFF"
            } else {
                // Fallback: global keys written by pushEvents (existing / pre-update widgets)
                title        = data.getString("w_title",      "No events") ?: "No events"
                countNum     = data.getInt   ("w_count_num",  0)
                countUnit    = data.getString("w_count_unit", "days") ?: "days"
                countDir     = data.getString("w_count_dir",  "left") ?: "left"
                emoji        = data.getString("w_emoji",      "📅") ?: "📅"
                transparent  = data.getBoolean("w_transparent", false)
                bgColorStr   = data.getString("w_bg_color",   "#CC5E6AD2") ?: "#CC5E6AD2"
                showEmojiCfg = data.getBoolean("w_show_emoji", true)
                showTitleCfg = data.getBoolean("w_show_title", true)
                textColorStr = data.getString("w_text_color", "#FFFFFFFF") ?: "#FFFFFFFF"
            }

            // The stored numbers are from the last time the app ran. Prefer counting from today,
            // which is possible for all widgets the app has updated since schedules were added.
            val schedule = data.getString(if (hasPerWidget) perKey(idStr, "schedule") else "w_schedule", null)
            val count = WidgetSchedule.countFor(schedule, countUnit, LocalDate.now())
            // A list that yields nothing is from an older version and has run out.
            val isOutdated = count == null && schedule != null && schedule != "[]"
            // Before the app has run, or when there is nothing to count.
            val isEmpty = count == null && (schedule != null || !data.contains("w_title"))
            var isToday = countNum == 0
            count?.let {
                // Without a name while the app is locked.
                title = it.title.ifEmpty { context.getString(R.string.widget_name_hidden) }
                emoji = it.emoji
                countNum = it.number
                countUnit = it.unit
                countDir = it.direction
                isToday = it.isToday
            }

            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            // In portrait a widget has the minimum width and the maximum height.
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
            val fontScale = context.resources.configuration.fontScale
            val mode = data.getString(perKey(idStr, "event_mode"), null)
            val label =
                if (isOutdated) context.getString(R.string.widget_open_app)
                else if (isEmpty) context.getString(
                    // There can be others.
                    when (mode) {
                        "specific" -> R.string.widget_event_gone
                        "pinned" -> R.string.widget_none_pinned
                        else -> R.string.widget_no_events
                    }
                )
                else if (isToday) context.getString(R.string.widget_today)
                else "$countUnit $countDir"

            val stored = try { Color.parseColor(bgColorStr) } catch (_: Exception) { Color.parseColor(DEFAULT_COLOR) }
            val keepsColour = WidgetSchedule.keepsColour(mode, bgColorStr)
            val cardColour = when {
                keepsColour -> stored
                count?.color != null -> 0xFF000000.toInt() or count.color
                // Nothing to show, or the app has not run since the update.
                mode == "specific" && !isEmpty -> stored
                else -> 0xFF000000.toInt() or WidgetPlan.DEFAULT_ACCENT
            }
            /** The card for a place of [width] and [height] dp. With [inList], it is part of a larger widget. */
            fun draw(width: Int, height: Int, inList: WaveCard.Corners?): RemoteViews {
                val usualHeight = WidgetSchedule.usualHeight(height, fontScale)
                // The card of the app needs some room. Smaller ones have the number in the middle.
                val isCard = inList != null || width >= 100 && usualHeight >= 100
                val views = RemoteViews(
                    context.packageName,
                    if (isCard) R.layout.event_card_widget else R.layout.event_counter_widget
                )
                // Nobody could read white words on the ground of the list.
                val isTransparent = transparent && inList == null
                val textColor = when {
                    !isTransparent && !keepsColour -> Color.WHITE
                    else -> try { Color.parseColor(textColorStr) } catch (_: Exception) { Color.WHITE }
                }
                views.setViewVisibility(R.id.widget_card, if (isTransparent) View.GONE else View.VISIBLE)
                if (!isTransparent) {
                    views.setImageViewBitmap(
                        R.id.widget_card,
                        WaveCard.bitmap(
                            context, cardColour, width, height, hasWaves = !keepsColour,
                            corners = inList ?: WaveCard.Corners.ALL
                        )
                    )
                }
                for (id in listOf(R.id.widget_count_number, R.id.widget_count_label, R.id.widget_title)) {
                    views.setTextColor(id, textColor)
                }
                views.setTextViewText(R.id.widget_title, title)
                // The card above a list is not higher for larger text, which must not lose its last line.
                val textScale = if (inList == null) fontScale else minOf(fontScale, CardFit.MAX_SCALE)
                fun textSize(id: Int, size: Float) = views.setTextViewTextSize(
                    id, TypedValue.COMPLEX_UNIT_SP, size * textScale / fontScale
                )

                if (isCard) {
                    // Next to the picture, the number needs at least half of the width.
                    val side = (minOf(width, usualHeight.toInt()) * 0.42f).coerceIn(40f, 92f)
                    val picture = if (!showEmojiCfg && !isEmpty) null else {
                        val pixels = (side * context.resources.displayMetrics.density).toInt()
                        if (isEmpty) FluentPictures.of(context, "🗓️", pixels)
                        else count?.picture?.let { FluentPictures.named(context, it, pixels) }
                            ?: FluentPictures.of(context, emoji, pixels)
                    }
                    views.setViewVisibility(
                        R.id.widget_picture, if (picture == null) View.GONE else View.VISIBLE
                    )
                    if (picture != null) views.setImageViewBitmap(R.id.widget_picture, picture)
                    val room = width - if (picture == null) 0 else side.toInt()
                    val hasNumber = !isEmpty && !isToday
                    views.setViewVisibility(
                        R.id.widget_count_number, if (hasNumber) View.VISIBLE else View.GONE
                    )
                    views.setTextViewText(R.id.widget_count_number, "$countNum")
                    val titleLines = if (usualHeight >= 150 && inList == null) 2 else 1
                    val numberSize = WidgetSchedule.numberSize(
                        "$countNum".length,
                        minOf(if (width >= 140) 48f else 38f, CardFit.number(height, textScale, titleLines)),
                        room, textScale
                    )
                    textSize(R.id.widget_count_number, numberSize)
                    views.setTextViewText(R.id.widget_count_label, label)
                    // Alone, it takes the place of the number.
                    textSize(
                        R.id.widget_count_label,
                        WidgetSchedule.labelSize(
                            label, if (hasNumber) 13f else if (isEmpty) 16f else 24f, room, textScale
                        )
                    )
                    val hasTitle = showTitleCfg && !isEmpty
                    views.setTextViewText(R.id.widget_title, if (hasTitle) title else "")
                    textSize(R.id.widget_title, if (width >= 140) 15f else 13f)
                    views.setInt(R.id.widget_title, "setMaxLines", titleLines)
                    // The number with its unit and the name need the room more.
                    val hasPlus = CardFit.hasPlus(width, height, textScale, numberSize)
                    views.setViewVisibility(R.id.widget_plus, if (hasPlus) View.VISIBLE else View.GONE)
                    if (hasPlus) {
                        views.setOnClickPendingIntent(R.id.widget_plus, WidgetReceiver.newEvent(context))
                    }
                } else {
                    val sign = if (isEmpty) "🗓️" else if (isToday) "🎉" else null
                    val numberSize = WidgetSchedule.numberSize(
                        if (sign != null) 2 else "$countNum".length, 38f, width, fontScale
                    )
                    val picture = sign?.let {
                        // As high as a line of this size.
                        FluentPictures.of(
                            context, it, TypedValue.applyDimension(
                                TypedValue.COMPLEX_UNIT_SP, numberSize * 1.2f, context.resources.displayMetrics
                            ).toInt()
                        )
                    }
                    if (picture != null) views.setImageViewBitmap(R.id.widget_count_picture, picture)
                    views.setViewVisibility(
                        R.id.widget_count_picture, if (picture == null) View.GONE else View.VISIBLE
                    )
                    views.setViewVisibility(
                        R.id.widget_count_number, if (picture == null) View.VISIBLE else View.GONE
                    )
                    views.setTextViewText(R.id.widget_count_number, sign ?: "$countNum")
                    textSize(R.id.widget_count_number, numberSize)
                    views.setTextViewText(R.id.widget_count_label, label)
                    textSize(R.id.widget_count_label, WidgetSchedule.labelSize(label, 11f, width, fontScale))
                }

                // Without an event, the tap only opens the app.
                val eventId = if (isEmpty) null
                    else count?.id ?: data.getString(perKey(idStr, "event_id"), null)
                val intent = Intent(context, AppActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    if (eventId != null) putExtra(EXTRA_EVENT, eventId)
                }
                // The number of the widget keeps it apart from the others. The event may not be part of the
                // action, or the taps of a widget that is not drawn again would keep opening the old one.
                val pendingIntent = PendingIntent.getActivity(
                    context, appWidgetId, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
                return views
            }

            val layout = EventLayout.of(
                width, height, fontScale, isList = mode == LIST,
                mayList = EventLayout.isLarger(
                    "${width}x$height", data.getString(perKey(idStr, LIST_FROM), null)
                )
            )
            // Before the app has run once, there is no list.
            val plan = if (layout.rows == 0) null
                else WidgetReceiver.files(context).readPlan().takeIf { it.isKnown }
            appWidgetManager.updateAppWidget(
                appWidgetId,
                if (plan == null) draw(width, height, inList = null)
                else ComingUpViews(context, plan).draw(
                    layout, width,
                    card = when (layout.place) {
                        EventLayout.Place.LIST -> null
                        // As wide as in event_list_beside.xml.
                        EventLayout.Place.BESIDE -> draw(width * 2 / 5, height, WaveCard.Corners.LEFT)
                        else -> draw(width, EventLayout.CARD_HEIGHT, WaveCard.Corners.TOP)
                    },
                    onCard = (count?.id ?: data.getString(perKey(idStr, "event_id"), null))
                        ?.let { it to count?.day },
                    isChosen = mode == "specific",
                )
            )
        }

        /** Convenience overload that fetches SharedPreferences internally. */
        fun updateWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
            updateWidget(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
        }
    }
}
