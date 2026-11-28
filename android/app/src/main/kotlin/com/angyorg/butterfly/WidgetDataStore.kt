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
