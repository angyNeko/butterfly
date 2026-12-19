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
 * 2x2 stackable Home Screen widget aligned with the redesigned Home & Finance
 * Wallets + Collect & Repay experience:
 * - Electric azure glass hero header showing live liquid wallet total
 * - Smart Collect / Owe / Wallets status pill (taps straight to People when active)
 * - Up to 3 pinned wallets/cards with brand halo badges & CC utilization bars
 */
class WalletsWidgetProvider : AppWidgetProvider() {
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
            R.id.wallet_row_0,
            R.id.wallet_row_1,
            R.id.wallet_row_2
        )
        private val dotIds = intArrayOf(
            R.id.wallet_dot_0,
            R.id.wallet_dot_1,
            R.id.wallet_dot_2
        )
        private val nameIds = intArrayOf(
            R.id.wallet_name_0,
            R.id.wallet_name_1,
            R.id.wallet_name_2
        )
        private val amountIds = intArrayOf(
            R.id.wallet_amount_0,
            R.id.wallet_amount_1,
            R.id.wallet_amount_2
        )
        private val progressIds = intArrayOf(
            R.id.wallet_progress_0,
            R.id.wallet_progress_1,
            R.id.wallet_progress_2
        )

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, WalletsWidgetProvider::class.java)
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
            val views = RemoteViews(context.packageName, R.layout.widget_wallets)
            val snapshot = WidgetDataStore.loadSnapshot(context)

            val liquidFormatted = snapshot?.optString("liquidTotalFormatted", "₱0.00") ?: "₱0.00"
            val toCollectMinor = snapshot?.optLong("toCollectMinor", 0L) ?: 0L
            val youOweMinor = snapshot?.optLong("youOweMinor", 0L) ?: 0L
            val toCollectCompact = snapshot?.optString("toCollectCompact", "₱0") ?: "₱0"
            val youOweCompact = snapshot?.optString("youOweCompact", "₱0") ?: "₱0"
            val walletCount = (snapshot?.optInt("assetWalletCount", 0) ?: 0) +
                (snapshot?.optInt("cardCount", 0) ?: 0)

            views.setTextViewText(R.id.widget_wallets_header_label, "WALLETS")
            views.setTextViewText(R.id.widget_wallets_total, liquidFormatted)

            val openFinanceIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_OPEN_FINANCE,
                7201
            )
            val openPeopleIntent = WidgetDataStore.buildLaunchIntent(
                context,
                WidgetDataStore.ACTION_OPEN_PEOPLE,
                7202
            )

            when {
                toCollectMinor > 0 -> {
                    views.setTextViewText(R.id.widget_wallets_collect, "Collect $toCollectCompact")
                    views.setInt(
                        R.id.widget_wallets_collect,
                        "setBackgroundResource",
                        R.drawable.widget_badge_emerald
                    )
                    views.setTextColor(R.id.widget_wallets_collect, Color.parseColor("#4ADE80"))
                    views.setOnClickPendingIntent(R.id.widget_wallets_collect, openPeopleIntent)
                }
                youOweMinor > 0 -> {
                    views.setTextViewText(R.id.widget_wallets_collect, "Owe $youOweCompact")
                    views.setInt(
                        R.id.widget_wallets_collect,
                        "setBackgroundResource",
                        R.drawable.widget_badge_rose
                    )
                    views.setTextColor(R.id.widget_wallets_collect, Color.parseColor("#F87171"))
                    views.setOnClickPendingIntent(R.id.widget_wallets_collect, openPeopleIntent)
                }
                else -> {
                    val countLabel = when {
                        walletCount == 1 -> "1 account"
                        walletCount > 1 -> "$walletCount accounts"
                        else -> "Synced"
                    }
                    views.setTextViewText(R.id.widget_wallets_collect, countLabel)
                    views.setInt(
                        R.id.widget_wallets_collect,
                        "setBackgroundResource",
                        R.drawable.widget_badge_azure
                    )
                    views.setTextColor(R.id.widget_wallets_collect, Color.parseColor("#93C5FD"))
                    views.setOnClickPendingIntent(R.id.widget_wallets_collect, openFinanceIntent)
                }
            }

            val accounts = snapshot?.optJSONArray("accounts")
            val count = accounts?.length() ?: 0
            for (i in 0 until 3) {
                if (i < count && accounts != null) {
                    val acc = accounts.optJSONObject(i)
                    val name = acc?.optString("name", "") ?: ""
                    val amountText = acc?.optString("amountText", "") ?: ""
                    val isCard = acc?.optBoolean("isCreditCard", false) ?: false
                    val hasLimit = acc?.optBoolean("hasLimit", false) ?: false
                    val utilPct = acc?.optInt("utilizationPercent", 0) ?: 0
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
                    if (isCard && hasLimit) {
                        views.setViewVisibility(progressIds[i], View.VISIBLE)
                        views.setProgressBar(progressIds[i], 100, utilPct.coerceIn(0, 100), false)
                    } else {
                        views.setViewVisibility(progressIds[i], View.GONE)
                    }
                } else if (i == 0 && count == 0) {
                    views.setViewVisibility(rowIds[0], View.VISIBLE)
                    WidgetDataStore.setGaugeBitmap(
                        context = context,
                        appWidgetId = appWidgetId,
                        views = views,
                        viewId = dotIds[0],
                        bitmap = WidgetDataStore.renderColorDotBitmap(0xFF4C9AFF.toInt())
                    )
                    views.setTextViewText(nameIds[0], "Open app to sync")
                    views.setTextViewText(amountIds[0], "")
                    views.setViewVisibility(progressIds[0], View.GONE)
                } else {
                    views.setViewVisibility(rowIds[i], View.GONE)
                }
            }

            views.setOnClickPendingIntent(R.id.widget_wallets_root, openFinanceIntent)

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
