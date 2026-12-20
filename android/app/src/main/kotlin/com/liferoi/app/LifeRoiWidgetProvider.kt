package com.liferoi.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class LifeRoiWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, LifeRoiWidgetProvider::class.java)
            )
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE
            )
            val level = prefs.getLong("flutter.widget_level", 1L)
            val streak = prefs.getLong("flutter.widget_streak", 0L)
            val reclaimedMins = prefs.getLong("flutter.widget_reclaimed_mins", 0L)
            val topBucket = prefs.getString("flutter.widget_top_bucket", "") ?: ""

            val reclaimedHrs = String.format("%.1fh", reclaimedMins / 60.0)
            val subtext = if (topBucket.isNotEmpty()) {
                "Most time: $topBucket · Tap to Break the Scroll"
            } else {
                "Tap to Break the Scroll or check your Mirror"
            }

            val views = RemoteViews(context.packageName, R.layout.liferoi_widget)
            views.setTextViewText(R.id.widget_level_badge, "Lv $level · ${streak}d")
            views.setTextViewText(
                R.id.widget_reclaimed_text,
                "$reclaimedHrs reclaimed this week"
            )
            views.setTextViewText(R.id.widget_subtext, subtext)

            val launchIntent = Intent(context, MainActivity::class.java)
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            val swapIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("liferoi_action", "swap_timer")
            }
            val swapPending = PendingIntent.getActivity(
                context,
                1,
                swapIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_swap, swapPending)

            val vibeIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("liferoi_action", "vibe_check")
            }
            val vibePending = PendingIntent.getActivity(
                context,
                2,
                vibeIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_vibe, vibePending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
