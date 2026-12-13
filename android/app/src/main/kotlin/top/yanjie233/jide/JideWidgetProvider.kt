package top.yanjie233.jide

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

class JideWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, createViews(context, widgetData))
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    companion object {
        fun createViews(context: Context, widgetData: SharedPreferences): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.jide_widget)
            val launch = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
            views.setOnClickPendingIntent(R.id.widget_root, launch)
            val tasks = runCatching {
                JSONArray(widgetData.getString("widget_tasks", "[]") ?: "[]")
            }.getOrElse { JSONArray() }
            val count = (widgetData.all["pending_count"] as? Number)
                ?.toInt()?.coerceAtLeast(0) ?: tasks.length()
            views.setTextViewText(R.id.widget_count, context.getString(R.string.widget_count, count))
            val rows = intArrayOf(R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3)
            val titles = intArrayOf(R.id.widget_title_1, R.id.widget_title_2, R.id.widget_title_3)
            val priorities = intArrayOf(R.id.widget_priority_1, R.id.widget_priority_2, R.id.widget_priority_3)
            val dues = intArrayOf(R.id.widget_due_1, R.id.widget_due_2, R.id.widget_due_3)
            val names = intArrayOf(R.string.widget_urgent, R.string.widget_important, R.string.widget_normal, R.string.widget_low)
            val colors = intArrayOf(R.color.widget_urgent, R.color.widget_important, R.color.widget_normal, R.color.widget_low)
            var shown = 0
            if (count > 0) {
                for (index in 0 until tasks.length()) {
                    if (shown == rows.size) break
                    val task = tasks.optJSONObject(index) ?: continue
                    val title = task.optString("title").trim()
                    if (title.isEmpty() || title == "null") continue
                    val priority = task.optInt("priority", 3).coerceIn(0, 3)
                    val due = task.optString("due").takeIf { it.isNotBlank() && it != "null" }
                        ?: context.getString(R.string.widget_no_due)
                    views.setViewVisibility(rows[shown], View.VISIBLE)
                    views.setTextViewText(titles[shown], title)
                    views.setTextViewText(priorities[shown], context.getString(names[priority]))
                    views.setTextColor(priorities[shown], context.getColor(colors[priority]))
                    views.setTextViewText(dues[shown], due)
                    views.setOnClickPendingIntent(rows[shown], launch)
                    shown++
                }
            }
            for (index in shown until rows.size) {
                views.setViewVisibility(rows[index], View.GONE)
            }
            views.setViewVisibility(R.id.widget_empty, if (shown == 0) View.VISIBLE else View.GONE)
            views.setTextViewText(
                R.id.widget_empty,
                context.getString(if (count == 0) R.string.widget_empty else R.string.widget_open_tasks),
            )
            val updated = widgetData.getString("updated_at", null)
            val timestamp = updated?.let { value ->
                val date = runCatching {
                    OffsetDateTime.parse(value).atZoneSameInstant(ZoneId.systemDefault()).toLocalDateTime()
                }.getOrNull() ?: runCatching { LocalDateTime.parse(value) }.getOrNull()
                date?.format(DateTimeFormatter.ofPattern("M/d HH:mm"))
            }
            views.setTextViewText(
                R.id.widget_updated,
                if (timestamp == null) context.getString(R.string.widget_open_to_update)
                else context.getString(R.string.widget_updated, timestamp),
            )
            return views
        }
    }
}
