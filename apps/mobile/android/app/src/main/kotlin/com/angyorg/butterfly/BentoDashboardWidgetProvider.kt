// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.view.View
import android.widget.RemoteViews

/**
 * HyperOS-inspired 4x2 Bento Dashboard home screen widget combining:
 * - Today's spending & remaining daily limit
 * - Monthly Due & To Collect
 * - Central Speedometer Dial with live needle & percentage
 * - Top 2 pinned Wallets/Cards with brand color dots
 * - 1-tap Receipt & + Add quick actions
 */
class BentoDashboardWidgetProvider : AppWidgetProvider() {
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
        private val rowIds = intArrayOf(
            R.id.bento_wallet_row_0,
            R.id.bento_wallet_row_1
        )
        private val dotIds = intArrayOf(
            R.id.bento_wallet_dot_0,
            R.id.bento_wallet_dot_1
        )
        private val nameIds = intArrayOf(
            R.id.bento_wallet_name_0,
            R.id.bento_wallet_name_1
        )
        private val amountIds = intArrayOf(
            R.id.bento_wallet_amount_0,
            R.id.bento_wallet_amount_1
        )

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, BentoDashboardWidgetProvider::class.java)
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
            val views = RemoteViews(context.packageName, R.layout.widget_bento_dashboard)
            val snapshot = WidgetDataStore.loadSnapshot(context)

            val todayCompact = snapshot?.optString("todayCompact", "₱0") ?: "₱0"
            val limitCompact = snapshot?.optString("dailyLimitCompact", "₱1k") ?: "₱1k"
            val ratio = WidgetDataStore.resolveDailyRatio(snapshot)
            val pct = WidgetDataStore.resolveDailyPercent(snapshot, ratio)
            val isOver = (snapshot?.optBoolean("isOverLimit", false) ?: false) || ratio > 1.0001
            val statusText = snapshot?.optString("dailyStatusText", "₱1k left") ?: "₱1k left"
            val monthLabel = snapshot?.optString("monthLabel", "") ?: ""
            val dueCompact = if (snapshot?.has("monthlyDueCompact") == true) {
                snapshot.optString("monthlyDueCompact", "₱0")
            } else {
                snapshot?.optString("totalOwedCompact", "₱0") ?: "₱0"
            }
            val toCollectCompact = snapshot?.optString("toCollectCompact", "₱0") ?: "₱0"

            views.setInt(
                R.id.widget_bento_root,
                "setBackgroundResource",
                if (isOver) R.drawable.widget_bg_hyperos_frame_over
                else R.drawable.widget_bg_hyperos_frame
            )

            // Left column: Today & Due
            views.setTextViewText(R.id.bento_today_amount, todayCompact)
            views.setTextViewText(R.id.bento_today_status, statusText)
            views.setTextColor(
                R.id.bento_today_status,
                WidgetDataStore.gaugeColorForRatio(ratio)
            )
            views.setTextViewText(
                R.id.bento_due_label,
                if (monthLabel.isNotEmpty()) "DUE · ${monthLabel.uppercase()}" else "DUE"
            )
            views.setTextViewText(R.id.bento_due_amount, dueCompact)
            views.setTextViewText(R.id.bento_collect_text, "In $toCollectCompact")

            // Center column: HyperOS Speedometer Dial with needle
            val gaugeBitmap = WidgetDataStore.renderSpeedometerGaugeBitmap(
                ratio = ratio,
                width = 280,
                height = 240,
                strokeWidth = 20f,
                centerAmount = "$pct%",
                centerSub = "/ $limitCompact",
                showNeedle = true
            )
            WidgetDataStore.setGaugeBitmap(views, R.id.bento_gauge_image, gaugeBitmap)

            // Right column: Top 2 Wallets
            val accounts = snapshot?.optJSONArray("accounts")
            val count = accounts?.length() ?: 0
            for (i in 0 until 2) {
                if (i < count && accounts != null) {
                    val acc = accounts.optJSONObject(i)
                    val name = acc?.optString("name", "") ?: ""
                    val amountText = acc?.optString("amountText", "") ?: ""
                    val colorVal = acc?.optInt("colorValue", 0xFF38BDF8.toInt()) ?: 0xFF38BDF8.toInt()
                    views.setViewVisibility(rowIds[i], View.VISIBLE)
                    WidgetDataStore.setGaugeBitmap(
                        views,
                        dotIds[i],
                        WidgetDataStore.renderColorDotBitmap(colorVal)
                    )
                    views.setTextViewText(nameIds[i], name)
                    views.setTextViewText(amountIds[i], amountText)
                } else if (i == 0 && count == 0) {
                    views.setViewVisibility(rowIds[0], View.VISIBLE)
                    WidgetDataStore.setGaugeBitmap(
                        views,
                        dotIds[0],
                        WidgetDataStore.renderColorDotBitmap(0xFF38BDF8.toInt())
                    )
                    views.setTextViewText(nameIds[0], "Open app")
                    views.setTextViewText(amountIds[0], "")
                } else {
                    views.setViewVisibility(rowIds[i], View.GONE)
                }
            }

            // Click actions per bento tile
            val openHomeIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_OPEN_HOME,
                7401
            )
            val openFinanceIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_OPEN_FINANCE,
                7402
            )
            val scanIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_SCAN_RECEIPT,
                7403
            )
            val addIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_ADD_TRANSACTION,
                7404
            )

            views.setOnClickPendingIntent(R.id.widget_bento_root, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_today, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_gauge, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_due, openFinanceIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_wallets, openFinanceIntent)
            views.setOnClickPendingIntent(R.id.bento_btn_scan, scanIntent)
            views.setOnClickPendingIntent(R.id.bento_btn_add, addIntent)

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
