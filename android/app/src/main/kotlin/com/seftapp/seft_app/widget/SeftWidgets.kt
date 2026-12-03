package com.seftapp.seft_app.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import com.seftapp.seft_app.MainActivity
import com.seftapp.seft_app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/*
 * Home-screen widgets. The Flutter side (lib/features/home_widgets/) writes
 * ready-to-show strings with home_widget; these providers only display them
 * and open the app (seftapp://open/<screen>) when tapped.
 */

private fun open(context: Context, screen: String) =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("seftapp://open/$screen"))

/** The data is for another day (app not opened since midnight). */
private fun isStale(data: SharedPreferences): Boolean {
    val day = data.getString("day", null) ?: return true
    return day != SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
}

class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_today).apply {
                if (isStale(widgetData)) {
                    setTextViewText(R.id.date, context.getString(R.string.widget_today_label))
                    setTextViewText(R.id.progress, context.getString(R.string.widget_stale))
                    setProgressBar(R.id.progress_bar, 100, 0, false)
                    setTextViewText(R.id.tasks, "")
                } else {
                    setTextViewText(R.id.date, widgetData.getString("date_label", ""))
                    setTextViewText(R.id.progress, widgetData.getString("progress", ""))
                    setProgressBar(R.id.progress_bar, 100, widgetData.getString("percent", "0")?.toIntOrNull() ?: 0, false)
                    setTextViewText(R.id.tasks, widgetData.getString("tasks", ""))
                }
                setOnClickPendingIntent(R.id.widget_root, open(context, "today"))
                setOnClickPendingIntent(R.id.add, open(context, "quickadd"))
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

class HabitsWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_habits).apply {
                if (isStale(widgetData)) {
                    setTextViewText(R.id.summary, "")
                    setTextViewText(R.id.habits, context.getString(R.string.widget_stale))
                } else {
                    setTextViewText(R.id.summary, widgetData.getString("habits_summary", ""))
                    setTextViewText(R.id.habits, widgetData.getString("habits", ""))
                }
                setOnClickPendingIntent(R.id.widget_root, open(context, "habits"))
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

class QuickAddWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_add).apply {
                setOnClickPendingIntent(R.id.widget_root, open(context, "quickadd"))
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
