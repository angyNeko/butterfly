// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Color
import android.os.Bundle
import android.widget.RemoteViews

/**
 * Adaptive 2x1 / 1x2 compact slate-indigo glass widget showing the glowing
 * daily spend ring gauge, today's spend & limit status, and either 5-day
 * upcoming bills due (when present) or 7-day average spend.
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

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        updateWidget(context, appWidgetManager, appWidgetId)
        WidgetDataStore.markRenderedToday(context)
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
            val isTall = minWidth > 0 && minHeight > minWidth

            val layoutId = if (isTall) {
                R.layout.widget_daily_mini_tall
            } else {
                R.layout.widget_daily_mini_wide
            }
            val views = RemoteViews(context.packageName, layoutId)
            val snapshot = WidgetDataStore.loadSnapshot(context)

            val todayCompact = snapshot?.optString("todayCompact", "₱0") ?: "₱0"
            val limitCompact = snapshot?.optString("dailyLimitCompact", "₱1k") ?: "₱1k"
            val ratio = WidgetDataStore.resolveDailyRatio(snapshot)
            val pct = WidgetDataStore.resolveDailyPercent(snapshot, ratio)
            val isOver = (snapshot?.optBoolean("isOverLimit", false) ?: false) || ratio > 1.0001
            val statusText = snapshot?.optString("dailyStatusText", "₱1k left") ?: "₱1k left"
            val avgCompact = snapshot?.optString("avgCompact", "₱0") ?: "₱0"
            val dueSoonCount = snapshot?.optInt("dueSoonCount", 0) ?: 0
            val dueSoonCompact = snapshot?.optString("dueSoonCompact", "₱0") ?: "₱0"

            val bgRes = if (isTall) {
                if (isOver) R.drawable.widget_bg_hyperos_frame_over
                else R.drawable.widget_bg_hyperos_frame
            } else {
                if (isOver) R.drawable.widget_bg_hyperos_pill_over
                else R.drawable.widget_bg_hyperos_pill
            }
            views.setInt(R.id.widget_mini_root, "setBackgroundResource", bgRes)

            val gaugeBitmap = WidgetDataStore.renderRingGaugeBitmap(
                ratio = ratio,
                pct = pct,
                size = 180,
                strokeWidth = 20f
            )
            WidgetDataStore.setGaugeBitmap(
                context = context,
                appWidgetId = appWidgetId,
                views = views,
                viewId = R.id.widget_mini_gauge,
                bitmap = gaugeBitmap
            )
            views.setTextViewText(R.id.widget_mini_today, todayCompact)

            val statusColor = WidgetDataStore.gaugeColorForRatio(ratio)
            if (isTall) {
                views.setTextViewText(R.id.widget_mini_sub, statusText)
                views.setTextColor(R.id.widget_mini_sub, statusColor)
                views.setOnClickPendingIntent(
                    R.id.widget_mini_scan,
                    WidgetDataStore.buildLaunchIntent(
                        context,
                        WidgetDataStore.ACTION_ADD_TRANSACTION,
                        7302
                    )
                )
            } else {
                views.setTextViewText(R.id.widget_mini_limit, "/ $limitCompact")
                views.setTextViewText(R.id.widget_mini_sub, statusText)
                views.setTextColor(R.id.widget_mini_sub, statusColor)
                if (dueSoonCount > 0) {
                    views.setTextViewText(R.id.widget_mini_due, "Due 5d · $dueSoonCompact")
                    views.setTextColor(R.id.widget_mini_due, Color.parseColor("#FDE68A"))
                } else {
                    views.setTextViewText(R.id.widget_mini_due, "7d avg · $avgCompact")
                    views.setTextColor(R.id.widget_mini_due, Color.parseColor("#B8FFFFFF"))
                }
            }

            views.setOnClickPendingIntent(
                R.id.widget_mini_root,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_OPEN_HOME, 7301)
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
