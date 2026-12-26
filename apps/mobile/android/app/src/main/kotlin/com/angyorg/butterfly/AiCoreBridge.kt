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
import com.google.mlkit.genai.prompt.ModelPreference
import com.google.mlkit.genai.prompt.ModelReleaseStage
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import com.google.mlkit.genai.prompt.generationConfig
import com.google.mlkit.genai.prompt.modelConfig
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
 * Supports probing and selecting across [ModelReleaseStage] (`STABLE` / `PREVIEW`)
 * and [ModelPreference] (`FULL` / `FAST`), reporting each profile's live
 * [FeatureStatus], base model name (e.g. `nano-v2`, `nano-v4`), and token limit.
 */
class AiCoreBridge {
    private data class ProfileSpec(
        val releaseStage: String,
        val preference: String,
        val stageValue: Int,
        val prefValue: Int,
    ) {
        val modelId: String get() = "aicore:$releaseStage:$preference"
        val isDefault: Boolean get() = releaseStage == "stable" && preference == "full"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val models = mutableMapOf<String, GenerativeModel>()
    private var activeOps: Int = 0
    private var pendingClose: Boolean = false

    @Volatile
    private var closed: Boolean = false

    private fun resolveProfile(
        releaseStage: String?,
        preference: String?,
    ): ProfileSpec {
        val normStage = if (releaseStage?.trim()?.lowercase() == "preview") "preview" else "stable"
        val normPref = if (preference?.trim()?.lowercase() == "fast") "fast" else "full"
        return ALL_PROFILES.first {
            it.releaseStage == normStage && it.preference == normPref
        }
    }

    private fun acquireModel(profile: ProfileSpec): GenerativeModel {
        synchronized(this) {
            check(!closed && !pendingClose) { "AiCoreBridge has been closed." }
            val gm = models.getOrPut(profile.modelId) {
                if (profile.isDefault) {
                    Generation.getClient()
                } else {
                    Generation.getClient(
                        generationConfig {
                            modelConfig = modelConfig {
                                releaseStage = profile.stageValue
                                preference = profile.prefValue
                            }
                        },
                    )
                }
            }
            activeOps++
            return gm
        }
    }

    private fun releaseModelOp() {
        val toClose: List<GenerativeModel> = synchronized(this) {
            if (activeOps > 0) activeOps--
            if (activeOps == 0 && pendingClose && models.isNotEmpty()) {
                val list = models.values.toList()
                models.clear()
                list
            } else {
                emptyList()
            }
        }
        for (gm in toClose) {
            try {
                gm.close()
            } catch (e: Throwable) {
                Log.w(TAG, "Error closing GenerativeModel: ${e.message}", e)
            }
        }
    }

    private suspend inline fun <T> withModel(
        profile: ProfileSpec,
        block: (GenerativeModel) -> T,
    ): T {
        val gm = acquireModel(profile)
        return try {
            block(gm)
        } finally {
            releaseModelOp()
        }
    }

    fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val stage = call.argument<String>("releaseStage")
        val pref = call.argument<String>("preference")
        when (call.method) {
            "checkStatus" -> handleCheckStatus(resolveProfile(stage, pref), result)
            "listProfiles" -> handleListProfiles(result)
            "downloadModel" -> handleDownloadModel(resolveProfile(stage, pref), result)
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
                    handleGenerateFromImage(
                        profile = resolveProfile(stage, pref),
                        imagePath = imagePath,
                        prompt = prompt,
                        systemInstruction = systemInstruction,
                        result = result,
                    )
                }
            }
            "generateText" -> {
                val prompt = call.argument<String>("prompt").orEmpty()
                val systemInstruction = call.argument<String>("systemInstruction")
                if (prompt.isBlank()) {
                    result.error("INVALID_ARGS", "prompt is required.", null)
                } else {
                    handleGenerateText(
                        profile = resolveProfile(stage, pref),
                        prompt = prompt,
                        systemInstruction = systemInstruction,
                        result = result,
                    )
                }
            }
            else -> result.notImplemented()
        }
    }

    private suspend fun inspectProfile(profile: ProfileSpec): Map<String, Any?> {
        return try {
            withModel(profile) { gm ->
                val status = gm.checkStatus()
                var baseModelName: String? = null
                var tokenLimit: Int? = null
                if (status == FeatureStatus.AVAILABLE || status == FeatureStatus.DOWNLOADABLE) {
                    try {
                        baseModelName = gm.getBaseModelName().takeIf { it.isNotBlank() }
                    } catch (_: Throwable) {
                        // Some devices only report base model name once downloaded.
                    }
                }
                if (status == FeatureStatus.AVAILABLE) {
                    try {
                        tokenLimit = gm.getTokenLimit().takeIf { it > 0 }
                    } catch (_: Throwable) {
                        // Optional metadata.
                    }
                }
                Log.i(
                    TAG,
                    "AI Core profile ${profile.modelId} => ${statusLabel(status)} ($status) base=$baseModelName tokens=$tokenLimit",
                )
                profileStatusMap(
                    profile = profile,
                    status = status,
                    baseModelName = baseModelName,
                    tokenLimit = tokenLimit,
                )
            }
        } catch (e: Throwable) {
            val detail = e.message?.takeIf { it.isNotBlank() }
                ?: "AI Core check failed (${e::class.java.simpleName})."
            Log.w(TAG, "AI Core profile ${profile.modelId} failed: $detail", e)
            profileStatusMap(
                profile = profile,
                status = FeatureStatus.UNAVAILABLE,
                overrideMessage = detail,
            )
        }
    }

    private fun handleCheckStatus(profile: ProfileSpec, result: MethodChannel.Result) {
        scope.launch {
            postSuccess(result, inspectProfile(profile))
        }
    }

    private fun handleListProfiles(result: MethodChannel.Result) {
        scope.launch {
            val profiles = ALL_PROFILES.map { inspectProfile(it) }
            postSuccess(result, profiles)
        }
    }

    private fun handleDownloadModel(profile: ProfileSpec, result: MethodChannel.Result) {
        scope.launch {
            try {
                var shouldInspect = false
                var fallbackResponse: Map<String, Any?>? = null
                withModel(profile) { generativeModel ->
                    when (val initialStatus = generativeModel.checkStatus()) {
                        FeatureStatus.AVAILABLE,
                        FeatureStatus.UNAVAILABLE,
                        FeatureStatus.DOWNLOADING,
                        -> {
                            shouldInspect = true
                        }
                        FeatureStatus.DOWNLOADABLE -> {
                            var downloadError: String? = null
                            generativeModel.download().collect { dlStatus ->
                                when (dlStatus) {
                                    is DownloadStatus.DownloadStarted -> {
                                        Log.i(TAG, "Starting Gemini Nano download (${profile.modelId})")
                                    }
                                    is DownloadStatus.DownloadProgress -> {
                                        Log.d(
                                            TAG,
                                            "Gemini Nano (${profile.modelId}) downloaded ${dlStatus.totalBytesDownloaded} bytes",
                                        )
                                    }
                                    DownloadStatus.DownloadCompleted -> {
                                        Log.i(TAG, "Gemini Nano download complete (${profile.modelId})")
                                    }
                                    is DownloadStatus.DownloadFailed -> {
                                        Log.e(
                                            TAG,
                                            "Gemini Nano download failed (${profile.modelId}): ${dlStatus.e.message}",
                                            dlStatus.e,
                                        )
                                        downloadError = dlStatus.e.message ?: "AI Core download failed."
                                    }
                                }
                            }
                            if (downloadError != null) {
                                fallbackResponse = profileStatusMap(
                                    profile = profile,
                                    status = FeatureStatus.DOWNLOADABLE,
                                    overrideMessage = downloadError,
                                )
                            } else {
                                shouldInspect = true
                            }
                        }
                        else -> {
                            fallbackResponse = profileStatusMap(profile, initialStatus)
                        }
                    }
                }
                if (fallbackResponse != null) {
                    postSuccess(result, fallbackResponse)
                } else if (shouldInspect) {
                    postSuccess(result, inspectProfile(profile))
                }
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core downloadModel (${profile.modelId}) failed: ${e.message}", e)
                postError(
                    result,
                    "AICORE_DOWNLOAD_FAILED",
                    e.message ?: "Failed to download AI Core model.",
                )
            }
        }
    }

    private fun handleGenerateFromImage(
        profile: ProfileSpec,
        imagePath: String,
        prompt: String,
        systemInstruction: String?,
        result: MethodChannel.Result,
    ) {
        scope.launch {
            var bitmap: Bitmap? = null
            try {
                withModel(profile) { generativeModel ->
                    val status = generativeModel.checkStatus()
                    if (status != FeatureStatus.AVAILABLE) {
                        postError(
                            result,
                            "AICORE_NOT_READY",
                            "AI Core (${profile.modelId}) is not ready (${statusLabel(status)}).",
                        )
                        return@withModel
                    }

                    val decodedBitmap = decodeScaledBitmap(imagePath, MAX_IMAGE_DIMENSION)
                        ?: run {
                            postError(
                                result,
                                "IMAGE_DECODE_FAILED",
                                "Could not decode receipt image at $imagePath.",
                            )
                            return@withModel
                        }
                    bitmap = decodedBitmap

                    val cleanSystem = systemInstruction?.trim().orEmpty()
                    val combinedPrompt =
                        if (cleanSystem.isNotEmpty()) "$cleanSystem\n\n$prompt" else prompt
                    val request = generateContentRequest(ImagePart(decodedBitmap), TextPart(combinedPrompt)) {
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
                }
            } catch (e: GenAiException) {
                Log.w(TAG, "AI Core multimodal GenAiException (${profile.modelId}): ${e.message}", e)
                postError(
                    result,
                    "AICORE_GENAI_ERROR",
                    e.message ?: "AI Core multimodal inference failed.",
                )
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core multimodal inference failed (${profile.modelId}): ${e.message}", e)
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
        profile: ProfileSpec,
        prompt: String,
        systemInstruction: String?,
        result: MethodChannel.Result,
    ) {
        scope.launch {
            try {
                withModel(profile) { generativeModel ->
                    val status = generativeModel.checkStatus()
                    if (status != FeatureStatus.AVAILABLE) {
                        postError(
                            result,
                            "AICORE_NOT_READY",
                            "AI Core (${profile.modelId}) is not ready (${statusLabel(status)}).",
                        )
                        return@withModel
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
                }
            } catch (e: GenAiException) {
                Log.w(TAG, "AI Core text GenAiException (${profile.modelId}): ${e.message}", e)
                postError(
                    result,
                    "AICORE_GENAI_ERROR",
                    e.message ?: "AI Core text inference failed.",
                )
            } catch (e: Throwable) {
                Log.w(TAG, "AI Core text inference failed (${profile.modelId}): ${e.message}", e)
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

    private fun profileStatusMap(
        profile: ProfileSpec,
        status: Int,
        baseModelName: String? = null,
        tokenLimit: Int? = null,
        overrideMessage: String? = null,
    ): Map<String, Any?> {
        val (label, defaultMessage) = when (status) {
            FeatureStatus.AVAILABLE ->
                "available" to "On-device AI Core${baseModelName?.let { " ($it)" } ?: ""} is ready."
            FeatureStatus.DOWNLOADABLE ->
                "downloadable" to "Supported on this device and ready to download."
            FeatureStatus.DOWNLOADING ->
                "downloading" to "Model download is currently in progress."
            else ->
                "unavailable" to "Not provisioned on this device."
        }
        return mapOf(
            "modelId" to profile.modelId,
            "releaseStage" to profile.releaseStage,
            "preference" to profile.preference,
            "status" to label,
            "statusCode" to status,
            "baseModelName" to baseModelName,
            "tokenLimit" to tokenLimit,
            "message" to (overrideMessage ?: defaultMessage),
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
        val toClose: List<GenerativeModel> = synchronized(this) {
            pendingClose = true
            if (activeOps == 0 && models.isNotEmpty()) {
                val list = models.values.toList()
                models.clear()
                list
            } else {
                emptyList()
            }
        }
        for (gm in toClose) {
            try {
                gm.close()
            } catch (e: Throwable) {
                Log.w(TAG, "Error closing GenerativeModel: ${e.message}", e)
            }
        }
    }

    companion object {
        private const val TAG = "AiCoreBridge"
        private const val MAX_IMAGE_DIMENSION = 1280

        private val ALL_PROFILES = listOf(
            ProfileSpec("stable", "full", ModelReleaseStage.STABLE, ModelPreference.FULL),
            ProfileSpec("stable", "fast", ModelReleaseStage.STABLE, ModelPreference.FAST),
            ProfileSpec("preview", "full", ModelReleaseStage.PREVIEW, ModelPreference.FULL),
            ProfileSpec("preview", "fast", ModelReleaseStage.PREVIEW, ModelPreference.FAST),
        )
    }
}
