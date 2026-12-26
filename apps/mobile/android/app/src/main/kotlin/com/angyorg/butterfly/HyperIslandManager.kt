package com.angyorg.butterfly

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.util.Locale
import kotlin.math.roundToInt

/**
 * Dual-stack Xiaomi HyperOS 3/4 HyperIsland + Android 16/17 Live Updates manager.
 *
 * Every island notification carries BOTH:
 * 1. Standard Android 16+ Promoted Ongoing Live Update metadata
 *    (`android.requestPromotedOngoing`, `android.shortCriticalText`, ongoing flag,
 *    optional `Notification.ProgressStyle` via reflection on API 36+) so HyperOS 3.1/4.0
 *    Global ROMs and stock Android 16/17 devices promote it natively without requiring
 *    Xiaomi enterprise server allowlisting.
 * 2. Xiaomi Focus / HyperIsland payload (`miui.focus.param` v2 + `param_island` +
 *    `miui.focus.pics`) for custom collapsed/expanded island capsules and priority
 *    hints (`islandOrder = false`, `islandFirstFloat = false`) on HyperOS devices.
 */
object HyperIslandManager {
    private const val TAG = "HyperIslandManager"

    private const val PREFS_NAME = "butterfly_hyper_island"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_CAPTURED_PAYMENT_ENABLED = "captured_payment_enabled"
    private const val KEY_PROGRESS_TASKS_ENABLED = "progress_tasks_enabled"
    private const val KEY_DAILY_SPEND_MODE = "daily_spend_mode"
    private const val KEY_LAST_FLASH_DATE = "last_flash_date"
    private const val KEY_LAST_FLASH_AMOUNT = "last_flash_amount"
    private const val KEY_SPEND_UNPINNED_DATE = "spend_unpinned_date"

    const val MODE_OFF = "off"
    const val MODE_FLASH = "flash"
    const val MODE_PERSISTENT = "persistent"

    const val CHANNEL_LIVE = "butterfly_hyper_island_live"
    const val CHANNEL_QUIET = "butterfly_hyper_island_quiet"

    const val NOTIF_ID_CAPTURED_PAYMENT = 7501
    const val NOTIF_ID_TASK_PROGRESS = 7502
    const val NOTIF_ID_DAILY_SPEND_FLASH = 7503
    const val NOTIF_ID_DAILY_SPEND_PERSISTENT = 7504
    const val NOTIF_ID_TEST_PREVIEW = 7509

    const val EXTRA_DISMISS_NOTIF_ID = "com.angyorg.butterfly.EXTRA_DISMISS_NOTIF_ID"
    const val EXTRA_MARK_SPEND_UNPINNED = "com.angyorg.butterfly.EXTRA_MARK_SPEND_UNPINNED"

    private const val PIC_APP_KEY = "miui.focus.pic_app"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scheduledCancels = mutableMapOf<Int, Runnable>()

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    // -------------------------------------------------------------------------
    // Settings persistence
    // -------------------------------------------------------------------------

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, true)

    fun isCapturedPaymentEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_CAPTURED_PAYMENT_ENABLED, true)

    fun isProgressTasksEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_PROGRESS_TASKS_ENABLED, true)

    fun getDailySpendMode(context: Context): String {
        val raw = prefs(context).getString(KEY_DAILY_SPEND_MODE, MODE_FLASH) ?: MODE_FLASH
        return when (raw) {
            MODE_OFF, MODE_FLASH, MODE_PERSISTENT -> raw
            else -> MODE_FLASH
        }
    }

    fun saveConfig(
        context: Context,
        enabled: Boolean? = null,
        capturedPaymentEnabled: Boolean? = null,
        progressTasksEnabled: Boolean? = null,
        dailySpendMode: String? = null,
    ) {
        val appCtx = context.applicationContext
        val editor = prefs(appCtx).edit()
        if (enabled != null) editor.putBoolean(KEY_ENABLED, enabled)
        if (capturedPaymentEnabled != null) {
            editor.putBoolean(KEY_CAPTURED_PAYMENT_ENABLED, capturedPaymentEnabled)
        }
        if (progressTasksEnabled != null) {
            editor.putBoolean(KEY_PROGRESS_TASKS_ENABLED, progressTasksEnabled)
        }
        if (dailySpendMode != null) {
            val clean = when (dailySpendMode) {
                MODE_OFF, MODE_FLASH, MODE_PERSISTENT -> dailySpendMode
                else -> MODE_FLASH
            }
            editor.putString(KEY_DAILY_SPEND_MODE, clean)
            // Re-enabling persistent pill explicitly clears any manual "Hide" suppression.
            if (clean == MODE_PERSISTENT) {
                editor.remove(KEY_SPEND_UNPINNED_DATE)
            }
        }
        editor.apply()

        // Immediately reflect toggle changes on active islands.
        if (!isEnabled(appCtx)) {
            cancelAll(appCtx)
            return
        }
        if (!isCapturedPaymentEnabled(appCtx)) {
            cancelNotification(appCtx, NOTIF_ID_CAPTURED_PAYMENT)
        }
        if (!isProgressTasksEnabled(appCtx)) {
            cancelNotification(appCtx, NOTIF_ID_TASK_PROGRESS)
        }
        when (getDailySpendMode(appCtx)) {
            MODE_OFF -> {
                cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_FLASH)
                cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_PERSISTENT)
            }
            MODE_FLASH -> {
                cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_PERSISTENT)
            }
            MODE_PERSISTENT -> {
                cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_FLASH)
                val snapshot = WidgetDataStore.loadSnapshot(appCtx)
                if (snapshot != null) {
                    showDailySpendIsland(appCtx, snapshot, isFlash = false)
                }
            }
        }
    }

    fun markDailySpendUnpinnedToday(context: Context) {
        val snapshot = WidgetDataStore.loadSnapshot(context)
        val today = snapshot?.optString("todayDate").orEmpty().ifBlank { WidgetDataStore.currentLocalDateIso() }
        prefs(context).edit().putString(KEY_SPEND_UNPINNED_DATE, today).apply()
    }

    // -------------------------------------------------------------------------
    // Device & Permission Capability Inspection
    // -------------------------------------------------------------------------

    fun getStatus(context: Context): Map<String, Any?> {
        val appCtx = context.applicationContext
        val hasPostNotif = hasPostNotificationPermission(appCtx)
        val canPromoted = canPostPromotedNotifications(appCtx)
        val hyperOsVersion = getSystemProperty("ro.mi.os.version.name")
        val islandProp = getSystemProperty("persist.sys.feature.island")
        val focusProtocol = try {
            Settings.System.getInt(appCtx.contentResolver, "notification_focus_protocol", 0)
        } catch (_: Exception) {
            0
        }
        val focusAllowed = queryXiaomiCanShowFocus(appCtx)
        val isHyperOsIslandDevice =
            islandProp == "1" ||
                islandProp.equals("true", ignoreCase = true) ||
                focusProtocol >= 3 ||
                hyperOsVersion.startsWith("OS3", ignoreCase = true) ||
                hyperOsVersion.startsWith("OS4", ignoreCase = true)

        return mapOf(
            "enabled" to isEnabled(appCtx),
            "capturedPaymentEnabled" to isCapturedPaymentEnabled(appCtx),
            "progressTasksEnabled" to isProgressTasksEnabled(appCtx),
            "dailySpendMode" to getDailySpendMode(appCtx),
            "hasPostNotificationPermission" to hasPostNotif,
            "canPostPromotedNotifications" to canPromoted,
            "isHyperOsIslandDevice" to isHyperOsIslandDevice,
            "hyperOsVersion" to hyperOsVersion,
            "focusProtocol" to focusProtocol,
            "xiaomiFocusAllowed" to focusAllowed,
            "androidSdkInt" to Build.VERSION.SDK_INT,
        )
    }

    fun hasPostNotificationPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun canPostPromotedNotifications(context: Context): Boolean {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return false
        return try {
            val method = NotificationManager::class.java.getMethod("canPostPromotedNotifications")
            (method.invoke(nm) as? Boolean) ?: false
        } catch (_: Throwable) {
            false
        }
    }

    private fun queryXiaomiCanShowFocus(context: Context): Boolean? {
        return try {
            val uri = Uri.parse("content://miui.statusbar.notification.public")
            val extras = Bundle().apply { putString("package", context.packageName) }
            val res = context.contentResolver.call(uri, "canShowFocus", null, extras)
            res?.getBoolean("canShowFocus")
        } catch (_: Throwable) {
            null
        }
    }

    private fun getSystemProperty(key: String): String {
        return try {
            val clazz = Class.forName("android.os.SystemProperties")
            val get = clazz.getMethod("get", String::class.java, String::class.java)
            (get.invoke(null, key, "") as? String).orEmpty().trim()
        } catch (_: Throwable) {
            ""
        }
    }

    fun isHyperOsDevice(): Boolean {
        val osName = getSystemProperty("ro.mi.os.version.name")
        val islandProp = getSystemProperty("persist.sys.feature.island")
        return osName.isNotEmpty() ||
            islandProp == "1" ||
            islandProp.equals("true", ignoreCase = true) ||
            Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true) ||
            Build.BRAND.equals("Redmi", ignoreCase = true) ||
            Build.BRAND.equals("POCO", ignoreCase = true)
    }

    fun openHyperIslandSettings(context: Context) {
        // Prefer Android 16+ dedicated Promoted Notifications settings on stock Android,
        // and App Notification Settings on HyperOS where the "Xiaomi HyperIsland" toggle lives.
        val intents = buildList {
            if (!isHyperOsDevice() && Build.VERSION.SDK_INT >= 36) {
                add(
                    Intent("android.settings.MANAGE_APP_PROMOTED_NOTIFICATIONS").apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        data = Uri.parse("package:${context.packageName}")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    },
                )
            }
            add(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    putExtra("app_package", context.packageName)
                    putExtra("app_uid", context.applicationInfo.uid)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
            add(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:${context.packageName}")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
        }
        for (intent in intents) {
            try {
                context.startActivity(intent)
                return
            } catch (_: Exception) {
                // Fall through to next settings intent.
            }
        }
    }

    // -------------------------------------------------------------------------
    // #1 Captured Payment Confirmation Island
    // -------------------------------------------------------------------------

    /**
     * Fires immediately from [TransactionNotificationListener] when a financial
     * payment notification is captured in the background, even if Flutter is not running.
     */
    fun onBackgroundPaymentCaptured(context: Context, payloadJson: String) {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || !isCapturedPaymentEnabled(appCtx)) return
        if (!hasPostNotificationPermission(appCtx)) return

        try {
            val json = JSONObject(payloadJson)
            val pkg = json.optString("packageName")
            val title = json.optString("title").trim()
            val text = json.optString("text").trim()
            val bigText = json.optString("bigText").trim()
            val subText = json.optString("subText").trim()
            val isTestTrigger = json.optBoolean("isTestTrigger", false)
            val body = bigText.ifEmpty { text }
            val combined = listOf(title, body, subText)
                .filter { it.isNotEmpty() }
                .joinToString(" ")

            // Defense-in-depth: never pop up HyperIsland for promotions, login
            // alerts, or notifications without a positive monetary amount that
            // will be dropped before reaching the app's Confirm/Ignore inbox.
            if (!isTestTrigger &&
                !TransactionNotificationListener.isRelevantFinancialNotification(combined)
            ) {
                return
            }
            val amountSnippet = extractQuickAmountSnippet(combined) ?: return

            val walletLabel = friendlyProviderLabel(pkg, title)
            val headline = "$walletLabel · $amountSnippet"
            val detail = body.ifEmpty { title }.take(110)

            showCapturedPaymentIsland(
                context = appCtx,
                title = headline,
                subtitle = detail.ifEmpty { "Tap to review captured payment" },
                chipText = amountSnippet.take(9),
                pendingCount = 1,
                isInflow = looksLikeInflow(combined),
                onlyAlertOnce = false,
            )
        } catch (e: Exception) {
            Log.w(TAG, "Failed to post background payment HyperIsland", e)
        }
    }

    fun showCapturedPaymentIsland(
        context: Context,
        title: String,
        subtitle: String,
        chipText: String,
        pendingCount: Int = 1,
        isInflow: Boolean = false,
        onlyAlertOnce: Boolean = false,
    ): Boolean {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || !isCapturedPaymentEnabled(appCtx)) return false
        if (!hasPostNotificationPermission(appCtx)) return false

        val accentHex = if (isInflow) "#34D399" else "#4C9AFF"
        val badgeText = if (pendingCount > 1) "$pendingCount pending" else chipText
        val shortChip = sanitizeShortChip(if (pendingCount > 1) "$pendingCount new" else chipText)

        val reviewIntent = buildOpenAppPendingIntent(
            context = appCtx,
            requestCode = 7511,
            action = WidgetDataStore.ACTION_OPEN_NOTIFICATIONS,
        )
        val dismissIntent = buildDismissPendingIntent(
            context = appCtx,
            requestCode = 7512,
            notificationId = NOTIF_ID_CAPTURED_PAYMENT,
        )

        val focusJson = buildFocusJson(
            business = "butterfly_payment",
            title = title,
            subtitle = subtitle,
            leftTitle = if (pendingCount > 1) "$pendingCount pending" else title.take(18),
            leftSubtitle = subtitle.take(26),
            rightTitle = badgeText.take(12),
            highlightHex = accentHex,
            islandFirstFloat = !onlyAlertOnce,
            enableFloat = false,
            islandOrder = !onlyAlertOnce,
            islandTimeoutSeconds = 120,
            progressPercent = null,
        )

        val actions = listOf(
            Notification.Action.Builder(
                Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                "Review",
                reviewIntent,
            ).build(),
            Notification.Action.Builder(
                Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                "Dismiss",
                dismissIntent,
            ).build(),
        )

        val posted = postDualStackIsland(
            context = appCtx,
            channelId = CHANNEL_LIVE,
            notificationId = NOTIF_ID_CAPTURED_PAYMENT,
            title = title,
            subtitle = subtitle,
            shortCriticalText = shortChip,
            accentColor = Color.parseColor(accentHex),
            contentIntent = reviewIntent,
            actions = actions,
            focusJson = focusJson,
            ongoing = true,
            onlyAlertOnce = onlyAlertOnce,
            progressPercent = null,
            indeterminate = false,
            timeoutMs = 120_000L,
        )
        return posted
    }

    fun dismissCapturedPayment(context: Context) {
        cancelNotification(context.applicationContext, NOTIF_ID_CAPTURED_PAYMENT)
    }

    // -------------------------------------------------------------------------
    // #3 Active Task Progress Island (OTA Update, LAN Sync, Receipt OCR)
    // -------------------------------------------------------------------------

    fun showTaskProgressIsland(
        context: Context,
        taskKey: String,
        title: String,
        subtitle: String,
        progressPercent: Int?, // null = indeterminate
        isCompleted: Boolean = false,
        isError: Boolean = false,
        openAction: String = WidgetDataStore.ACTION_OPEN_HOME,
    ): Boolean {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || !isProgressTasksEnabled(appCtx)) return false
        if (!hasPostNotificationPermission(appCtx)) return false

        val clampedProgress = progressPercent?.coerceIn(0, 100)
        val accentHex = when {
            isError -> "#FB7185"
            isCompleted -> "#34D399"
            taskKey == "ota" -> "#4C9AFF"
            taskKey == "lan_sync" -> "#38BDF8"
            taskKey == "ocr" -> "#A78BFA"
            else -> "#4C9AFF"
        }

        val shortChip = sanitizeShortChip(
            when {
                isError -> "Failed"
                isCompleted -> "Done"
                clampedProgress != null -> "$clampedProgress%"
                taskKey == "ocr" -> "OCR…"
                taskKey == "lan_sync" -> "Sync…"
                else -> "Live"
            },
        )
        val rightLabel = when {
            isError -> "Failed"
            isCompleted -> "Done"
            clampedProgress != null -> "$clampedProgress%"
            else -> "Working"
        }

        val openIntent = buildOpenAppPendingIntent(
            context = appCtx,
            requestCode = 7521,
            action = openAction,
        )
        val dismissIntent = buildDismissPendingIntent(
            context = appCtx,
            requestCode = 7522,
            notificationId = NOTIF_ID_TASK_PROGRESS,
        )

        val focusJson = buildFocusJson(
            business = "butterfly_$taskKey",
            title = title,
            subtitle = subtitle,
            leftTitle = title.take(18),
            leftSubtitle = subtitle.take(26),
            rightTitle = rightLabel,
            highlightHex = accentHex,
            islandFirstFloat = !isCompleted && !isError && (clampedProgress == null || clampedProgress <= 5),
            enableFloat = false,
            islandOrder = false,
            islandTimeoutSeconds = if (isCompleted || isError) 5 else 300,
            progressPercent = if (isCompleted) 100 else clampedProgress,
        )

        val actions = if (isCompleted || isError) {
            emptyList()
        } else {
            listOf(
                Notification.Action.Builder(
                    Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                    "Hide",
                    dismissIntent,
                ).build(),
            )
        }

        val timeoutMs = when {
            isCompleted -> 3_500L
            isError -> 6_000L
            else -> 300_000L
        }

        return postDualStackIsland(
            context = appCtx,
            channelId = CHANNEL_LIVE,
            notificationId = NOTIF_ID_TASK_PROGRESS,
            title = title,
            subtitle = subtitle,
            shortCriticalText = shortChip,
            accentColor = Color.parseColor(accentHex),
            contentIntent = openIntent,
            actions = actions,
            focusJson = focusJson,
            ongoing = true,
            onlyAlertOnce = true,
            progressPercent = if (isCompleted) 100 else clampedProgress,
            indeterminate = !isCompleted && !isError && clampedProgress == null,
            timeoutMs = timeoutMs,
        )
    }

    fun dismissTaskProgress(context: Context) {
        cancelNotification(context.applicationContext, NOTIF_ID_TASK_PROGRESS)
    }

    // -------------------------------------------------------------------------
    // #2 Daily Spend Island (Post-Spend Flash OR Quiet Persistent Pill)
    // -------------------------------------------------------------------------

    /**
     * Called automatically whenever [WidgetDataStore.saveSnapshot] persists updated
     * daily spending figures from Flutter.
     */
    fun onWidgetSnapshotUpdated(context: Context, snapshotJson: String) {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || !hasPostNotificationPermission(appCtx)) return
        val mode = getDailySpendMode(appCtx)
        if (mode == MODE_OFF) {
            cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_FLASH)
            cancelNotification(appCtx, NOTIF_ID_DAILY_SPEND_PERSISTENT)
            return
        }

        val snapshot = try {
            JSONObject(snapshotJson)
        } catch (_: Exception) {
            return
        }
        val currentLocalDate = WidgetDataStore.currentLocalDateIso()
        val snapshotDate = snapshot.optString("snapshotDate")
            .ifBlank { snapshot.optString("todayDate") }
            .ifBlank { currentLocalDate }
        val isStaleDay = snapshotDate != currentLocalDate
        val todayDate = currentLocalDate
        val todayAmount = if (isStaleDay) 0.0 else snapshot.optDouble("todayAmount", 0.0)
        val todayCents = (todayAmount * 100.0).roundToInt().toLong()

        val p = prefs(appCtx)
        val prevDate = p.getString(KEY_LAST_FLASH_DATE, "") ?: ""
        val prevCents = p.getLong(KEY_LAST_FLASH_AMOUNT, -1L)

        // Persist baseline so cold starts never trigger a bogus flash.
        p.edit()
            .putString(KEY_LAST_FLASH_DATE, todayDate)
            .putLong(KEY_LAST_FLASH_AMOUNT, todayCents)
            .apply()

        when (mode) {
            MODE_PERSISTENT -> {
                val unpinnedDate = p.getString(KEY_SPEND_UNPINNED_DATE, "") ?: ""
                if (unpinnedDate == todayDate) {
                    return
                }
                showDailySpendIsland(appCtx, snapshot, isFlash = false)
            }
            MODE_FLASH -> {
                val spendIncreased =
                    prevDate == todayDate && prevCents >= 0L && todayCents > prevCents
                val firstSpendOfNewDay =
                    prevDate.isNotEmpty() && prevDate != todayDate && todayCents > 0L
                if (spendIncreased || firstSpendOfNewDay) {
                    showDailySpendIsland(appCtx, snapshot, isFlash = true)
                }
            }
        }
    }

    /**
     * Re-evaluates the persistent Daily Spend island when the local calendar
     * day rolls over at midnight so it resets to `0%` without launching Flutter.
     */
    fun refreshForNewDayIfPersistent(context: Context) {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || getDailySpendMode(appCtx) != MODE_PERSISTENT) return
        val savedJson = appCtx
            .getSharedPreferences("butterfly_widget_prefs", Context.MODE_PRIVATE)
            .getString("snapshot_json", null)
            ?.takeIf { it.isNotBlank() }
            ?: return
        onWidgetSnapshotUpdated(appCtx, savedJson)
    }

    fun showDailySpendIsland(
        context: Context,
        snapshot: JSONObject,
        isFlash: Boolean,
    ): Boolean {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx) || !hasPostNotificationPermission(appCtx)) return false

        val currentLocalDate = WidgetDataStore.currentLocalDateIso()
        val snapshotDate = snapshot.optString("snapshotDate")
            .ifBlank { snapshot.optString("todayDate") }
        val isStaleDay = snapshotDate.isNotBlank() && snapshotDate != currentLocalDate

        val sym = snapshot.optString("currencySymbol", "₱").ifBlank { "₱" }
        val todayAmount = if (isStaleDay) 0.0 else snapshot.optDouble("todayAmount", 0.0)
        val dailyLimit = snapshot.optDouble("dailyLimit", 500.0).coerceAtLeast(1.0)
        val ratio = if (todayAmount <= 0.0) 0.0 else todayAmount / dailyLimit
        val pct = (ratio * 100.0).roundToInt()
        val isOver = if (isStaleDay) {
            false
        } else {
            snapshot.optBoolean(
                "isOverLimit",
                snapshot.optBoolean("isOver", todayAmount > dailyLimit),
            )
        }
        val todayFmt = if (isStaleDay) {
            "${sym}0"
        } else {
            snapshot.optString("todayCompact")
                .ifBlank { snapshot.optString("todayFormatted", "${sym}0") }
        }
        val limitFmt = snapshot.optString("dailyLimitCompact")
            .ifBlank { snapshot.optString("dailyLimitFormatted", "${sym}500") }
        val statusText = if (isStaleDay) {
            "$limitFmt left"
        } else {
            snapshot.optString("dailyStatusText", "$pct%")
        }

        val accentHex = spendAccentHex(ratio, isOver)

        val title = if (isOver) {
            "Daily Spend · $pct% Over"
        } else {
            "Today: $todayFmt / $limitFmt"
        }
        val subtitle = "$statusText · $pct% of daily limit"
        val shortChip = sanitizeShortChip(if (isOver) "$pct%!" else "$pct%")

        val openHomeIntent = buildOpenAppPendingIntent(
            context = appCtx,
            requestCode = 7531,
            action = WidgetDataStore.ACTION_OPEN_HOME,
        )
        val logIntent = buildOpenAppPendingIntent(
            context = appCtx,
            requestCode = 7532,
            action = WidgetDataStore.ACTION_ADD_TRANSACTION,
        )
        val notifId = if (isFlash) NOTIF_ID_DAILY_SPEND_FLASH else NOTIF_ID_DAILY_SPEND_PERSISTENT
        val hideIntent = buildDismissPendingIntent(
            context = appCtx,
            requestCode = if (isFlash) 7533 else 7534,
            notificationId = notifId,
            markSpendUnpinned = !isFlash,
        )

        val focusJson = buildFocusJson(
            business = if (isFlash) "butterfly_spend_flash" else "butterfly_spend_live",
            title = title,
            subtitle = subtitle,
            leftTitle = "$todayFmt / $limitFmt",
            leftSubtitle = statusText,
            rightTitle = "$pct%",
            highlightHex = accentHex,
            // Quiet persistent pill NEVER floats or bumps ahead of music/timers/calls.
            islandFirstFloat = isFlash,
            enableFloat = false,
            islandOrder = isFlash,
            islandTimeoutSeconds = if (isFlash) 15 else 3600,
            progressPercent = pct.coerceIn(0, 100),
        )

        val actions = listOf(
            Notification.Action.Builder(
                Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                "+ Log",
                logIntent,
            ).build(),
            Notification.Action.Builder(
                Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                if (isFlash) "Dismiss" else "Hide",
                hideIntent,
            ).build(),
        )

        return postDualStackIsland(
            context = appCtx,
            channelId = if (isFlash) CHANNEL_LIVE else CHANNEL_QUIET,
            notificationId = notifId,
            title = title,
            subtitle = subtitle,
            shortCriticalText = shortChip,
            accentColor = Color.parseColor(accentHex),
            contentIntent = openHomeIntent,
            actions = actions,
            focusJson = focusJson,
            ongoing = true,
            onlyAlertOnce = !isFlash,
            progressPercent = pct.coerceIn(0, 100),
            indeterminate = false,
            timeoutMs = if (isFlash) 15_000L else null,
        )
    }

    // -------------------------------------------------------------------------
    // Live Test Preview (Settings -> Test HyperIsland)
    // -------------------------------------------------------------------------

    fun showTestPreview(context: Context): Map<String, Any?> {
        val appCtx = context.applicationContext
        if (!hasPostNotificationPermission(appCtx)) {
            return mapOf(
                "posted" to false,
                "reason" to "Notification permission is not granted.",
            )
        }
        val snapshot = WidgetDataStore.loadSnapshot(appCtx)
        val todayFmt = snapshot?.optString("todayCompact")?.takeIf { it.isNotBlank() } ?: "₱56"
        val limitFmt = snapshot?.optString("dailyLimitCompact")?.takeIf { it.isNotBlank() } ?: "₱700"
        val todayAmount = snapshot?.optDouble("todayAmount", 56.0) ?: 56.0
        val dailyLimit = (snapshot?.optDouble("dailyLimit", 700.0) ?: 700.0).coerceAtLeast(1.0)
        val ratio = if (todayAmount <= 0.0) 0.0 else todayAmount / dailyLimit
        val pct = (ratio * 100.0).roundToInt()
        val isOver = snapshot?.optBoolean("isOver", todayAmount > dailyLimit) ?: (todayAmount > dailyLimit)
        val accentHex = spendAccentHex(ratio, isOver)

        val openIntent = buildOpenAppPendingIntent(
            context = appCtx,
            requestCode = 7591,
            action = WidgetDataStore.ACTION_OPEN_HOME,
        )
        val dismissIntent = buildDismissPendingIntent(
            context = appCtx,
            requestCode = 7592,
            notificationId = NOTIF_ID_TEST_PREVIEW,
        )

        val title = "Red Cracker HyperIsland"
        val subtitle = "Today $todayFmt / $limitFmt · $pct% (auto-closes in 15s)"
        val focusJson = buildFocusJson(
            business = "butterfly_test",
            title = title,
            subtitle = subtitle,
            leftTitle = "Red Cracker",
            leftSubtitle = "$todayFmt / $limitFmt",
            rightTitle = "$pct%",
            highlightHex = accentHex,
            islandFirstFloat = true,
            enableFloat = true,
            islandOrder = true,
            islandTimeoutSeconds = 15,
            progressPercent = pct.coerceIn(0, 100),
        )

        val actions = listOf(
            Notification.Action.Builder(
                Icon.createWithResource(appCtx, R.drawable.ic_stat_butterfly),
                "Dismiss",
                dismissIntent,
            ).build(),
        )

        val posted = postDualStackIsland(
            context = appCtx,
            channelId = CHANNEL_LIVE,
            notificationId = NOTIF_ID_TEST_PREVIEW,
            title = title,
            subtitle = subtitle,
            shortCriticalText = sanitizeShortChip(if (isOver) "$pct%!" else "$pct%"),
            accentColor = Color.parseColor(accentHex),
            contentIntent = openIntent,
            actions = actions,
            focusJson = focusJson,
            ongoing = true,
            onlyAlertOnce = false,
            progressPercent = pct.coerceIn(0, 100),
            indeterminate = false,
            timeoutMs = 15_000L,
        )

        return mapOf(
            "posted" to posted,
            "canPostPromotedNotifications" to canPostPromotedNotifications(appCtx),
            "xiaomiFocusAllowed" to queryXiaomiCanShowFocus(appCtx),
        )
    }

    // -------------------------------------------------------------------------
    // Cancellation & Channel Management
    // -------------------------------------------------------------------------

    fun cancelNotification(context: Context, notificationId: Int) {
        cancelScheduledTimeout(notificationId)
        val nm = context.applicationContext.getSystemService(NotificationManager::class.java)
            ?: return
        nm.cancel(notificationId)
    }

    fun cancelAll(context: Context) {
        listOf(
            NOTIF_ID_CAPTURED_PAYMENT,
            NOTIF_ID_TASK_PROGRESS,
            NOTIF_ID_DAILY_SPEND_FLASH,
            NOTIF_ID_DAILY_SPEND_PERSISTENT,
            NOTIF_ID_TEST_PREVIEW,
        ).forEach { cancelNotification(context, it) }
    }

    private fun ensureChannels(context: Context, nm: NotificationManager) {
        if (nm.getNotificationChannel(CHANNEL_LIVE) == null) {
            val ch = NotificationChannel(
                CHANNEL_LIVE,
                "HyperIsland & Live Updates",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description =
                    "Shows captured payment alerts, active transfer progress, and post-spend flashes in HyperIsland."
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
        if (nm.getNotificationChannel(CHANNEL_QUIET) == null) {
            val ch = NotificationChannel(
                CHANNEL_QUIET,
                "HyperIsland Daily Spend Pill",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description =
                    "Optional quiet status pill tracking today's spending against your daily limit."
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    // -------------------------------------------------------------------------
    // Core Dual-Stack Notification Construction
    // -------------------------------------------------------------------------

    private fun postDualStackIsland(
        context: Context,
        channelId: String,
        notificationId: Int,
        title: String,
        subtitle: String,
        shortCriticalText: String,
        accentColor: Int,
        contentIntent: PendingIntent,
        actions: List<Notification.Action>,
        focusJson: String,
        ongoing: Boolean,
        onlyAlertOnce: Boolean,
        progressPercent: Int?,
        indeterminate: Boolean,
        timeoutMs: Long?,
    ): Boolean {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return false
        ensureChannels(context, nm)

        val publicVersion = Notification.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_stat_butterfly)
            .setContentTitle("Red Cracker")
            .setContentText("Financial update — unlock to view")
            .setShowWhen(false)
            .setColor(accentColor)
            .build()

        val coloredBadgeIcon = buildColoredIslandIcon(context, accentColor)
        val builder = Notification.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_stat_butterfly)
            .setLargeIcon(coloredBadgeIcon)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setContentIntent(contentIntent)
            .setOngoing(ongoing)
            .setOnlyAlertOnce(onlyAlertOnce)
            .setShowWhen(false)
            .setColor(accentColor)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .setCategory(Notification.CATEGORY_PROGRESS)

        if (timeoutMs != null && timeoutMs > 0L) {
            builder.setTimeoutAfter(timeoutMs)
        }

        for (action in actions) {
            builder.addAction(action)
        }

        // Android 16/17 Promoted Live Updates: setShortCriticalText via reflection when on API 36+.
        if (shortCriticalText.isNotBlank()) {
            try {
                val method = Notification.Builder::class.java.getMethod(
                    "setShortCriticalText",
                    CharSequence::class.java,
                )
                method.invoke(builder, shortCriticalText)
            } catch (_: Throwable) {
                // Fallback extra added below.
            }
        }

        // Apply ProgressStyle on Android 16+ when displaying numeric progress, else standard progress bar.
        val appliedProgressStyle = if (progressPercent != null || indeterminate) {
            tryApplyAndroid16ProgressStyle(builder, progressPercent, indeterminate, accentColor)
        } else {
            false
        }
        if (!appliedProgressStyle && (progressPercent != null || indeterminate)) {
            builder.setProgress(100, progressPercent ?: 0, indeterminate)
        }

        // Standard Android 16+ Promoted Ongoing extras + Xiaomi Focus/HyperIsland extras.
        val extras = Bundle().apply {
            putBoolean("android.requestPromotedOngoing", true)
            if (shortCriticalText.isNotBlank()) {
                putString("android.shortCriticalText", shortCriticalText)
            }
            if (isHyperOsDevice()) {
                putString("miui.focus.param", focusJson)
                val pics = Bundle().apply {
                    putParcelable(PIC_APP_KEY, coloredBadgeIcon)
                }
                putBundle("miui.focus.pics", pics)
            }
        }
        builder.addExtras(extras)

        return try {
            val notification = builder.build()
            nm.notify(notificationId, notification)
            cancelScheduledTimeout(notificationId)
            if (timeoutMs != null && timeoutMs > 0L) {
                val runnable = Runnable {
                    try {
                        nm.cancel(notificationId)
                    } catch (_: Exception) {
                    }
                    synchronized(scheduledCancels) {
                        scheduledCancels.remove(notificationId)
                    }
                }
                synchronized(scheduledCancels) {
                    scheduledCancels[notificationId] = runnable
                }
                mainHandler.postDelayed(runnable, timeoutMs)
            }
            true
        } catch (e: Exception) {
            Log.w(TAG, "Failed to post HyperIsland notification #$notificationId", e)
            false
        }
    }

    private fun tryApplyAndroid16ProgressStyle(
        builder: Notification.Builder,
        progressPercent: Int?,
        indeterminate: Boolean,
        accentColor: Int,
    ): Boolean {
        if (Build.VERSION.SDK_INT < 36) return false
        return try {
            val styleClass = Class.forName("android.app.Notification\$ProgressStyle")
            val style = styleClass.getDeclaredConstructor().newInstance()
            if (indeterminate || progressPercent == null) {
                styleClass.getMethod("setProgressIndeterminate", Boolean::class.javaPrimitiveType)
                    .invoke(style, true)
            } else {
                val segmentClass = Class.forName("android.app.Notification\$ProgressStyle\$Segment")
                val segment = segmentClass
                    .getDeclaredConstructor(Int::class.javaPrimitiveType)
                    .newInstance(100)
                segmentClass.getMethod("setColor", Int::class.javaPrimitiveType)
                    .invoke(segment, accentColor)
                styleClass.getMethod("setProgressSegments", List::class.java)
                    .invoke(style, listOf(segment))
                styleClass.getMethod("setProgress", Int::class.javaPrimitiveType)
                    .invoke(style, progressPercent.coerceIn(0, 100))
            }
            builder.setStyle(style as Notification.Style)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun buildFocusJson(
        business: String,
        title: String,
        subtitle: String,
        leftTitle: String,
        leftSubtitle: String,
        rightTitle: String,
        highlightHex: String,
        islandFirstFloat: Boolean,
        enableFloat: Boolean,
        islandOrder: Boolean,
        islandTimeoutSeconds: Int,
        progressPercent: Int?,
    ): String {
        val picInfo = JSONObject()
            .put("type", 1)
            .put("pic", PIC_APP_KEY)

        val imageTextInfoLeft = JSONObject()
            .put("type", 1)
            .put("picInfo", picInfo)
            .put(
                "textInfo",
                JSONObject()
                    .put("title", leftTitle)
                    .put("content", leftSubtitle)
                    .put("useHighLight", false),
            )

        val bigIslandArea = JSONObject()
            .put("imageTextInfoLeft", imageTextInfoLeft)

        if (progressPercent != null) {
            bigIslandArea.put(
                "progressTextInfo",
                JSONObject()
                    .put(
                        "progressInfo",
                        JSONObject()
                            .put("progress", progressPercent.coerceIn(0, 100))
                            .put("colorReach", highlightHex)
                            .put("colorUnReach", "#33FFFFFF"),
                    )
                    .put(
                        "textInfo",
                        JSONObject()
                            .put("title", rightTitle)
                            .put("narrowFont", true)
                            .put("showHighlightColor", true),
                    ),
            )
        } else {
            bigIslandArea.put(
                "textInfo",
                JSONObject()
                    .put("title", rightTitle)
                    .put("narrowFont", true)
                    .put("showHighlightColor", true),
            )
        }

        val smallIslandArea = JSONObject()
            .put("picInfo", picInfo)

        val paramIsland = JSONObject()
            .put("islandProperty", 1)
            .put("islandOrder", islandOrder)
            .put("dismissIsland", false)
            .put("islandTimeout", islandTimeoutSeconds)
            .put("highlightColor", highlightHex)
            .put("bigIslandArea", bigIslandArea)
            .put("smallIslandArea", smallIslandArea)

        val baseInfo = JSONObject()
            .put("type", 1)
            .put("title", title)
            .put("content", subtitle)
            .put("colorTitle", highlightHex)

        val paramV2 = JSONObject()
            .put("protocol", 1)
            .put("business", business)
            .put("updatable", true)
            .put("reopen", "reopen")
            .put("islandFirstFloat", islandFirstFloat)
            .put("enableFloat", enableFloat)
            .put("filterWhenNoPermission", false)
            .put("ticker", "$leftTitle · $rightTitle")
            .put("aodTitle", leftTitle)
            .put("baseInfo", baseInfo)
            .put("param_island", paramIsland)

        return JSONObject().put("param_v2", paramV2).toString()
    }

    private fun cancelScheduledTimeout(notificationId: Int) {
        synchronized(scheduledCancels) {
            scheduledCancels.remove(notificationId)?.let { mainHandler.removeCallbacks(it) }
        }
    }

    private fun buildOpenAppPendingIntent(
        context: Context,
        requestCode: Int,
        action: String,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(WidgetDataStore.EXTRA_WIDGET_ACTION, action)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun buildDismissPendingIntent(
        context: Context,
        requestCode: Int,
        notificationId: Int,
        markSpendUnpinned: Boolean = false,
    ): PendingIntent {
        val intent = Intent(context, HyperIslandActionReceiver::class.java).apply {
            putExtra(EXTRA_DISMISS_NOTIF_ID, notificationId)
            putExtra(EXTRA_MARK_SPEND_UNPINNED, markSpendUnpinned)
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /**
     * Maps daily spend ratio to a 5-tier color-coded accent:
     * - `< 50%`       -> Emerald Green (`#34D399`)
     * - `50% – 69%`   -> Lime Green (`#A3E635`)
     * - `70% – 89%`   -> Amber (`#FBBF24`)
     * - `90% – 100%`  -> Orange (`#FB923C`)
     * - `> 100%`      -> Vivid Red (`#EF4444`)
     */
    private fun spendAccentHex(ratio: Double, isOver: Boolean): String = when {
        isOver || ratio > 1.0 -> "#EF4444"
        ratio >= 0.90 -> "#FB923C"
        ratio >= 0.70 -> "#FBBF24"
        ratio >= 0.50 -> "#A3E635"
        else -> "#34D399"
    }

    /**
     * Renders a crisp circular badge filled with [accentColor] and the white
     * butterfly emblem centered inside so both collapsed and expanded
     * HyperIsland capsules display the spend-tier color immediately.
     */
    private fun buildColoredIslandIcon(context: Context, accentColor: Int): Icon {
        return try {
            val sizePx = 96
            val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = accentColor
                style = Paint.Style.FILL
            }
            val radius = sizePx / 2f
            canvas.drawCircle(radius, radius, radius, paint)

            val drawable = ContextCompat.getDrawable(context, R.drawable.ic_stat_butterfly)?.mutate()
            if (drawable != null) {
                val pad = (sizePx * 0.20f).roundToInt()
                drawable.setBounds(pad, pad, sizePx - pad, sizePx - pad)
                drawable.setTint(Color.WHITE)
                drawable.draw(canvas)
            }
            Icon.createWithBitmap(bitmap)
        } catch (_: Exception) {
            Icon.createWithResource(context, R.drawable.ic_stat_butterfly).apply {
                setTint(accentColor)
            }
        }
    }

    private fun sanitizeShortChip(raw: String): String {
        val trimmed = raw.trim()
        // Android 16/17 status chips fit up to ~7 characters cleanly before collapsing to icon-only.
        return if (trimmed.length <= 7) trimmed else trimmed.take(7)
    }

    private fun friendlyProviderLabel(pkg: String, title: String): String {
        val lower = pkg.lowercase(Locale.US)
        return when {
            lower.contains("gcash") -> "GCash"
            lower.contains("paymaya") || lower.contains("maya") -> "Maya"
            lower.contains("gotyme") -> "GoTyme"
            lower.contains("seabank") || lower.contains("maribank") -> "SeaBank"
            lower.contains("bpi") -> "BPI"
            lower.contains("bdo") -> "BDO"
            lower.contains("unionbank") -> "UnionBank"
            lower.contains("rcbc") -> "RCBC"
            lower.contains("metrobank") -> "Metrobank"
            lower.contains("securitybank") -> "Security Bank"
            lower.contains("walletnfcrel") -> "Google Wallet"
            title.isNotBlank() -> title.take(18)
            else -> "Payment"
        }
    }

    private fun extractQuickAmountSnippet(text: String): String? {
        val leading = TransactionNotificationListener.AMOUNT_REGEX.find(text)
        if (leading != null) {
            val rawSymbol = leading.groupValues[1].trim().trimEnd('.').uppercase(Locale.US)
            val num = leading.groupValues[2]
            val parsed = num.replace(",", "").toDoubleOrNull()
            if (parsed != null && parsed > 0.0) {
                val sym = when (rawSymbol) {
                    "PHP", "P" -> "₱"
                    "USD", "US$" -> "$"
                    else -> rawSymbol
                }
                val cleanNum = if (num.endsWith(".00")) num.removeSuffix(".00") else num
                return "$sym$cleanNum"
            }
        }
        val trailing = TransactionNotificationListener.TRAILING_CURRENCY_AMOUNT_REGEX.find(text)
        if (trailing != null) {
            val num = trailing.groupValues[1]
            val parsed = num.replace(",", "").toDoubleOrNull()
            if (parsed != null && parsed > 0.0) {
                val rawCcy = trailing.groupValues[2].uppercase(Locale.US)
                val sym = when (rawCcy) {
                    "PHP" -> "₱"
                    "USD" -> "$"
                    "EUR" -> "€"
                    "GBP" -> "£"
                    "JPY" -> "¥"
                    else -> "$rawCcy "
                }
                val cleanNum = if (num.endsWith(".00")) num.removeSuffix(".00") else num
                return "$sym$cleanNum"
            }
        }
        return null
    }

    private fun looksLikeInflow(text: String): Boolean {
        val lower = text.lowercase(Locale.US)
        return lower.contains("received") ||
            lower.contains("credited") ||
            lower.contains("cash in") ||
            lower.contains("deposited") ||
            lower.contains("refund") ||
            lower.contains("reversed")
    }
}
