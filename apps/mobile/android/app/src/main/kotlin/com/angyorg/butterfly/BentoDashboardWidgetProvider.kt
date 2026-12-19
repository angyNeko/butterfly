// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews

/**
 * 4x2 Mini Home Dashboard widget aligned with the redesigned Butterfly UI:
 * - Left: Daily Spend + dynamic Collect & Repay (emerald/rose glass) or 5-Day Due
 * - Center: Clean luminous 220° Daily Limit arch gauge (no dated mechanical needle)
 * - Right: Liquid Wallets total + top 2 pinned wallets/cards + `+ Log` & `Split` pills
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
            val liquidCompact = snapshot?.optString("liquidTotalCompact", "₱0") ?: "₱0"

            val toCollectMinor = snapshot?.optLong("toCollectMinor", 0L) ?: 0L
            val youOweMinor = snapshot?.optLong("youOweMinor", 0L) ?: 0L
            val toCollectCount = snapshot?.optInt("toCollectCount", 0) ?: 0
            val toRepayCount = snapshot?.optInt("toRepayCount", 0) ?: 0
            val toCollectCompact = snapshot?.optString("toCollectCompact", "₱0") ?: "₱0"
            val youOweCompact = snapshot?.optString("youOweCompact", "₱0") ?: "₱0"
            val dueSoonCount = snapshot?.optInt("dueSoonCount", 0) ?: 0
            val dueSoonCompact = snapshot?.optString("dueSoonCompact", "₱0") ?: "₱0"

            views.setInt(
                R.id.widget_bento_root,
                "setBackgroundResource",
                if (isOver) R.drawable.widget_bg_hyperos_frame_over
                else R.drawable.widget_bg_hyperos_frame
            )

            // Top-left: Daily Spend
            views.setTextViewText(R.id.bento_today_amount, todayCompact)
            views.setTextViewText(R.id.bento_today_status, statusText)
            views.setTextColor(
                R.id.bento_today_status,
                WidgetDataStore.gaugeColorForRatio(ratio)
            )

            // Bottom-left: Collect & Repay (emerald/rose glass) or 5-Day Due fallback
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
            val openPeopleIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_OPEN_PEOPLE,
                7405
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

            when {
                toCollectMinor > 0 && toCollectMinor >= youOweMinor -> {
                    views.setInt(
                        R.id.bento_tile_collect,
                        "setBackgroundResource",
                        R.drawable.widget_tile_emerald
                    )
                    views.setTextViewText(R.id.bento_collect_label, "COLLECT")
                    views.setTextViewText(R.id.bento_collect_amount, toCollectCompact)
                    val sub = if (youOweMinor > 0) {
                        "Owe $youOweCompact"
                    } else {
                        if (toCollectCount == 1) "1 person" else "$toCollectCount people"
                    }
                    views.setTextViewText(R.id.bento_collect_sub, sub)
                    views.setTextColor(
                        R.id.bento_collect_sub,
                        if (youOweMinor > 0) Color.parseColor("#FCA5A5") else Color.parseColor("#4ADE80")
                    )
                    views.setOnClickPendingIntent(R.id.bento_tile_collect, openPeopleIntent)
                }
                youOweMinor > 0 -> {
                    views.setInt(
                        R.id.bento_tile_collect,
                        "setBackgroundResource",
                        R.drawable.widget_tile_rose
                    )
                    views.setTextViewText(R.id.bento_collect_label, "TO REPAY")
                    views.setTextViewText(R.id.bento_collect_amount, youOweCompact)
                    val sub = if (toCollectMinor > 0) {
                        "Collect $toCollectCompact"
                    } else {
                        if (toRepayCount == 1) "1 person" else "$toRepayCount people"
                    }
                    views.setTextViewText(R.id.bento_collect_sub, sub)
                    views.setTextColor(
                        R.id.bento_collect_sub,
                        if (toCollectMinor > 0) Color.parseColor("#4ADE80") else Color.parseColor("#FCA5A5")
                    )
                    views.setOnClickPendingIntent(R.id.bento_tile_collect, openPeopleIntent)
                }
                dueSoonCount > 0 -> {
                    views.setInt(
                        R.id.bento_tile_collect,
                        "setBackgroundResource",
                        R.drawable.widget_bento_tile
                    )
                    views.setTextViewText(R.id.bento_collect_label, "DUE IN 5D")
                    views.setTextViewText(R.id.bento_collect_amount, dueSoonCompact)
                    views.setTextViewText(
                        R.id.bento_collect_sub,
                        if (dueSoonCount == 1) "1 bill due" else "$dueSoonCount bills due"
                    )
                    views.setTextColor(R.id.bento_collect_sub, Color.parseColor("#FDE68A"))
                    views.setOnClickPendingIntent(R.id.bento_tile_collect, openFinanceIntent)
                }
                else -> {
                    views.setInt(
                        R.id.bento_tile_collect,
                        "setBackgroundResource",
                        R.drawable.widget_bento_tile
                    )
                    views.setTextViewText(R.id.bento_collect_label, "COLLECT")
                    views.setTextViewText(R.id.bento_collect_amount, "₱0")
                    views.setTextViewText(R.id.bento_collect_sub, "All settled")
                    views.setTextColor(R.id.bento_collect_sub, Color.parseColor("#99FFFFFF"))
                    views.setOnClickPendingIntent(R.id.bento_tile_collect, openPeopleIntent)
                }
            }

            // Center column: Clean luminous 220° Daily Limit arch gauge
            val gaugeBitmap = WidgetDataStore.renderSpeedometerGaugeBitmap(
                ratio = ratio,
                width = 280,
                height = 240,
                strokeWidth = 20f,
                centerAmount = "$pct%",
                centerSub = "/ $limitCompact",
                showNeedle = false
            )
            WidgetDataStore.setGaugeBitmap(
                context = context,
                appWidgetId = appWidgetId,
                views = views,
                viewId = R.id.bento_gauge_image,
                bitmap = gaugeBitmap
            )

            // Right column: Liquid Total + Top 2 Wallets
            views.setTextViewText(R.id.bento_wallets_total, liquidCompact)
            val accounts = snapshot?.optJSONArray("accounts")
            val count = accounts?.length() ?: 0
            for (i in 0 until 2) {
                if (i < count && accounts != null) {
                    val acc = accounts.optJSONObject(i)
                    val name = acc?.optString("name", "") ?: ""
                    val amountText = acc?.optString("amountText", "") ?: ""
                    val colorVal = acc?.optInt("colorValue", 0xFF4C9AFF.toInt()) ?: 0xFF4C9AFF.toInt()
                    views.setViewVisibility(rowIds[i], View.VISIBLE)
                    WidgetDataStore.setGaugeBitmap(
                        context = context,
                        appWidgetId = appWidgetId,
                        views = views,
                        viewId = dotIds[i],
                        bitmap = WidgetDataStore.renderColorDotBitmap(colorVal)
                    )
                    views.setTextViewText(nameIds[i], name)
                    views.setTextViewText(amountIds[i], amountText)
                } else if (i == 0 && count == 0) {
                    views.setViewVisibility(rowIds[0], View.VISIBLE)
                    WidgetDataStore.setGaugeBitmap(
                        context = context,
                        appWidgetId = appWidgetId,
                        views = views,
                        viewId = dotIds[0],
                        bitmap = WidgetDataStore.renderColorDotBitmap(0xFF4C9AFF.toInt())
                    )
                    views.setTextViewText(nameIds[0], "Open app")
                    views.setTextViewText(amountIds[0], "")
                } else {
                    views.setViewVisibility(rowIds[i], View.GONE)
                }
            }

            // Click actions per bento tile
            views.setOnClickPendingIntent(R.id.widget_bento_root, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_today, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_gauge, openHomeIntent)
            views.setOnClickPendingIntent(R.id.bento_tile_wallets, openFinanceIntent)
            views.setOnClickPendingIntent(R.id.bento_btn_scan, scanIntent)
            views.setOnClickPendingIntent(R.id.bento_btn_add, addIntent)

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
