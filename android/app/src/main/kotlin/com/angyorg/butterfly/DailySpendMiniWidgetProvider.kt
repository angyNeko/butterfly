package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.widget.RemoteViews

/**
 * Adaptive 2x1 / 1x2 compact HyperOS widget showing the color-changing
 * half-circle daily spend gauge, Today's spend, and Total Owed.
 * Automatically switches between wide (2x1) and tall (1x2) layouts when resized.
 */
class DailySpendMiniWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        updateWidget(context, appWidgetManager, appWidgetId)
    }

    companion object {
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, DailySpendMiniWidgetProvider::class.java)
            )
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val options = manager.getAppWidgetOptions(appWidgetId)
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
            val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 40)
            val isTall = minHeight > minWidth

            val layoutId = if (isTall) {
                R.layout.widget_daily_mini_tall
            } else {
                R.layout.widget_daily_mini_wide
            }
            val views = RemoteViews(context.packageName, layoutId)
            val snapshot = WidgetDataStore.loadSnapshot(context)

            val todayCompact = snapshot?.optString("todayCompact", "₱0") ?: "₱0"
            val ratio = snapshot?.optDouble("dailyRatio", 0.0) ?: 0.0
            val isOver = snapshot?.optBoolean("isOverLimit", false) ?: false
            val statusText = snapshot?.optString("dailyStatusText", "₱1k left") ?: "₱1k left"
            val owedCompact = snapshot?.optString("totalOwedCompact", "₱0") ?: "₱0"

            views.setInt(
                R.id.widget_mini_root,
                "setBackgroundResource",
                if (isOver) R.drawable.widget_bg_daily_over else R.drawable.widget_bg_daily
            )

            val gaugeBitmap = WidgetDataStore.renderHalfCircleGaugeBitmap(
                ratio = ratio,
                width = 160,
                height = 100,
                strokeWidth = 18f,
                centerAmount = "${(ratio * 100).toInt()}%"
            )
            views.setImageViewBitmap(R.id.widget_mini_gauge, gaugeBitmap)
            views.setTextViewText(R.id.widget_mini_today, todayCompact)
            views.setTextViewText(
                R.id.widget_mini_sub,
                if (isTall) "Owed $owedCompact" else "$statusText · Owed $owedCompact"
            )
            if (isOver) {
                views.setTextColor(R.id.widget_mini_sub, WidgetDataStore.gaugeColorForRatio(ratio))
            }

            views.setOnClickPendingIntent(
                R.id.widget_mini_root,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_OPEN_HOME, 7301)
            )
            if (isTall) {
                views.setOnClickPendingIntent(
                    R.id.widget_mini_scan,
                    WidgetDataStore.buildLaunchIntent(
                        context,
                        WidgetDataStore.ACTION_SCAN_RECEIPT,
                        7302
                    )
                )
            }

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
