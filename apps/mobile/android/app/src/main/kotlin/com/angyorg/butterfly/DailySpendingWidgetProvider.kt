// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews

/**
 * HyperOS / Android 2x2 stackable home screen widget mirroring the Home screen:
 * - Half-circle daily spending gauge (Green -> Amber -> Orange -> Red when overspent)
 * - Left / Over-limit status label
 * - Total Amount Owed pill + one-tap Scan Receipt button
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
            val isOver = (snapshot?.optBoolean("isOverLimit", false) ?: false) || ratio > 1.0001
            val statusText = snapshot?.optString("dailyStatusText", "₱1k left") ?: "₱1k left"
            val monthLabel = snapshot?.optString("monthLabel", "") ?: ""
            val dueCompact = if (snapshot?.has("monthlyDueCompact") == true) {
                snapshot.optString("monthlyDueCompact", "₱0")
            } else {
                snapshot?.optString("totalOwedCompact", "₱0") ?: "₱0"
            }

            views.setInt(
                R.id.widget_daily_root,
                "setBackgroundResource",
                if (isOver) R.drawable.widget_bg_hyperos_frame_over
                else R.drawable.widget_bg_hyperos_frame
            )

            val gaugeBitmap = WidgetDataStore.renderSpeedometerGaugeBitmap(
                ratio = ratio,
                width = 320,
                height = 230,
                strokeWidth = 22f,
                centerAmount = todayCompact,
                centerSub = "/ $limitCompact",
                showNeedle = false
            )
            WidgetDataStore.setGaugeBitmap(views, R.id.widget_gauge_image, gaugeBitmap)
            views.setTextViewText(R.id.widget_status_text, statusText)
            views.setTextViewText(
                R.id.widget_owed_label,
                if (monthLabel.isNotEmpty()) "Due · $monthLabel" else "Due"
            )
            views.setTextViewText(R.id.widget_owed_amount, dueCompact)
            views.setTextColor(R.id.widget_status_text, WidgetDataStore.gaugeColorForRatio(ratio))

            views.setOnClickPendingIntent(
                R.id.widget_daily_root,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_OPEN_HOME, 7101)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_scan,
                WidgetDataStore.buildLaunchIntent(context, WidgetDataStore.ACTION_SCAN_RECEIPT, 7102)
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
