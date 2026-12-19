// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Color
import android.widget.RemoteViews

/**
 * 2x2 Home Screen widget mirroring the redesigned Home DAILY SPENDING Hero card:
 * - Slate-indigo hero canvas (warm crimson tint when over limit)
 * - 180° half-circle arch gauge aligned with `DailySpendGaugeChart`
 * - Color-coded rounded status pill
 * - Frosted bottom stat bar (7-Day Avg + 5-Day Due or Month Spend) + one-tap `+ Log`
 */
class DailySpendingWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
        WidgetDataStore.markRenderedToday(context)
        WidgetDataStore.scheduleMidnightRefresh(context)
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetDataStore.scheduleMidnightRefresh(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        WidgetDataStore.cleanupWidgetImages(context, appWidgetIds)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        WidgetDataStore.cancelMidnightRefreshIfNoWidgets(context)
    }

    companion object {
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, DailySpendingWidgetProvider::class.java)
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
            val views = RemoteViews(context.packageName, R.layout.widget_daily_spending)
            val snapshot = WidgetDataStore.loadSnapshot(context)

            val todayCompact = snapshot?.optString("todayCompact", "₱0") ?: "₱0"
            val limitCompact = snapshot?.optString("dailyLimitCompact", "₱1k") ?: "₱1k"
            val ratio = WidgetDataStore.resolveDailyRatio(snapshot)
            val pct = WidgetDataStore.resolveDailyPercent(snapshot, ratio)
            val isOver = (snapshot?.optBoolean("isOverLimit", false) ?: false) || ratio > 1.0001
            val statusText = snapshot?.optString("dailyStatusText", "₱1k left") ?: "₱1k left"
            val avgCompact = snapshot?.optString("avgCompact", "₱0") ?: "₱0"
            val monthLabel = snapshot?.optString("monthLabel", "") ?: ""
            val monthCompact = snapshot?.optString("monthCompact", "₱0") ?: "₱0"
            val dueSoonCount = snapshot?.optInt("dueSoonCount", 0) ?: 0
            val dueSoonCompact = snapshot?.optString("dueSoonCompact", "₱0") ?: "₱0"

            views.setInt(
                R.id.widget_daily_root,
                "setBackgroundResource",
                if (isOver) R.drawable.widget_bg_hyperos_frame_over
                else R.drawable.widget_bg_hyperos_frame
            )

            val gaugeBitmap = WidgetDataStore.renderHalfCircleGaugeBitmap(
                ratio = ratio,
                width = 340,
                height = 196,
                strokeWidth = 22f,
                centerAmount = todayCompact,
                centerSub = "of $limitCompact · $pct%"
            )
            WidgetDataStore.setGaugeBitmap(
                context = context,
                appWidgetId = appWidgetId,
                views = views,
                viewId = R.id.widget_gauge_image,
                bitmap = gaugeBitmap
            )

            views.setTextViewText(R.id.widget_status_text, statusText)
            views.setInt(
                R.id.widget_status_text,
                "setBackgroundResource",
                WidgetDataStore.statusBadgeDrawableForRatio(ratio)
            )
            views.setTextColor(R.id.widget_status_text, Color.WHITE)

            // Frosted bottom stat bar: 7-Day Avg | Due 5d (when upcoming unpaid dues exist) or Month
            views.setTextViewText(R.id.widget_stat_left_label, "7-Day Avg")
            views.setTextViewText(R.id.widget_stat_left_value, avgCompact)
            if (dueSoonCount > 0) {
                views.setTextViewText(R.id.widget_stat_right_label, "Due 5d ($dueSoonCount)")
                views.setTextViewText(R.id.widget_stat_right_value, dueSoonCompact)
                views.setTextColor(R.id.widget_stat_right_value, Color.parseColor("#FDE68A"))
            } else {
                views.setTextViewText(
                    R.id.widget_stat_right_label,
                    if (monthLabel.isNotEmpty()) monthLabel else "Month"
                )
                views.setTextViewText(R.id.widget_stat_right_value, monthCompact)
                views.setTextColor(R.id.widget_stat_right_value, Color.WHITE)
            }

            views.setOnClickPendingIntent(
                R.id.widget_daily_root,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_OPEN_HOME, 7101)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_log,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_ADD_TRANSACTION, 7102)
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
