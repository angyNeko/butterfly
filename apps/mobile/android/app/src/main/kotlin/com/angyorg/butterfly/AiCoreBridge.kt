// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.common.GenAiException
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.ImagePart
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.max
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Native Android bridge exposing on-device AI Core (Gemini Nano) via the
 * ML Kit GenAI Prompt API over [MainActivity.AICORE_CHANNEL].
 *
 * Strictly checks [FeatureStatus.AVAILABLE] before running inference and
 * releases the [GenerativeModel] instance via [close] when the hosting
 * Activity is destroyed.
 */
class AiCoreBridge {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Volatile
    private var model: GenerativeModel? = null

    @Volatile
    private var closed: Boolean = false

    private fun getOrCreateModel(): GenerativeModel {
        check(!closed) { "AiCoreBridge has been closed." }
        return model ?: synchronized(this) {
            check(!closed) { "AiCoreBridge has been closed." }
            model ?: Generation.getClient().also { model = it }
        }
    }

    fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkStatus" -> handleCheckStatus(result)
            "downloadModel" -> handleDownloadModel(result)
            "generateFromImage" -> {
                val imagePath = call.argument<String>("imagePath").orEmpty()
                val prompt = call.argument<String>("prompt").orEmpty()
                val systemInstruction = call.argument<String>("systemInstruction")
                if (imagePath.isBlank() || prompt.isBlank()) {
                    result.error(
                        "INVALID_ARGS",
                        "imagePath and prompt are required.",
                        null,
                    )
                } else {
                    handleGenerateFromImage(imagePath, prompt, systemInstruction, result)
                }
            }
            "generateText" -> {
                val prompt = call.argument<String>("prompt").orEmpty()
                val systemInstruction = call.argument<String>("systemInstruction")
                if (prompt.isBlank()) {
                    result.error("INVALID_ARGS", "prompt is required.", null)
                } else {
                    handleGenerateText(prompt, systemInstruction, result)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun handleCheckStatus(result: MethodChannel.Result) {
        scope.launch {
            try {
                val status = getOrCreateModel().checkStatus()
                Log.i(TAG, "AI Core checkStatus => ${statusLabel(status)} ($status)")
                postSuccess(result, statusMap(status))
            } catch (e: Throwable) {
                val detail = e.message?.takeIf { it.isNotBlank() }
                    ?: "AI Core check failed (${e::class.java.simpleName})."
                Log.w(TAG, "AI Core checkStatus failed: $detail", e)
                postSuccess(
                    result,
                    mapOf(
                        "status" to "unavailable",
                        "statusCode" to FeatureStatus.UNAVAILABLE,
                        "message" to detail,
                    ),
                )
            }
        }
    }

    private fun handleDownloadModel(result: MethodChannel.Result) {
        scope.launch {
            try {
                val generativeModel = getOrCreateModel()
                when (val initialStatus = generativeModel.checkStatus()) {
                    FeatureStatus.AVAILABLE -> {
                        postSuccess(result, statusMap(FeatureStatus.AVAILABLE))
                        return@launch
                    }
                    FeatureStatus.UNAVAILABLE -> {
                        postSuccess(result, statusMap(FeatureStatus.UNAVAILABLE))
                        return@launch
                    }
                    FeatureStatus.DOWNLOADING -> {
                        postSuccess(result, statusMap(FeatureStatus.DOWNLOADING))
                        return@launch
                    }
                    FeatureStatus.DOWNLOADABLE -> {
                        var downloadError: String? = null
                        var completed = false
                        generativeModel.download().collect { dlStatus ->
                            when (dlStatus) {
                                is DownloadStatus.DownloadStarted -> {
                                    Log.i(TAG, "Starting Gemini Nano download")
                                }
                                is DownloadStatus.DownloadProgress -> {
                                    Log.d(
                                        TAG,
                                        "Gemini Nano downloaded ${dlStatus.totalBytesDownloaded} bytes",
                                    )
                                }
                                DownloadStatus.DownloadCompleted -> {
                                    Log.i(TAG, "Gemini Nano download complete")
                                    completed = true
                                }
                                is DownloadStatus.DownloadFailed -> {
                                    Log.e(
                                        TAG,
                                        "Gemini Nano download failed: ${dlStatus.e.message}",
                                        dlStatus.e,
                                    )
                                    downloadError = dlStatus.e.message
                                        ?: "AI Core download failed."
                                }
                            }
                        }
                        if (downloadError != null) {
                            postSuccess(
                                result,
                                mapOf(
                                    "status" to "downloadable",
                                    "statusCode" to FeatureStatus.DOWNLOADABLE,
                                    "message" to downloadError,
                                ),
                            )
                        } else if (completed) {
                            postSuccess(result, statusMap(FeatureStatus.AVAILABLE))
                        } else {
                            val refreshed = generativeModel.checkStatus()
                            postSuccess(result, statusMap(refreshed))
                        }
                    }
                    else -> {
                        postSuccess(result, statusMap(initialStatus))
                    }
                }
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core downloadModel failed: ${e.message}", e)
                postError(
                    result,
                    "AICORE_DOWNLOAD_FAILED",
                    e.message ?: "Failed to download AI Core model.",
                )
            }
        }
    }

    private fun handleGenerateFromImage(
        imagePath: String,
        prompt: String,
        systemInstruction: String?,
        result: MethodChannel.Result,
    ) {
        scope.launch {
            var bitmap: Bitmap? = null
            try {
                val generativeModel = getOrCreateModel()
                val status = generativeModel.checkStatus()
                if (status != FeatureStatus.AVAILABLE) {
                    postError(
                        result,
                        "AICORE_NOT_READY",
                        "AI Core is not ready (${statusLabel(status)}).",
                    )
                    return@launch
                }

                bitmap = decodeScaledBitmap(imagePath, MAX_IMAGE_DIMENSION)
                    ?: run {
                        postError(
                            result,
                            "IMAGE_DECODE_FAILED",
                            "Could not decode receipt image at $imagePath.",
                        )
                        return@launch
                    }

                val cleanSystem = systemInstruction?.trim().orEmpty()
                val combinedPrompt =
                    if (cleanSystem.isNotEmpty()) "$cleanSystem\n\n$prompt" else prompt
                val request = generateContentRequest(ImagePart(bitmap), TextPart(combinedPrompt)) {
                    temperature = 0.2f
                    topK = 10
                    candidateCount = 1
                }
                val text = generativeModel.generateContent(request).candidates.firstOrNull()?.text

                if (text.isNullOrBlank()) {
                    postError(
                        result,
                        "AICORE_EMPTY_RESPONSE",
                        "AI Core returned an empty response.",
                    )
                } else {
                    postSuccess(result, text)
                }
            } catch (e: GenAiException) {
                Log.w(TAG, "AI Core multimodal GenAiException: ${e.message}", e)
                postError(
                    result,
                    "AICORE_GENAI_ERROR",
                    e.message ?: "AI Core multimodal inference failed.",
                )
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core multimodal inference failed: ${e.message}", e)
                postError(
                    result,
                    "AICORE_ERROR",
                    e.message ?: "AI Core multimodal inference failed.",
                )
            } finally {
                bitmap?.recycle()
            }
        }
    }

    private fun handleGenerateText(
        prompt: String,
        systemInstruction: String?,
        result: MethodChannel.Result,
    ) {
        scope.launch {
            try {
                val generativeModel = getOrCreateModel()
                val status = generativeModel.checkStatus()
                if (status != FeatureStatus.AVAILABLE) {
                    postError(
                        result,
                        "AICORE_NOT_READY",
                        "AI Core is not ready (${statusLabel(status)}).",
                    )
                    return@launch
                }

                val cleanSystem = systemInstruction?.trim().orEmpty()
                val combinedPrompt =
                    if (cleanSystem.isNotEmpty()) "$cleanSystem\n\n$prompt" else prompt
                val request = generateContentRequest(TextPart(combinedPrompt)) {
                    temperature = 0.2f
                    topK = 10
                    candidateCount = 1
                }
                val text = generativeModel.generateContent(request).candidates.firstOrNull()?.text

                if (text.isNullOrBlank()) {
                    postError(
                        result,
                        "AICORE_EMPTY_RESPONSE",
                        "AI Core returned an empty response.",
                    )
                } else {
                    postSuccess(result, text)
                }
            } catch (e: GenAiException) {
                Log.w(TAG, "AI Core text GenAiException: ${e.message}", e)
                postError(
                    result,
                    "AICORE_GENAI_ERROR",
                    e.message ?: "AI Core text inference failed.",
                )
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core text inference failed: ${e.message}", e)
                postError(
                    result,
                    "AICORE_ERROR",
                    e.message ?: "AI Core text inference failed.",
                )
            }
        }
    }

    private fun decodeScaledBitmap(path: String, maxDimension: Int): Bitmap? {
        val file = File(path)
        if (!file.exists()) return null

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var sampleSize = 1
        val longest = max(bounds.outWidth, bounds.outHeight)
        while (longest / sampleSize > maxDimension * 2) {
            sampleSize *= 2
        }

        val decodeOptions = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeFile(path, decodeOptions) ?: return null

        val rotationDegrees = try {
            when (
                ExifInterface(path).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            ) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (_: Exception) {
            0f
        }

        val curLongest = max(decoded.width, decoded.height)
        val scale = if (curLongest > maxDimension) {
            maxDimension.toFloat() / curLongest.toFloat()
        } else {
            1f
        }

        if (rotationDegrees == 0f && scale >= 0.99f) {
            return decoded
        }

        val matrix = Matrix().apply {
            if (scale < 0.99f) postScale(scale, scale)
            if (rotationDegrees != 0f) postRotate(rotationDegrees)
        }
        val transformed = Bitmap.createBitmap(
            decoded,
            0,
            0,
            decoded.width,
            decoded.height,
            matrix,
            true,
        )
        if (transformed !== decoded) {
            decoded.recycle()
        }
        return transformed
    }

    private fun statusLabel(status: Int): String = when (status) {
        FeatureStatus.AVAILABLE -> "available"
        FeatureStatus.DOWNLOADABLE -> "downloadable"
        FeatureStatus.DOWNLOADING -> "downloading"
        else -> "unavailable"
    }

    private fun statusMap(status: Int): Map<String, Any?> {
        val (label, message) = when (status) {
            FeatureStatus.AVAILABLE -> "available" to "On-device AI Core (Gemini Nano) is ready."
            FeatureStatus.DOWNLOADABLE -> "downloadable" to "On-device AI Core is supported and ready to download."
            FeatureStatus.DOWNLOADING -> "downloading" to "On-device AI Core is currently downloading."
            else -> "unavailable" to "On-device AI Core is unavailable on this device."
        }
        return mapOf(
            "status" to label,
            "statusCode" to status,
            "message" to message,
        )
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }

    fun close() {
        closed = true
        scope.cancel()
        synchronized(this) {
            try {
                model?.close()
            } catch (e: Throwable) {
                Log.w(TAG, "Error closing GenerativeModel: ${e.message}", e)
            } finally {
                model = null
            }
        }
    }

    companion object {
        private const val TAG = "AiCoreBridge"
        private const val MAX_IMAGE_DIMENSION = 1280
    }
}
