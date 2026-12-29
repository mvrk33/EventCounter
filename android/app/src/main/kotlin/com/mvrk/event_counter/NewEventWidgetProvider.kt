package com.mvrk.event_counter

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews

/** A plus that opens the small sheet for a new event over the home screen. */
class NewEventWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        draw(context, manager, ids)

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = draw(context, manager, intArrayOf(id))

    companion object {
        fun drawAll(context: Context) = draw(
            context, AppWidgetManager.getInstance(context),
            WidgetReceiver.idsOf(context, NewEventWidgetProvider::class.java)
        )

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val accent = WidgetReceiver.files(context).readPlan().accent
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
                val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
                val views = RemoteViews(context.packageName, R.layout.new_event_widget)
                views.setImageViewBitmap(
                    R.id.new_event_card,
                    WaveCard.bitmap(context, 0xFF000000.toInt() or accent, width, height)
                )
                val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
                val hasTitle = width >= 100 && height >= 72 + 34 * scale
                val hasHint = hasTitle && height >= 84 + 62 * scale
                views.setViewVisibility(R.id.new_event_title, if (hasTitle) View.VISIBLE else View.GONE)
                views.setViewVisibility(R.id.new_event_hint, if (hasHint) View.VISIBLE else View.GONE)
                views.setOnClickPendingIntent(R.id.new_event_root, WidgetReceiver.newEvent(context))
                manager.updateAppWidget(id, views)
            }
        }
    }
}
