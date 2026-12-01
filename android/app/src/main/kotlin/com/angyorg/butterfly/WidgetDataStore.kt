// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.SweepGradient
import android.graphics.drawable.Icon
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONObject
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Persists the compact JSON snapshot pushed from Flutter so HyperOS / Android
 * home screen widgets (`2x2` Daily Spend Gauge, `2x2` Due & Wallets, and
 * `2x1`/`1x2` Mini) can render live half-circle gauges and balances without
 * waking Flutter.
 */
object WidgetDataStore {
    private const val PREFS_NAME = "butterfly_widget_prefs"
    private const val KEY_SNAPSHOT_JSON = "snapshot_json"

    const val EXTRA_WIDGET_ACTION = "com.angyorg.butterfly.EXTRA_WIDGET_ACTION"
    const val ACTION_OPEN_HOME = "open_home"
    const val ACTION_OPEN_FINANCE = "open_finance"
    const val ACTION_SCAN_RECEIPT = "scan_receipt"
    const val ACTION_ADD_TRANSACTION = "add_transaction"

    fun saveSnapshot(context: Context, json: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_SNAPSHOT_JSON, json)
            .apply()
        DailySpendingWidgetProvider.updateAll(context)
        WalletsWidgetProvider.updateAll(context)
        DailySpendMiniWidgetProvider.updateAll(context)
        BentoDashboardWidgetProvider.updateAll(context)
    }

    fun loadSnapshot(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SNAPSHOT_JSON, null)
            ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Resolves the daily spending ratio defensively from `dailyRatio`, falling
     * back to `todayAmount / dailyLimit` so the gauge arc & percentage never
     * stick at 0% when spending > 0.
     */
    fun resolveDailyRatio(snapshot: JSONObject?): Double {
        if (snapshot == null) return 0.0
        val today = snapshot.optDouble("todayAmount", Double.NaN)
        val limit = snapshot.optDouble("dailyLimit", Double.NaN)
        val raw = snapshot.optDouble("dailyRatio", Double.NaN)
        if (!raw.isNaN() && raw > 0.0) {
            return raw.coerceIn(0.0, 2.0)
        }
        if (!today.isNaN() && !limit.isNaN() && today > 0.0 && limit > 0.0) {
            return (today / limit).coerceIn(0.0, 2.0)
        }
        return if (!raw.isNaN()) raw.coerceIn(0.0, 2.0) else 0.0
    }

    fun resolveDailyPercent(snapshot: JSONObject?, ratio: Double): Int {
        val fromRatio = (ratio * 100.0).roundToInt().coerceAtLeast(0)
        if (snapshot != null && snapshot.has("dailyPercent")) {
            val pct = snapshot.optInt("dailyPercent", -1)
            if (pct >= 0 && (pct > 0 || fromRatio == 0)) return pct
        }
        return fromRatio
    }

    /**
     * Applies a freshly rendered gauge [Bitmap] using `Icon.createWithBitmap`
     * on API 23+ so MIUI / HyperOS launchers never serve a stale cached bitmap
     * when reapplying widget updates.
     */
    fun setGaugeBitmap(views: RemoteViews, viewId: Int, bitmap: Bitmap) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            views.setImageViewIcon(viewId, Icon.createWithBitmap(bitmap))
        } else {
            views.setImageViewBitmap(viewId, bitmap)
        }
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

    fun gaugeColorForRatio(ratio: Double): Int {
        return when {
            ratio > 1.0001 -> Color.parseColor("#B91C1C") // Darker Red (over budget)
            ratio >= 0.80 -> Color.parseColor("#EF4444") // Red (near/at limit)
            ratio >= 0.50 -> Color.parseColor("#FACC15") // Yellow (mid-budget)
            else -> Color.parseColor("#4ADE80") // Green (on track)
        }
    }

    /**
     * Renders a crisp 180-degree half-circle daily spend gauge bitmap with a
     * smooth Green -> Yellow -> Red -> Darker Red (over budget) sweep gradient.
     * When [centerAmount] is provided, draws the amount inside the arch.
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

        val radius = min(width / 2f - strokeWidth, height - strokeWidth * 1.1f)
        val cx = width / 2f
        val cy = height - strokeWidth * 0.75f
        val rect = RectF(cx - radius, cy - radius, cx + radius, cy + radius)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#2EFFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, 180f, 180f, false, trackPaint)

        if (sweepFraction > 0.005f) {
            if (isOver) {
                val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.argb(110, 185, 28, 28)
                    style = Paint.Style.STROKE
                    this.strokeWidth = strokeWidth + 10f
                    strokeCap = Paint.Cap.ROUND
                }
                canvas.drawArc(rect, 180f, 180f, false, glowPaint)
            }

            // Rotate SweepGradient by +90° so the 0°/360° seam sits at 6 o'clock:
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
            canvas.drawArc(rect, 180f, 180f * sweepFraction, false, arcPaint)
        }

        // Subtle 70% warning-zone marker tick on the arch.
        val warnRad = Math.PI + Math.PI * 0.70
        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#80FFFFFF")
            this.strokeWidth = 3f
            strokeCap = Paint.Cap.ROUND
        }
        val innerR = radius - strokeWidth * 0.55f
        val outerR = radius + strokeWidth * 0.55f
        canvas.drawLine(
            cx + (innerR * cos(warnRad)).toFloat(),
            cy + (innerR * sin(warnRad)).toFloat(),
            cx + (outerR * cos(warnRad)).toFloat(),
            cy + (outerR * sin(warnRad)).toFloat(),
            tickPaint
        )

        if (!centerAmount.isNullOrEmpty()) {
            val amountPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                isFakeBoldText = true
                textAlign = Paint.Align.CENTER
                textSize = when {
                    centerAmount.length <= 5 -> width * 0.17f
                    centerAmount.length <= 8 -> width * 0.14f
                    else -> width * 0.115f
                }
            }
            val amountY = if (!centerSub.isNullOrEmpty()) {
                cy - radius * 0.24f
            } else {
                cy - radius * 0.08f
            }
            canvas.drawText(centerAmount, cx, amountY, amountPaint)

            if (!centerSub.isNullOrEmpty()) {
                val subPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor("#CCFFFFFF")
                    textAlign = Paint.Align.CENTER
                    textSize = width * 0.082f
                }
                canvas.drawText(centerSub, cx, cy - 2f, subPaint)
            }
        }

        return bitmap
    }

    /**
     * HyperOS-inspired 220° Speedometer dial (like HyperOS Dashboard Speed test):
     * radial inner tick marks, glowing Green -> Yellow -> Coral -> Red sweep arc,
     * optional crisp indicator needle, and centered hero metric.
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
            color = Color.parseColor("#38FFFFFF")
            this.strokeWidth = 2.5f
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

        // Matte dark track
        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#26FFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint)

        // Active sweep arc with HyperOS ambient glow
        if (sweepFraction > 0.005f) {
            val activeSweep = totalSweep * sweepFraction
            val accentColor = gaugeColorForRatio(ratio)

            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(
                    if (isOver) 125 else 70,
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

        // Optional HyperOS speedometer needle (for the 4x2 Bento Dashboard dial)
        if (showNeedle) {
            val needleDeg = startAngle + totalSweep * sweepFraction
            val needleRad = Math.toRadians(needleDeg.toDouble())
            val needleLen = radius * 0.68f
            val needlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#E6FFFFFF")
                this.strokeWidth = 4.5f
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
            canvas.drawCircle(cx, cy, 8f, hubOuter)
            canvas.drawCircle(cx, cy, 4f, hubInner)
        }

        if (!centerAmount.isNullOrEmpty()) {
            val amountPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                isFakeBoldText = true
                textAlign = Paint.Align.CENTER
                textSize = when {
                    centerAmount.length <= 4 -> width * 0.19f
                    centerAmount.length <= 6 -> width * 0.16f
                    centerAmount.length <= 8 -> width * 0.135f
                    else -> width * 0.11f
                }
            }
            val amountY = if (showNeedle) {
                cy + radius * 0.56f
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
                    textSize = width * 0.082f
                }
                val subY = if (showNeedle) amountY + width * 0.095f else amountY + width * 0.105f
                canvas.drawText(centerSub, cx, subY, subPaint)
            }
        }

        return bitmap
    }

    /**
     * HyperOS-inspired chunky circular progress ring (like HyperOS Step Counter
     * & Dashboard Steps ring) with rounded caps and centered `%` text.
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
        val pad = strokeWidth * 0.85f
        val rect = RectF(pad, pad, size - pad, size - pad)
        val cx = size / 2f
        val cy = size / 2f

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#26FFFFFF")
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint)

        if (sweepFraction > 0.005f) {
            val accent = gaugeColorForRatio(ratio)
            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(75, Color.red(accent), Color.green(accent), Color.blue(accent))
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth + 6f
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, totalSweep * sweepFraction, false, glowPaint)

            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = accent
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, startAngle, totalSweep * sweepFraction, false, arcPaint)
        }

        val pctText = "$pct%"
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            isFakeBoldText = true
            textAlign = Paint.Align.CENTER
            textSize = if (pctText.length >= 4) size * 0.24f else size * 0.29f
        }
        val textY = cy - (textPaint.descent() + textPaint.ascent()) / 2f
        canvas.drawText(pctText, cx, textY, textPaint)

        return bitmap
    }

    /**
     * Renders a crisp brand-colored indicator dot for wallet/card bento rows.
     */
    fun renderColorDotBitmap(colorInt: Int, size: Int = 20): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val cx = size / 2f
        val cy = size / 2f

        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(
                64,
                Color.red(colorInt),
                Color.green(colorInt),
                Color.blue(colorInt)
            )
            style = Paint.Style.FILL
        }
        canvas.drawCircle(cx, cy, size * 0.46f, haloPaint)

        val corePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(
                255,
                Color.red(colorInt),
                Color.green(colorInt),
                Color.blue(colorInt)
            )
            style = Paint.Style.FILL
        }
        canvas.drawCircle(cx, cy, size * 0.30f, corePaint)
        return bitmap
    }
}

/**
 * Thread-safe single-slot handoff for deep-link actions triggered by tapping
 * a home screen widget button (e.g. Scan Receipt or + Expense).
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
