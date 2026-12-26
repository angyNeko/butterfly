// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.SweepGradient
import android.os.Build
import android.util.Log
import android.widget.RemoteViews
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.round
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Persists the compact JSON snapshot pushed from Flutter so HyperOS / Android
 * home screen widgets (`2x2` Daily Spending, `2x2` Wallets & Collect,
 * `2x1`/`1x2` Daily Spend Pill, and `4x2` Bento Dashboard) can render live
 * slate-indigo glass gauges and balances without waking Flutter.
 */
object WidgetDataStore {
    private const val TAG = "ButterflyWidgets"
    private const val PREFS_NAME = "butterfly_widget_prefs"
    private const val KEY_SNAPSHOT_JSON = "snapshot_json"
    private const val KEY_SAVED_AT_MS = "saved_at_ms"
    private const val KEY_LAST_RENDERED_DATE = "last_rendered_date"

    const val ACTION_MIDNIGHT_REFRESH = "com.angyorg.butterfly.ACTION_WIDGET_MIDNIGHT_REFRESH"
    private const val MIDNIGHT_ALARM_REQUEST_CODE = 7901

    const val EXTRA_WIDGET_ACTION = "com.angyorg.butterfly.EXTRA_WIDGET_ACTION"
    const val ACTION_OPEN_HOME = "open_home"
    const val ACTION_OPEN_FINANCE = "open_finance"
    const val ACTION_OPEN_PEOPLE = "open_people"
    const val ACTION_SCAN_RECEIPT = "scan_receipt"
    const val ACTION_ADD_TRANSACTION = "add_transaction"
    const val ACTION_OPEN_NOTIFICATIONS = "open_notifications"
    const val ACTION_OPEN_UPDATES = "open_updates"
    const val ACTION_OPEN_LAN_SYNC = "open_lan_sync"

    private const val WIDGET_IMAGE_DIR = "widget_images"
    private val imageSeq = AtomicLong(0L)

    @Volatile
    private var lastRenderedDate: String? = null

    fun currentLocalDateIso(nowMillis: Long = System.currentTimeMillis()): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(nowMillis))

    fun currentLocalMonthIso(nowMillis: Long = System.currentTimeMillis()): String =
        SimpleDateFormat("yyyy-MM", Locale.US).format(Date(nowMillis))

    fun currentLocalMonthLabel(nowMillis: Long = System.currentTimeMillis()): String =
        SimpleDateFormat("MMM", Locale.US).format(Date(nowMillis))

    fun saveSnapshot(context: Context, json: String) {
        val nowMs = System.currentTimeMillis()
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_SNAPSHOT_JSON, json)
            .putLong(KEY_SAVED_AT_MS, nowMs)
            .apply()
        updateAllWidgets(context)
        HyperIslandManager.onWidgetSnapshotUpdated(context, json)
    }

    fun updateAllWidgets(context: Context) {
        DailySpendingWidgetProvider.updateAll(context)
        WalletsWidgetProvider.updateAll(context)
        DailySpendMiniWidgetProvider.updateAll(context)
        BentoDashboardWidgetProvider.updateAll(context)
        markRenderedToday(context)
        scheduleMidnightRefresh(context)
    }

    fun markRenderedToday(context: Context, nowMillis: Long = System.currentTimeMillis()) {
        val today = currentLocalDateIso(nowMillis)
        if (lastRenderedDate != today) {
            lastRenderedDate = today
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_LAST_RENDERED_DATE, today)
                .apply()
        }
    }

    /**
     * Ultra-cheap check (single volatile comparison on steady state) that
     * redraws all active home-screen widgets once the local calendar day rolls
     * over — ensuring widgets reset to `₱0` immediately on wake/unlock even if
     * HyperOS/Doze deferred overnight alarms.
     */
    fun refreshIfStaleDate(context: Context) {
        val today = currentLocalDateIso()
        if (lastRenderedDate == today) return

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getString(KEY_LAST_RENDERED_DATE, null) == today) {
            lastRenderedDate = today
            return
        }

        if (hasActiveWidgets(context)) {
            updateAllWidgets(context)
        } else {
            markRenderedToday(context)
        }
        HyperIslandManager.refreshForNewDayIfPersistent(context)
    }

    fun hasActiveWidgets(context: Context): Boolean {
        val manager = AppWidgetManager.getInstance(context)
        val providers = arrayOf(
            DailySpendingWidgetProvider::class.java,
            WalletsWidgetProvider::class.java,
            DailySpendMiniWidgetProvider::class.java,
            BentoDashboardWidgetProvider::class.java,
        )
        return providers.any { cls ->
            manager.getAppWidgetIds(ComponentName(context, cls)).isNotEmpty()
        }
    }

    /**
     * Schedules an inexact permission-free alarm shortly after next local
     * midnight (`00:00:05`) so widgets reset to `₱0` automatically overnight
     * without requiring `SCHEDULE_EXACT_ALARM` or waking Flutter.
     */
    fun scheduleMidnightRefresh(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pendingIntent = buildMidnightPendingIntent(context)
        if (!hasActiveWidgets(context)) {
            alarmManager.cancel(pendingIntent)
            return
        }

        val nextMidnight = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 5)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    nextMidnight,
                    pendingIntent
                )
            } else {
                alarmManager.set(
                    AlarmManager.RTC_WAKEUP,
                    nextMidnight,
                    pendingIntent
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "Unable to schedule midnight widget refresh", e)
        }
    }

    fun cancelMidnightRefreshIfNoWidgets(context: Context) {
        if (hasActiveWidgets(context)) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(context, WidgetMidnightReceiver::class.java).apply {
            action = ACTION_MIDNIGHT_REFRESH
        }
        val existing = PendingIntent.getBroadcast(
            context,
            MIDNIGHT_ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (existing != null) {
            alarmManager.cancel(existing)
            existing.cancel()
        }
    }

    private fun buildMidnightPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, WidgetMidnightReceiver::class.java).apply {
            action = ACTION_MIDNIGHT_REFRESH
        }
        return PendingIntent.getBroadcast(
            context,
            MIDNIGHT_ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun loadSnapshot(context: Context, nowMillis: Long = System.currentTimeMillis()): JSONObject? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_SNAPSHOT_JSON, null) ?: return null
        val savedAtMs = prefs.getLong(KEY_SAVED_AT_MS, 0L)
        return try {
            val parsed = JSONObject(raw)
            normalizeSnapshotForDate(
                snapshot = parsed,
                todayIso = currentLocalDateIso(nowMillis),
                todayMonthIso = currentLocalMonthIso(nowMillis),
                todayMonthLabel = currentLocalMonthLabel(nowMillis),
                savedAtEpochMs = savedAtMs,
            )
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Rolls daily spending (and month spend / 7-day average when applicable)
     * forward to `₱0` whenever the cached snapshot is from a previous local
     * calendar day, while preserving wallet balances and Collect/Repay totals.
     */
    internal fun normalizeSnapshotForDate(
        snapshot: JSONObject,
        todayIso: String,
        todayMonthIso: String,
        todayMonthLabel: String,
        savedAtEpochMs: Long = 0L,
    ): JSONObject {
        val explicitDate = snapshot.optString("snapshotDate", "").trim()
        val snapshotDate = when {
            explicitDate.length == 10 -> explicitDate
            savedAtEpochMs > 0L -> currentLocalDateIso(savedAtEpochMs)
            else -> ""
        }
        if (snapshotDate.isEmpty() || snapshotDate == todayIso) {
            return snapshot
        }

        val normalized = JSONObject(snapshot.toString())
        val sym = normalized.optString("currencySymbol", "").ifEmpty {
            extractCurrencySymbol(normalized.optString("todayCompact", "₱0"))
        }
        val limitCompact = normalized.optString("dailyLimitCompact", "${sym}1k")

        // Reset today's spending gauge & status to 0 for the new calendar day.
        normalized.put("snapshotDate", todayIso)
        normalized.put("todayAmount", 0.0)
        normalized.put("todayCompact", "${sym}0")
        normalized.put("todayFormatted", "${sym}0.00")
        normalized.put("dailyRatio", 0.0)
        normalized.put("dailyPercent", 0)
        normalized.put("isOverLimit", false)
        normalized.put("dailyStatusText", "$limitCompact left")

        // Shift the 7-day rolling window forward by the elapsed days.
        val daysElapsed = daysBetweenIsoDates(snapshotDate, todayIso)
        if (daysElapsed > 0) {
            if (daysElapsed >= 7) {
                normalized.put("avgCompact", "${sym}0")
                normalized.put("avgFormatted", "${sym}0.00")
            } else {
                val last7 = normalized.optJSONArray("last7Days")
                if (last7 != null && last7.length() > 0) {
                    val keptCount = (last7.length() - daysElapsed).coerceAtLeast(0)
                    val startIdx = last7.length() - keptCount
                    var sum = 0.0
                    for (i in startIdx until last7.length()) {
                        val pt = last7.optJSONObject(i)
                        val amt = pt?.optDouble("amount", 0.0) ?: 0.0
                        if (!amt.isNaN() && amt > 0.0) {
                            sum += amt
                        }
                    }
                    val avg = sum / 7.0
                    normalized.put("avgCompact", compactMoney(avg, sym))
                    normalized.put("avgFormatted", "$sym${String.format(Locale.US, "%.2f", avg)}")
                }
            }
        }

        // If the calendar month also rolled over (e.g. Dec 31 -> Jan 1), reset month total.
        val snapshotMonth = normalized.optString("snapshotMonth", "").trim().ifEmpty {
            snapshotDate.take(7)
        }
        if (snapshotMonth != todayMonthIso) {
            normalized.put("snapshotMonth", todayMonthIso)
            normalized.put("monthLabel", todayMonthLabel)
            normalized.put("monthCompact", "${sym}0")
            normalized.put("monthFormatted", "${sym}0.00")
        }

        return normalized
    }

    private fun daysBetweenIsoDates(fromIso: String, toIso: String): Int {
        val from = parseLocalNoonMillis(fromIso) ?: return 1
        val to = parseLocalNoonMillis(toIso) ?: return 1
        return round((to - from) / 86_400_000.0).toInt()
    }

    private fun parseLocalNoonMillis(iso: String): Long? {
        val parts = iso.split("-")
        if (parts.size != 3) return null
        val y = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        val d = parts[2].toIntOrNull() ?: return null
        return Calendar.getInstance().apply {
            set(Calendar.YEAR, y)
            set(Calendar.MONTH, m - 1)
            set(Calendar.DAY_OF_MONTH, d)
            set(Calendar.HOUR_OF_DAY, 12)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }

    private fun extractCurrencySymbol(text: String): String {
        val trimmed = text.trim()
        val start = if (trimmed.startsWith("-")) 1 else 0
        val sb = StringBuilder()
        for (i in start until trimmed.length) {
            val c = trimmed[i]
            if (c.isDigit() || c == '.' || c == ',' || c == ' ') break
            sb.append(c)
        }
        return sb.toString().ifEmpty { "₱" }
    }

    private fun compactMoney(amount: Double, symbol: String): String {
        val absVal = abs(amount)
        val sign = if (amount < 0) "-" else ""
        if (absVal >= 100000.0) {
            return "$sign$symbol${String.format(Locale.US, "%.0f", absVal / 1000.0)}k"
        }
        if (absVal >= 1000.0) {
            val fixed = String.format(Locale.US, "%.1f", absVal / 1000.0)
            val txt = if (fixed.endsWith(".0")) fixed.dropLast(2) else fixed
            return "$sign$symbol${txt}k"
        }
        val rounded = round(absVal)
        return if (abs(absVal - rounded) < 0.005) {
            "$sign$symbol${rounded.toLong()}"
        } else {
            "$sign$symbol${String.format(Locale.US, "%.2f", absVal)}"
        }
    }

    /**
     * Resolves the uncapped daily spending ratio from `todayAmount / dailyLimit`
     * when available (self-healing older snapshots that previously clamped
     * `dailyRatio` at `2.0`), falling back to `dailyRatio`.
     */
    fun resolveDailyRatio(snapshot: JSONObject?): Double {
        if (snapshot == null) return 0.0
        val today = snapshot.optDouble("todayAmount", Double.NaN)
        val limit = snapshot.optDouble("dailyLimit", Double.NaN)
        if (!today.isNaN() && !limit.isNaN() && today >= 0.0 && limit > 0.0) {
            return (today / limit).coerceAtLeast(0.0)
        }
        val raw = snapshot.optDouble("dailyRatio", Double.NaN)
        return if (!raw.isNaN()) raw.coerceAtLeast(0.0) else 0.0
    }

    fun resolveDailyPercent(snapshot: JSONObject?, ratio: Double): Int {
        val fromRatio = (ratio * 100.0).roundToInt().coerceAtLeast(0)
        val today = snapshot?.optDouble("todayAmount", Double.NaN) ?: Double.NaN
        val limit = snapshot?.optDouble("dailyLimit", Double.NaN) ?: Double.NaN
        if (!today.isNaN() && !limit.isNaN() && today >= 0.0 && limit > 0.0) {
            return fromRatio
        }
        if (snapshot != null && snapshot.has("dailyPercent")) {
            val pct = snapshot.optInt("dailyPercent", -1)
            if (pct >= 0 && (pct > 0 || fromRatio == 0)) return pct
        }
        return fromRatio
    }

    /**
     * Applies a freshly rendered gauge or badge [Bitmap] via a uniquely named
     * `FileProvider` `content://` URI so HyperOS 3 / MIUI Flutter RemoteViews
     * launchers always invalidate their image texture cache on every update
     * while keeping IPC `RemoteViews` bitmap memory at zero on Android 17+.
     */
    fun setGaugeBitmap(
        context: Context,
        appWidgetId: Int,
        views: RemoteViews,
        viewId: Int,
        bitmap: Bitmap,
    ) {
        try {
            val dir = File(context.cacheDir, WIDGET_IMAGE_DIR)
            if (!dir.exists()) {
                dir.mkdirs()
            }
            val prefix = "w${appWidgetId}_v${viewId}_"
            val seq = imageSeq.incrementAndGet()
            val outFile = File(dir, "${prefix}${System.currentTimeMillis()}_${seq}.png")
            FileOutputStream(outFile).use { out ->
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) {
                    throw IllegalStateException("PNG compression failed")
                }
            }
            val authority = "${context.packageName}.fileprovider"
            val uri = FileProvider.getUriForFile(context, authority, outFile)
            grantWidgetUriPermissions(context, uri)
            views.setImageViewUri(viewId, uri)
            pruneOldWidgetImages(context, dir, prefix, keepLatest = 2)
        } catch (e: Exception) {
            Log.w(TAG, "FileProvider widget image fallback to inline bitmap", e)
            views.setImageViewBitmap(viewId, bitmap)
        }
    }

    fun cleanupWidgetImages(context: Context, appWidgetIds: IntArray) {
        val dir = File(context.cacheDir, WIDGET_IMAGE_DIR)
        if (!dir.exists()) return
        val prefixes = appWidgetIds.map { "w${it}_" }
        dir.listFiles()?.forEach { file ->
            if (prefixes.any { file.name.startsWith(it) }) {
                revokeAndDeleteWidgetImage(context, file)
            }
        }
    }

    private fun revokeAndDeleteWidgetImage(context: Context, file: File) {
        runCatching {
            val uri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                file,
            )
            context.revokeUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching { file.delete() }
    }

    private fun grantWidgetUriPermissions(context: Context, uri: android.net.Uri) {
        val packages = linkedSetOf(
            "com.miui.home",
            "com.mi.globalminusscreen",
            "com.android.systemui",
        )
        try {
            val pm = context.packageManager
            val homeIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(homeIntent, PackageManager.ResolveInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(homeIntent, 0)
            }
            for (info in resolved) {
                val pkg = info.activityInfo?.packageName
                if (!pkg.isNullOrBlank()) {
                    packages.add(pkg)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Unable to query HOME launcher packages for URI grant", e)
        }
        for (pkg in packages) {
            try {
                context.grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (_: Exception) {
                // Target package not installed or cannot receive grant; ignore.
            }
        }
    }

    private fun pruneOldWidgetImages(
        context: Context,
        dir: File,
        prefix: String,
        keepLatest: Int,
    ) {
        val matching = dir.listFiles { file -> file.name.startsWith(prefix) } ?: return
        if (matching.size <= keepLatest) return
        matching.sortByDescending { it.lastModified() }
        for (i in keepLatest until matching.size) {
            revokeAndDeleteWidgetImage(context, matching[i])
        }
    }

    private fun fitTextSize(
        paint: Paint,
        text: String,
        maxWidth: Float,
        preferredSize: Float,
        minSize: Float,
    ): Float {
        paint.textSize = preferredSize
        val measured = paint.measureText(text)
        if (measured <= maxWidth || measured <= 0f) return preferredSize
        return (preferredSize * (maxWidth / measured)).coerceAtLeast(minSize)
    }

    fun buildLaunchIntent(
        context: Context,
        action: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_WIDGET_ACTION, action)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    /**
     * Color stops aligned with Flutter's `DailySpendGaugeChart`:
     * `< 50%` Green, `50–79%` Yellow, `80–100%` Red, `> 100%` Rose/Dark Red.
     */
    fun gaugeColorForRatio(ratio: Double): Int {
        return when {
            ratio > 1.0001 -> Color.parseColor("#F87171") // Rose (over budget, high legibility on dark)
            ratio >= 0.80 -> Color.parseColor("#EF4444") // Red (near/at limit)
            ratio >= 0.50 -> Color.parseColor("#FACC15") // Yellow (mid-budget)
            else -> Color.parseColor("#4ADE80") // Green (on track)
        }
    }

    fun statusBadgeDrawableForRatio(ratio: Double): Int {
        return when {
            ratio > 1.0001 || ratio >= 0.80 -> R.drawable.widget_badge_rose
            ratio >= 0.50 -> R.drawable.widget_badge_amber
            else -> R.drawable.widget_badge_emerald
        }
    }

    /**
     * Renders a crisp 180-degree half-circle daily spend arch aligned with
     * Flutter's `DailySpendGaugeChart`:
     * - Smooth `#4ADE80 -> #FACC15 -> #EF4444 -> #B91C1C` sweep gradient
     * - Soft luminous halo glow + white arc tip dot
     * - Subtle 70% threshold tick
     * - Crisp centered hero spent amount + `of limit · pct%` subtitle
     */
    fun renderHalfCircleGaugeBitmap(
        ratio: Double,
        width: Int,
        height: Int,
        strokeWidth: Float,
        centerAmount: String? = null,
        centerSub: String? = null,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val sweepFraction = ratio.coerceIn(0.0, 1.0).toFloat()
        val isOver = ratio > 1.0001

        val radius = min(width / 2f - strokeWidth * 1.15f, height - strokeWidth * 1.25f)
        val cx = width / 2f
        val cy = height - strokeWidth * 0.85f
        val rect = RectF(cx - radius, cy - radius, cx + radius, cy + radius)

        // Frosted white-alpha arch track matching DailySpendGaugeChart onDarkHero
        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#28FFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, 180f, 180f, false, trackPaint)

        if (sweepFraction > 0.005f) {
            val activeSweep = 180f * sweepFraction
            val accent = if (isOver) Color.parseColor("#B91C1C") else gaugeColorForRatio(ratio)

            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(
                    if (isOver) 125 else 68,
                    Color.red(accent),
                    Color.green(accent),
                    Color.blue(accent)
                )
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth + 10f
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, 180f, activeSweep, false, glowPaint)

            // Rotate SweepGradient by +90° so seam is at 6 o'clock:
            // 0.25 = left (0%), 0.50 = top (50%), 0.75 = right (100%).
            val colors = if (isOver) {
                intArrayOf(
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#FACC15"),
                    Color.parseColor("#EF4444"),
                    Color.parseColor("#B91C1C"),
                    Color.parseColor("#7F1D1D"),
                    Color.parseColor("#7F1D1D"),
                )
            } else {
                intArrayOf(
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#FACC15"),
                    Color.parseColor("#EF4444"),
                    Color.parseColor("#EF4444"),
                )
            }
            val stops = if (isOver) {
                floatArrayOf(0f, 0.25f, 0.40f, 0.56f, 0.68f, 0.75f, 1f)
            } else {
                floatArrayOf(0f, 0.25f, 0.50f, 0.75f, 1f)
            }
            val sweepShader = SweepGradient(cx, cy, colors, stops).apply {
                val matrix = Matrix()
                matrix.postRotate(90f, cx, cy)
                setLocalMatrix(matrix)
            }

            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = sweepShader
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, 180f, activeSweep, false, arcPaint)

            // Bright indicator tip dot at arc head
            val tipRad = Math.toRadians((180f + activeSweep).toDouble())
            val tipX = cx + (radius * cos(tipRad)).toFloat()
            val tipY = cy + (radius * sin(tipRad)).toFloat()
            val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                style = Paint.Style.FILL
            }
            canvas.drawCircle(tipX, tipY, strokeWidth * 0.28f, dotPaint)
        }

        // Subtle 70% threshold marker tick
        val warnRad = Math.PI + Math.PI * 0.70
        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#75FFFFFF")
            this.strokeWidth = 2.6f
            strokeCap = Paint.Cap.ROUND
        }
        val innerR = radius - strokeWidth * 0.58f
        val outerR = radius + strokeWidth * 0.58f
        canvas.drawLine(
            cx + (innerR * cos(warnRad)).toFloat(),
            cy + (innerR * sin(warnRad)).toFloat(),
            cx + (outerR * cos(warnRad)).toFloat(),
            cy + (outerR * sin(warnRad)).toFloat(),
            tickPaint
        )

        if (!centerAmount.isNullOrEmpty()) {
            val innerWidth = (radius - strokeWidth * 0.65f) * 1.78f
            val amountPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                isFakeBoldText = true
                textAlign = Paint.Align.CENTER
            }
            val preferredAmountSize = when {
                centerAmount.length <= 4 -> width * 0.175f
                centerAmount.length <= 6 -> width * 0.155f
                centerAmount.length <= 8 -> width * 0.135f
                else -> width * 0.112f
            }
            amountPaint.textSize = fitTextSize(
                paint = amountPaint,
                text = centerAmount,
                maxWidth = innerWidth * 0.88f,
                preferredSize = preferredAmountSize,
                minSize = width * 0.085f
            )
            val amountY = if (!centerSub.isNullOrEmpty()) {
                cy - radius * 0.25f
            } else {
                cy - radius * 0.08f
            }
            canvas.drawText(centerAmount, cx, amountY, amountPaint)

            if (!centerSub.isNullOrEmpty()) {
                val subPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor("#C7FFFFFF")
                    textAlign = Paint.Align.CENTER
                }
                subPaint.textSize = fitTextSize(
                    paint = subPaint,
                    text = centerSub,
                    maxWidth = innerWidth,
                    preferredSize = width * 0.078f,
                    minSize = width * 0.052f
                )
                canvas.drawText(centerSub, cx, cy - 2f, subPaint)
            }
        }

        return bitmap
    }

    /**
     * Clean 220° luminous Daily Limit dial for the 4x2 Bento Dashboard:
     * subtle inner radial ticks, glowing Green -> Yellow -> Coral -> Red sweep
     * arc with white tip dot, and crisp centered hero metric.
     */
    fun renderSpeedometerGaugeBitmap(
        ratio: Double,
        width: Int,
        height: Int,
        strokeWidth: Float,
        centerAmount: String? = null,
        centerSub: String? = null,
        showNeedle: Boolean = false,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val sweepFraction = ratio.coerceIn(0.0, 1.0).toFloat()
        val isOver = ratio > 1.0001
        val startAngle = 160f
        val totalSweep = 220f

        val radius = min(width / 2f - strokeWidth * 1.15f, height * 0.56f - strokeWidth * 0.6f)
        val cx = width / 2f
        val cy = height * 0.57f
        val rect = RectF(cx - radius, cy - radius, cx + radius, cy + radius)

        // Subtle inner radial tick marks (11 ticks across the 220° arch)
        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#33FFFFFF")
            this.strokeWidth = 2.4f
            strokeCap = Paint.Cap.ROUND
        }
        val tickInner = radius - strokeWidth * 1.15f
        val tickOuter = radius - strokeWidth * 0.72f
        for (i in 0..10) {
            val deg = startAngle + (totalSweep * i / 10f)
            val rad = Math.toRadians(deg.toDouble())
            canvas.drawLine(
                cx + (tickInner * cos(rad)).toFloat(),
                cy + (tickInner * sin(rad)).toFloat(),
                cx + (tickOuter * cos(rad)).toFloat(),
                cy + (tickOuter * sin(rad)).toFloat(),
                tickPaint
            )
        }

        // Frosted translucent track
        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#26FFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint)

        // Active sweep arc with ambient glow
        if (sweepFraction > 0.005f) {
            val activeSweep = totalSweep * sweepFraction
            val accentColor = if (isOver) Color.parseColor("#B91C1C") else gaugeColorForRatio(ratio)

            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(
                    if (isOver) 125 else 72,
                    Color.red(accentColor),
                    Color.green(accentColor),
                    Color.blue(accentColor)
                )
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth + 10f
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, activeSweep, false, glowPaint)

            // Rotate SweepGradient by +90° so seam is at 6 o'clock (bottom gap).
            val colors = if (isOver) {
                intArrayOf(
                    Color.parseColor("#22C55E"),
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#FACC15"),
                    Color.parseColor("#F97316"),
                    Color.parseColor("#EF4444"),
                    Color.parseColor("#B91C1C"),
                    Color.parseColor("#B91C1C"),
                )
            } else {
                intArrayOf(
                    Color.parseColor("#22C55E"),
                    Color.parseColor("#4ADE80"),
                    Color.parseColor("#FACC15"),
                    Color.parseColor("#F97316"),
                    Color.parseColor("#EF4444"),
                )
            }
            val stops = if (isOver) {
                floatArrayOf(0f, 0.20f, 0.42f, 0.58f, 0.70f, 0.82f, 1f)
            } else {
                floatArrayOf(0f, 0.20f, 0.50f, 0.68f, 0.82f)
            }
            val sweepShader = SweepGradient(cx, cy, colors, stops).apply {
                val matrix = Matrix()
                matrix.postRotate(90f, cx, cy)
                setLocalMatrix(matrix)
            }
            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = sweepShader
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, activeSweep, false, arcPaint)

            // Bright indicator tip dot on the arc head
            val tipRad = Math.toRadians((startAngle + activeSweep).toDouble())
            val tipX = cx + (radius * cos(tipRad)).toFloat()
            val tipY = cy + (radius * sin(tipRad)).toFloat()
            val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                style = Paint.Style.FILL
            }
            canvas.drawCircle(tipX, tipY, strokeWidth * 0.28f, dotPaint)
        }

        if (showNeedle) {
            val needleDeg = startAngle + totalSweep * sweepFraction
            val needleRad = Math.toRadians(needleDeg.toDouble())
            val needleLen = radius * 0.66f
            val needlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#E6FFFFFF")
                this.strokeWidth = 4.2f
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawLine(
                cx,
                cy,
                cx + (needleLen * cos(needleRad)).toFloat(),
                cy + (needleLen * sin(needleRad)).toFloat(),
                needlePaint
            )
            val hubOuter = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = gaugeColorForRatio(ratio)
                style = Paint.Style.FILL
            }
            val hubInner = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                style = Paint.Style.FILL
            }
            canvas.drawCircle(cx, cy, 7.5f, hubOuter)
            canvas.drawCircle(cx, cy, 3.8f, hubInner)
        }

        if (!centerAmount.isNullOrEmpty()) {
            val innerWidth = (radius - strokeWidth * 0.85f) * 1.65f
            val amountPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                isFakeBoldText = true
                textAlign = Paint.Align.CENTER
            }
            val preferredAmountSize = when {
                centerAmount.length <= 4 -> width * 0.21f
                centerAmount.length <= 6 -> width * 0.165f
                centerAmount.length <= 8 -> width * 0.135f
                else -> width * 0.11f
            }
            amountPaint.textSize = fitTextSize(
                paint = amountPaint,
                text = centerAmount,
                maxWidth = innerWidth,
                preferredSize = preferredAmountSize,
                minSize = width * 0.085f
            )
            val amountY = if (showNeedle) {
                cy + radius * 0.54f
            } else if (!centerSub.isNullOrEmpty()) {
                cy + radius * 0.04f
            } else {
                cy + radius * 0.16f
            }
            canvas.drawText(centerAmount, cx, amountY, amountPaint)

            if (!centerSub.isNullOrEmpty()) {
                val subPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor("#B8FFFFFF")
                    textAlign = Paint.Align.CENTER
                }
                subPaint.textSize = fitTextSize(
                    paint = subPaint,
                    text = centerSub,
                    maxWidth = innerWidth,
                    preferredSize = width * 0.086f,
                    minSize = width * 0.056f
                )
                val subY = if (showNeedle) amountY + width * 0.095f else amountY + width * 0.12f
                canvas.drawText(centerSub, cx, subY, subPaint)
            }
        }

        return bitmap
    }

    /**
     * Luminous 270° circular progress ring for the 2x1 / 1x2 Daily Spend Pill
     * with soft outer glow, white tip dot, and centered `%` text.
     */
    fun renderRingGaugeBitmap(
        ratio: Double,
        pct: Int,
        size: Int,
        strokeWidth: Float,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val sweepFraction = ratio.coerceIn(0.0, 1.0).toFloat()
        val startAngle = 135f
        val totalSweep = 270f
        val pad = strokeWidth * 0.90f
        val rect = RectF(pad, pad, size - pad, size - pad)
        val cx = size / 2f
        val cy = size / 2f
        val radius = (size - pad * 2f) / 2f

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#28FFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint)

        if (sweepFraction > 0.005f) {
            val activeSweep = totalSweep * sweepFraction
            val accent = gaugeColorForRatio(ratio)
            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(75, Color.red(accent), Color.green(accent), Color.blue(accent))
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth + 6f
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, activeSweep, false, glowPaint)

            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = accent
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, activeSweep, false, arcPaint)

            val tipRad = Math.toRadians((startAngle + activeSweep).toDouble())
            val tipX = cx + (radius * cos(tipRad)).toFloat()
            val tipY = cy + (radius * sin(tipRad)).toFloat()
            val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                style = Paint.Style.FILL
            }
            canvas.drawCircle(tipX, tipY, strokeWidth * 0.26f, dotPaint)
        }

        val pctText = "$pct%"
        val innerWidth = (radius - strokeWidth * 0.65f) * 1.72f
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            isFakeBoldText = true
            textAlign = Paint.Align.CENTER
        }
        val preferredPctSize = if (pctText.length >= 4) size * 0.23f else size * 0.28f
        textPaint.textSize = fitTextSize(
            paint = textPaint,
            text = pctText,
            maxWidth = innerWidth,
            preferredSize = preferredPctSize,
            minSize = size * 0.14f
        )
        val textY = cy - (textPaint.descent() + textPaint.ascent()) / 2f
        canvas.drawText(pctText, cx, textY, textPaint)

        return bitmap
    }

    /**
     * Renders a crisp brand-colored tinted halo badge for wallet/card rows,
     * echoing the circular tinted wallet icons in the redesigned Home & Finance screens.
     */
    fun renderColorDotBitmap(colorInt: Int, size: Int = 28): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val cx = size / 2f
        val cy = size / 2f

        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(
                68,
                Color.red(colorInt),
                Color.green(colorInt),
                Color.blue(colorInt)
            )
            style = Paint.Style.FILL
        }
        canvas.drawCircle(cx, cy, size * 0.48f, haloPaint)

        val corePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(
                255,
                Color.red(colorInt),
                Color.green(colorInt),
                Color.blue(colorInt)
            )
            style = Paint.Style.FILL
        }
        canvas.drawCircle(cx, cy, size * 0.29f, corePaint)
        return bitmap
    }
}

/**
 * Thread-safe single-slot handoff for deep-link actions triggered by tapping
 * a home screen widget button (e.g. + Log or Split Receipt).
 */
object WidgetActionHandoff {
    @Volatile
    private var pendingAction: String? = null

    fun set(action: String?) {
        if (!action.isNullOrBlank()) {
            pendingAction = action
        }
    }

    fun consume(): String? {
        val current = pendingAction
        pendingAction = null
        return current
    }
}

/**
 * Refreshes all active home-screen widgets when the local calendar day rolls
 * over (via scheduled midnight alarm, `ACTION_DATE_CHANGED`, clock/timezone
 * changes, or device reboot) so daily spend resets to `₱0` automatically
 * without needing to launch Flutter.
 */
class WidgetMidnightReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            WidgetDataStore.ACTION_MIDNIGHT_REFRESH,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (WidgetDataStore.hasActiveWidgets(context)) {
                    WidgetDataStore.updateAllWidgets(context)
                } else {
                    WidgetDataStore.cancelMidnightRefreshIfNoWidgets(context)
                }
                HyperIslandManager.refreshForNewDayIfPersistent(context)
            }
        }
    }
}
