// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.google.mlkit.vision.barcode.BarcodeScanner
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.GlobalHistogramBinarizer
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.EnumMap
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Exposes Android Storage Access Framework (SAF) import/export over
 * [STORAGE_CHANNEL], runtime flavor capabilities over [CONFIG_CHANNEL],
 * in-app APK installation over [UPDATER_CHANNEL], Android Share image intake
 * over [SHARE_CHANNEL], notification auto-capture + background keep-alive over
 * [NOTIFICATIONS_CHANNEL], and Home Screen Widget sync over [WIDGETS_CHANNEL].
 */
class MainActivity : FlutterActivity() {
    private var pendingSafPickResult: MethodChannel.Result? = null
    private var pendingSafSaveResult: MethodChannel.Result? = null
    private var pendingSafSaveSourcePath: String? = null
    private var pendingInstallPermResult: MethodChannel.Result? = null
    private var pendingPostNotifResult: MethodChannel.Result? = null
    private var shareChannel: MethodChannel? = null
    private var notificationsChannel: MethodChannel? = null
    private var widgetsChannel: MethodChannel? = null
    private var aiCoreBridge: AiCoreBridge? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var isShareListenerReady: Boolean = false
    private var isWidgetListenerReady: Boolean = false
    private val testNotificationId = AtomicInteger(8500)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureWidgetActionFromIntent(intent)
        deliverSharedImageIfReady()
        deliverWidgetActionIfReady()
    }

    override fun onResume() {
        super.onResume()
        captureWidgetActionFromIntent(intent)
        deliverSharedImageIfReady()
        deliverWidgetActionIfReady()
        WidgetDataStore.refreshIfStaleDate(this)
        if (BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE) {
            if (isNotificationAccessGranted()) {
                NotificationCaptureBridge.requestRebindIfNeeded(this)
            }
            if (NotificationCaptureBridge.isKeepAliveEnabled(this) &&
                !BackgroundKeepAliveService.isRunning
            ) {
                BackgroundKeepAliveService.start(this)
            }
        }
    }

    override fun onDestroy() {
        NotificationCaptureBridge.setLiveListener(null)
        aiCoreBridge?.close()
        aiCoreBridge = null
        releaseMulticastLock()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONFIG_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFlavorConfig" -> result.success(
                        mapOf(
                            "supportsNotificationCapture" to BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE,
                            "applicationId" to applicationContext.packageName,
                            "isDebug" to ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0),
                        )
                    )
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAN_SYNC_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanQrCode" -> launchQrCodeScanner(result)
                    "acquireMulticastLock" -> {
                        acquireMulticastLock()
                        result.success(true)
                    }
                    "releaseMulticastLock" -> {
                        releaseMulticastLock()
                        result.success(true)
                    }
                    "getDeviceName" -> {
                        val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
                        val model = Build.MODEL?.trim().orEmpty()
                        val isDebug = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                        val base = if (model.lowercase().startsWith(manufacturer.lowercase())) {
                            model
                        } else {
                            "$manufacturer $model".trim()
                        }.ifBlank { "Android Phone" }
                        result.success(if (isDebug) "$base (Dev)" else base)
                    }
                    "getSyncEnvironment" -> {
                        val isDebug = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                        result.success(if (isDebug) "dev" else "release")
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STORAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFileToTemp" -> {
                        val mimeTypes = call.argument<List<String>>("mimeTypes")
                            ?.filter { it.isNotBlank() }
                            ?: listOf("*/*")
                        launchSafOpenDocument(mimeTypes, result)
                    }
                    "saveFileFromPath" -> {
                        val sourcePath = call.argument<String>("sourcePath").orEmpty()
                        val suggestedName = call.argument<String>("suggestedName").orEmpty()
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        if (sourcePath.isBlank() || !File(sourcePath).exists()) {
                            result.error("SOURCE_MISSING", "Source file does not exist.", null)
                        } else {
                            launchSafCreateDocument(
                                sourcePath = sourcePath,
                                suggestedName = suggestedName.ifBlank { "butterfly_export" },
                                mimeType = mimeType,
                                result = result,
                            )
                        }
                    }
                    "saveAutoBackupFromPath" -> {
                        val sourcePath = call.argument<String>("sourcePath").orEmpty()
                        val fileName = sanitizeAutoBackupFileName(
                            call.argument<String>("fileName").orEmpty()
                        )
                        if (sourcePath.isBlank() || !File(sourcePath).exists()) {
                            result.error("SOURCE_MISSING", "Source backup file does not exist.", null)
                        } else {
                            Thread {
                                try {
                                    val info = saveAutoBackupFile(File(sourcePath), fileName)
                                    runOnUiThread { result.success(info) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        result.error(
                                            "AUTO_BACKUP_SAVE_ERROR",
                                            e.message ?: "Failed to save auto-backup.",
                                            null,
                                        )
                                    }
                                }
                            }.start()
                        }
                    }
                    "getAutoBackupInfo" -> {
                        val fileName = sanitizeAutoBackupFileName(
                            call.argument<String>("fileName").orEmpty()
                        )
                        Thread {
                            try {
                                val info = getAutoBackupInfo(fileName)
                                runOnUiThread { result.success(info) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error(
                                        "AUTO_BACKUP_INFO_ERROR",
                                        e.message ?: "Failed to inspect auto-backup.",
                                        null,
                                    )
                                }
                            }
                        }.start()
                    }
                    "copyAutoBackupToTemp" -> {
                        val fileName = sanitizeAutoBackupFileName(
                            call.argument<String>("fileName").orEmpty()
                        )
                        Thread {
                            try {
                                val tempPath = copyAutoBackupToTemp(fileName)
                                runOnUiThread { result.success(tempPath) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error(
                                        "AUTO_BACKUP_READ_ERROR",
                                        e.message ?: "Failed to read auto-backup.",
                                        null,
                                    )
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> result.success(canInstallPackages())
                    "requestInstallPermission" -> requestInstallPermission(result)
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                        } else {
                            installApk(path, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "consumePendingSharedImage" -> {
                            isShareListenerReady = true
                            result.success(SharedImageHandoff.consume())
                        }
                        "shareImage" -> {
                            val path = call.argument<String>("path")
                            val mimeType = call.argument<String>("mimeType") ?: "image/png"
                            val text = call.argument<String>("text")
                            val subject = call.argument<String>("subject")
                            if (path.isNullOrBlank()) {
                                result.error("INVALID_PATH", "Image path is empty", null)
                            } else {
                                shareImageFile(path, mimeType, text, subject, result)
                            }
                        }
                        "decodeQrFromImage" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                            if (bytes == null || bytes.isEmpty()) {
                                result.success(null)
                            } else {
                                decodeQrFromImageBytes(bytes, result)
                            }
                        }
                        "compressQrImage" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                            val maxDimension = call.argument<Int>("maxDimension") ?: 440
                            val quality = call.argument<Int>("quality") ?: 85
                            if (bytes == null || bytes.isEmpty()) {
                                result.success(null)
                            } else {
                                compressQrImageBytes(bytes, maxDimension, quality, result)
                            }
                        }
                        else -> result.notImplemented()
                    }
                }
            }

        notificationsChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATIONS_CHANNEL)
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        if (!BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE) {
                            when (call.method) {
                                "isNotificationAccessGranted",
                                "isListenerConnected",
                                "isKeepAliveEnabled",
                                "isKeepAliveRunning",
                                "setKeepAliveEnabled",
                                "postTestNotification" -> result.success(false)
                                "getEnabledPackages",
                                "drainInbox",
                                "scanActiveNotifications" -> result.success(emptyList<String>())
                                else -> result.success(null)
                            }
                            return@setMethodCallHandler
                        }

                        when (call.method) {
                            "isNotificationAccessGranted" -> {
                                val granted = isNotificationAccessGranted()
                                if (granted) {
                                    NotificationCaptureBridge.requestRebindIfNeeded(this)
                                }
                                result.success(granted)
                            }
                            "isListenerConnected" ->
                                result.success(NotificationCaptureBridge.isServiceBound())
                            "openNotificationAccessSettings" -> {
                                openNotificationAccessSettings()
                                result.success(true)
                            }
                            "isIgnoringBatteryOptimizations" ->
                                result.success(isIgnoringBatteryOptimizations())
                            "requestIgnoreBatteryOptimizations" -> {
                                requestIgnoreBatteryOptimizations()
                                result.success(true)
                            }
                            "openAutostartSettings" -> {
                                openAutostartSettings()
                                result.success(true)
                            }
                            "hasPostNotificationPermission" ->
                                result.success(hasPostNotificationPermission())
                            "requestPostNotificationPermission" ->
                                requestPostNotificationPermission(result)
                            "isKeepAliveEnabled" ->
                                result.success(NotificationCaptureBridge.isKeepAliveEnabled(this))
                            "isKeepAliveRunning" ->
                                result.success(BackgroundKeepAliveService.isRunning)
                            "setKeepAliveEnabled" -> {
                                val enabled = call.argument<Boolean>("enabled") ?: false
                                NotificationCaptureBridge.setKeepAliveEnabled(this, enabled)
                                if (enabled) {
                                    result.success(BackgroundKeepAliveService.start(this))
                                } else {
                                    BackgroundKeepAliveService.stop(this)
                                    result.success(true)
                                }
                            }
                            "getEnabledPackages" ->
                                result.success(
                                    NotificationCaptureBridge.getEnabledPackages(this).toList()
                                )
                            "setEnabledPackages" -> {
                                val list = call.argument<List<String>>("packages") ?: emptyList()
                                NotificationCaptureBridge.setEnabledPackages(this, list.toSet())
                                result.success(true)
                            }
                            "drainInbox" -> {
                                if (isNotificationAccessGranted()) {
                                    NotificationCaptureBridge.requestRebindIfNeeded(this)
                                }
                                val appCtx = applicationContext
                                ioExecutor.execute {
                                    val drained = NotificationCaptureBridge.drainInbox(appCtx)
                                    runOnUiThread { result.success(drained) }
                                }
                            }
                            "scanActiveNotifications" -> {
                                if (!isNotificationAccessGranted()) {
                                    result.success(emptyList<String>())
                                } else {
                                    NotificationCaptureBridge.scanActiveNotificationsAsync(this) { payloads ->
                                        runOnUiThread {
                                            result.success(payloads)
                                        }
                                    }
                                }
                            }
                            "clearInbox" -> {
                                val appCtx = applicationContext
                                ioExecutor.execute {
                                    NotificationCaptureBridge.clearInbox(appCtx)
                                    runOnUiThread { result.success(true) }
                                }
                            }
                            "postTestNotification" -> {
                                val title = call.argument<String>("title").orEmpty()
                                val text = call.argument<String>("text").orEmpty()
                                val bigText = call.argument<String>("bigText")
                                val simulatedPackage = call.argument<String>("simulatedPackage")
                                    ?: "com.google.android.apps.walletnfcrel"
                                result.success(
                                    postTestNotification(title, text, bigText, simulatedPackage)
                                )
                            }
                            else -> result.notImplemented()
                        }
                    }
                }

        if (BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE) {
            NotificationCaptureBridge.setLiveListener { jsonLine ->
                runOnUiThread {
                    notificationsChannel?.invokeMethod("onNotificationCaptured", jsonLine)
                }
            }
        }

        widgetsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGETS_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "updateWidgetSnapshot" -> {
                            val json = call.argument<String>("json").orEmpty()
                            if (json.isNotEmpty()) {
                                val appCtx = applicationContext
                                ioExecutor.execute {
                                    WidgetDataStore.saveSnapshot(appCtx, json)
                                }
                            }
                            result.success(true)
                        }
                        "consumePendingWidgetAction" -> {
                            isWidgetListenerReady = true
                            captureWidgetActionFromIntent(intent)
                            result.success(WidgetActionHandoff.consume())
                        }
                        else -> result.notImplemented()
                    }
                }
            }

        aiCoreBridge?.close()
        val aiBridge = AiCoreBridge().also { aiCoreBridge = it }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AICORE_CHANNEL)
            .setMethodCallHandler { call, result ->
                aiBridge.handleMethodCall(call, result)
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HYPER_ISLAND_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> result.success(HyperIslandManager.getStatus(this))
                    "setConfig" -> {
                        HyperIslandManager.saveConfig(
                            context = this,
                            enabled = call.argument<Boolean>("enabled"),
                            capturedPaymentEnabled = call.argument<Boolean>("capturedPaymentEnabled"),
                            progressTasksEnabled = call.argument<Boolean>("progressTasksEnabled"),
                            dailySpendMode = call.argument<String>("dailySpendMode"),
                        )
                        result.success(HyperIslandManager.getStatus(this))
                    }
                    "openSettings" -> {
                        HyperIslandManager.openHyperIslandSettings(this)
                        result.success(true)
                    }
                    "requestPostNotificationPermission" -> {
                        requestPostNotificationPermission(result)
                    }
                    "showCapturedPayment" -> {
                        val title = call.argument<String>("title").orEmpty()
                        val subtitle = call.argument<String>("subtitle").orEmpty()
                        val chipText = call.argument<String>("chipText").orEmpty()
                        val pendingCount = call.argument<Int>("pendingCount") ?: 1
                        val isInflow = call.argument<Boolean>("isInflow") ?: false
                        val onlyAlertOnce = call.argument<Boolean>("onlyAlertOnce") ?: true
                        result.success(
                            HyperIslandManager.showCapturedPaymentIsland(
                                context = this,
                                title = title,
                                subtitle = subtitle,
                                chipText = chipText,
                                pendingCount = pendingCount,
                                isInflow = isInflow,
                                onlyAlertOnce = onlyAlertOnce,
                            ),
                        )
                    }
                    "dismissCapturedPayment" -> {
                        HyperIslandManager.dismissCapturedPayment(this)
                        result.success(true)
                    }
                    "showTaskProgress" -> {
                        val taskKey = call.argument<String>("taskKey") ?: "task"
                        val title = call.argument<String>("title").orEmpty()
                        val subtitle = call.argument<String>("subtitle").orEmpty()
                        val progressPercent = call.argument<Int>("progressPercent")
                        val isCompleted = call.argument<Boolean>("isCompleted") ?: false
                        val isError = call.argument<Boolean>("isError") ?: false
                        val openAction = call.argument<String>("openAction")
                            ?: WidgetDataStore.ACTION_OPEN_HOME
                        result.success(
                            HyperIslandManager.showTaskProgressIsland(
                                context = this,
                                taskKey = taskKey,
                                title = title,
                                subtitle = subtitle,
                                progressPercent = progressPercent,
                                isCompleted = isCompleted,
                                isError = isError,
                                openAction = openAction,
                            ),
                        )
                    }
                    "dismissTaskProgress" -> {
                        HyperIslandManager.dismissTaskProgress(this)
                        result.success(true)
                    }
                    "showTestPreview" -> {
                        result.success(HyperIslandManager.showTestPreview(this))
                    }
                    "cancelAll" -> {
                        HyperIslandManager.cancelAll(this)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // -------------------------------------------------------------------------
    // Android Storage Access Framework (SAF) — Zero Storage Permissions Needed
    // -------------------------------------------------------------------------

    private fun launchSafOpenDocument(mimeTypes: List<String>, result: MethodChannel.Result) {
        pendingSafPickResult?.success(null)
        pendingSafPickResult = result

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (mimeTypes.size == 1) mimeTypes.first() else "*/*"
            if (mimeTypes.size > 1) {
                putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
            }
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SAF_PICK_FILE)
        } catch (e: ActivityNotFoundException) {
            pendingSafPickResult?.error("NO_PICKER", "No document picker available: ${e.message}", null)
            pendingSafPickResult = null
        }
    }

    private fun launchSafCreateDocument(
        sourcePath: String,
        suggestedName: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        pendingSafSaveResult?.success(null)
        pendingSafSaveResult = result
        pendingSafSaveSourcePath = sourcePath

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, suggestedName)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SAF_SAVE_FILE)
        } catch (e: ActivityNotFoundException) {
            pendingSafSaveResult?.error("NO_PICKER", "No save dialog available: ${e.message}", null)
            pendingSafSaveResult = null
            pendingSafSaveSourcePath = null
        }
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val name = cursor.getString(0)
                        if (!name.isNullOrBlank()) return name
                    }
                }
        } catch (_: Exception) {
            // Fall through to default name.
        }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "document"
    }

    private fun copyPickedUriToCache(uri: Uri): Map<String, String> {
        val displayName = resolveDisplayName(uri)
        val safeSuffix = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val destFile = File(cacheDir, "saf_pick_${UUID.randomUUID()}_$safeSuffix")
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(destFile).use { output ->
                input.copyTo(output)
            }
        } ?: throw IllegalStateException("Could not open selected document.")
        return mapOf(
            "path" to destFile.absolutePath,
            "name" to displayName,
        )
    }

    private fun copyFileToSafUri(sourcePath: String, targetUri: Uri): String {
        val source = File(sourcePath)
        if (!source.exists()) {
            throw IllegalStateException("Export source file is missing.")
        }
        contentResolver.openOutputStream(targetUri, "wt")?.use { output ->
            FileInputStream(source).use { input ->
                input.copyTo(output)
            }
            output.flush()
        } ?: throw IllegalStateException("Could not open destination document for writing.")
        return resolveDisplayName(targetUri)
    }

    // -------------------------------------------------------------------------
    // Pre-Update Auto-Backup Storage (Single Rolling File — Zero Duplicates)
    // -------------------------------------------------------------------------

    private fun sanitizeAutoBackupFileName(raw: String): String {
        val cleaned = raw.trim().replace(Regex("[^A-Za-z0-9._-]"), "_")
        if (cleaned.isBlank()) return "butterfly_auto_backup.sqlite"
        return if (cleaned.endsWith(".sqlite", ignoreCase = true)) cleaned else "$cleaned.sqlite"
    }

    private fun autoBackupPrefs() =
        applicationContext.getSharedPreferences(AUTO_BACKUP_PREFS_NAME, Context.MODE_PRIVATE)

    private fun getPrivateAutoBackupFile(fileName: String): File =
        File(File(filesDir, "auto_backups"), fileName)

    private fun getAutoBackupFallbackFile(fileName: String): File {
        val baseDir = getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS) ?: filesDir
        return File(File(baseDir, "auto_backups"), fileName)
    }

    private fun saveAutoBackupFile(source: File, fileName: String): Map<String, Any> =
        synchronized(autoBackupLock) {
            if (!source.exists() || source.length() <= 0L) {
                throw IllegalStateException("Auto-backup snapshot is missing or empty.")
            }
            // Store pre-update auto-backups strictly inside app-private internal
            // storage (filesDir/auto_backups) rather than public MediaStore.Downloads,
            // and clean up any legacy external/Downloads copies.
            val saved = saveAutoBackupToPrivateFile(source, fileName)
            runCatching {
                val legacyExt = getAutoBackupFallbackFile(fileName)
                if (legacyExt.exists() && legacyExt.absolutePath != getPrivateAutoBackupFile(fileName).absolutePath) {
                    legacyExt.delete()
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                runCatching {
                    for (entry in queryMediaStoreAutoBackupsQ(fileName)) {
                        runCatching { contentResolver.delete(entry.uri, null, null) }
                    }
                    autoBackupPrefs().edit()
                        .remove(KEY_AUTO_BACKUP_URI_PREFIX + fileName)
                        .apply()
                }
            }
            return saved
        }

    private fun getAutoBackupInfo(fileName: String): Map<String, Any>? =
        synchronized(autoBackupLock) {
            val privateFile = getPrivateAutoBackupFile(fileName)
            if (privateFile.exists() && privateFile.length() > 0L) {
                return mapOf(
                    "fileName" to privateFile.name,
                    "locationLabel" to "App Storage/auto_backups/${privateFile.name}",
                    "sizeBytes" to privateFile.length(),
                    "updatedAtEpochMs" to privateFile.lastModified(),
                )
            }
            val fallback = getAutoBackupFallbackFile(fileName)
            if (fallback.exists() && fallback.length() > 0L) {
                return mapOf(
                    "fileName" to fallback.name,
                    "locationLabel" to "App Storage/auto_backups/${fallback.name}",
                    "sizeBytes" to fallback.length(),
                    "updatedAtEpochMs" to fallback.lastModified(),
                )
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                runCatching { findExistingMediaStoreAutoBackupQ(fileName) }
                    .getOrNull()
                    ?.let { entry ->
                        if (entry.sizeBytes > 0L) {
                            return mapOf(
                                "fileName" to entry.displayName,
                                "locationLabel" to "Downloads/Butterfly/${entry.displayName}",
                                "sizeBytes" to entry.sizeBytes,
                                "updatedAtEpochMs" to entry.updatedAtEpochMs,
                            )
                        }
                    }
            }
            return null
        }

    private fun copyAutoBackupToTemp(fileName: String): String? =
        synchronized(autoBackupLock) {
            val destFile = File(cacheDir, "auto_backup_restore_${UUID.randomUUID()}.sqlite")
            val privateFile = getPrivateAutoBackupFile(fileName)
            if (privateFile.exists() && privateFile.length() > 0L) {
                FileInputStream(privateFile).use { input ->
                    FileOutputStream(destFile).use { output ->
                        input.copyTo(output)
                    }
                }
                return destFile.absolutePath
            }
            val fallback = getAutoBackupFallbackFile(fileName)
            if (fallback.exists() && fallback.length() > 0L) {
                FileInputStream(fallback).use { input ->
                    FileOutputStream(destFile).use { output ->
                        input.copyTo(output)
                    }
                }
                return destFile.absolutePath
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val entry = runCatching { findExistingMediaStoreAutoBackupQ(fileName) }.getOrNull()
                if (entry != null && entry.sizeBytes > 0L) {
                    contentResolver.openInputStream(entry.uri)?.use { input ->
                        FileOutputStream(destFile).use { output ->
                            input.copyTo(output)
                        }
                    } ?: throw IllegalStateException("Could not open auto-backup document.")
                    return destFile.absolutePath
                }
            }
            return null
        }

    private data class MediaStoreBackupEntry(
        val uri: Uri,
        val displayName: String,
        val sizeBytes: Long,
        val updatedAtEpochMs: Long,
    )

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun queryMediaStoreAutoBackupsQ(fileName: String): List<MediaStoreBackupEntry> {
        val baseName = fileName.removeSuffix(".sqlite")
        val results = LinkedHashMap<String, MediaStoreBackupEntry>()
        val projection = arrayOf(
            MediaStore.Downloads._ID,
            MediaStore.Downloads.DISPLAY_NAME,
            MediaStore.Downloads.SIZE,
            MediaStore.Downloads.DATE_MODIFIED,
        )
        val selection =
            "(${MediaStore.Downloads.RELATIVE_PATH} = ? OR ${MediaStore.Downloads.RELATIVE_PATH} = ?) " +
                "AND (${MediaStore.Downloads.DISPLAY_NAME} = ? OR ${MediaStore.Downloads.DISPLAY_NAME} LIKE ?)"
        val selectionArgs = arrayOf(
            AUTO_BACKUP_RELATIVE_PATH,
            AUTO_BACKUP_RELATIVE_PATH.trimEnd('/'),
            fileName,
            "$baseName (%).sqlite",
        )
        contentResolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            "${MediaStore.Downloads.DATE_MODIFIED} DESC",
        )?.use { cursor ->
            val idIdx = cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID)
            val nameIdx = cursor.getColumnIndexOrThrow(MediaStore.Downloads.DISPLAY_NAME)
            val sizeIdx = cursor.getColumnIndexOrThrow(MediaStore.Downloads.SIZE)
            val modIdx = cursor.getColumnIndexOrThrow(MediaStore.Downloads.DATE_MODIFIED)
            while (cursor.moveToNext()) {
                val id = cursor.getLong(idIdx)
                val uri = ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id)
                val name = cursor.getString(nameIdx) ?: fileName
                val size = cursor.getLong(sizeIdx)
                val modSec = cursor.getLong(modIdx)
                results[uri.toString()] = MediaStoreBackupEntry(
                    uri = uri,
                    displayName = name,
                    sizeBytes = size,
                    updatedAtEpochMs = if (modSec > 0L) modSec * 1000L else System.currentTimeMillis(),
                )
            }
        }

        // Also check any previously saved MediaStore URI in case OEM formatting
        // of RELATIVE_PATH differed slightly.
        val savedUriStr = autoBackupPrefs().getString(KEY_AUTO_BACKUP_URI_PREFIX + fileName, null)
        if (!savedUriStr.isNullOrBlank() && !results.containsKey(savedUriStr)) {
            val savedUri = runCatching { Uri.parse(savedUriStr) }.getOrNull()
            if (savedUri != null) {
                readMediaStoreEntryQ(savedUri, fileName)?.let { entry ->
                    results[savedUriStr] = entry
                }
            }
        }
        return results.values.toList()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun readMediaStoreEntryQ(uri: Uri, fallbackName: String): MediaStoreBackupEntry? {
        val projection = arrayOf(
            MediaStore.Downloads.DISPLAY_NAME,
            MediaStore.Downloads.SIZE,
            MediaStore.Downloads.DATE_MODIFIED,
        )
        return runCatching {
            contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
                if (!cursor.moveToFirst()) return@use null
                val name = cursor.getString(0)?.takeIf { it.isNotBlank() } ?: fallbackName
                val size = cursor.getLong(1)
                val modSec = cursor.getLong(2)
                MediaStoreBackupEntry(
                    uri = uri,
                    displayName = name,
                    sizeBytes = size,
                    updatedAtEpochMs = if (modSec > 0L) modSec * 1000L else System.currentTimeMillis(),
                )
            }
        }.getOrNull()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun findExistingMediaStoreAutoBackupQ(fileName: String): MediaStoreBackupEntry? {
        val entries = queryMediaStoreAutoBackupsQ(fileName)
        if (entries.isEmpty()) return null
        return entries.firstOrNull { it.displayName.equals(fileName, ignoreCase = true) }
            ?: entries.first()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveAutoBackupViaMediaStoreQ(source: File, fileName: String): Map<String, Any> {
        val existingEntries = queryMediaStoreAutoBackupsQ(fileName)
        val canonical = existingEntries.firstOrNull {
            it.displayName.equals(fileName, ignoreCase = true)
        } ?: existingEntries.firstOrNull()

        // Delete any duplicate app-owned entries so only a single rolling file exists.
        if (canonical != null) {
            for (entry in existingEntries) {
                if (entry.uri != canonical.uri) {
                    runCatching { contentResolver.delete(entry.uri, null, null) }
                }
            }
        }

        // Overwrite the existing canonical URI in-place so Android never creates "(1)" duplicates.
        if (canonical != null) {
            val overwritten = runCatching {
                contentResolver.openOutputStream(canonical.uri, "wt")?.use { output ->
                    FileInputStream(source).use { input ->
                        input.copyTo(output)
                    }
                    output.flush()
                } ?: throw IllegalStateException("Could not open existing auto-backup for overwrite.")
                runCatching {
                    val touch = ContentValues().apply {
                        put(MediaStore.Downloads.DATE_MODIFIED, System.currentTimeMillis() / 1000L)
                    }
                    contentResolver.update(canonical.uri, touch, null, null)
                }
                true
            }.getOrDefault(false)

            if (overwritten) {
                autoBackupPrefs().edit()
                    .putString(KEY_AUTO_BACKUP_URI_PREFIX + fileName, canonical.uri.toString())
                    .apply()
                val refreshed = readMediaStoreEntryQ(canonical.uri, fileName)
                val finalName = refreshed?.displayName ?: canonical.displayName
                val finalSize = refreshed?.sizeBytes?.takeIf { it > 0L } ?: source.length()
                val finalUpdated = refreshed?.updatedAtEpochMs ?: System.currentTimeMillis()
                return mapOf(
                    "fileName" to finalName,
                    "locationLabel" to "Downloads/Butterfly/$finalName",
                    "sizeBytes" to finalSize,
                    "updatedAtEpochMs" to finalUpdated,
                )
            } else {
                runCatching { contentResolver.delete(canonical.uri, null, null) }
                autoBackupPrefs().edit()
                    .remove(KEY_AUTO_BACKUP_URI_PREFIX + fileName)
                    .apply()
            }
        }

        // Insert a brand-new canonical entry atomically using IS_PENDING.
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
            put(MediaStore.Downloads.RELATIVE_PATH, AUTO_BACKUP_RELATIVE_PATH)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val insertedUri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore failed to create auto-backup entry.")

        try {
            contentResolver.openOutputStream(insertedUri, "wt")?.use { output ->
                FileInputStream(source).use { input ->
                    input.copyTo(output)
                }
                output.flush()
            } ?: throw IllegalStateException("Could not open new auto-backup stream.")

            val publish = ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }
            contentResolver.update(insertedUri, publish, null, null)
        } catch (e: Exception) {
            runCatching { contentResolver.delete(insertedUri, null, null) }
            throw e
        }

        autoBackupPrefs().edit()
            .putString(KEY_AUTO_BACKUP_URI_PREFIX + fileName, insertedUri.toString())
            .apply()

        val refreshed = readMediaStoreEntryQ(insertedUri, fileName)
        val finalName = refreshed?.displayName ?: fileName
        val finalSize = refreshed?.sizeBytes?.takeIf { it > 0L } ?: source.length()
        val finalUpdated = refreshed?.updatedAtEpochMs ?: System.currentTimeMillis()
        return mapOf(
            "fileName" to finalName,
            "locationLabel" to "Downloads/Butterfly/$finalName",
            "sizeBytes" to finalSize,
            "updatedAtEpochMs" to finalUpdated,
        )
    }

    private fun saveAutoBackupToPrivateFile(source: File, fileName: String): Map<String, Any> {
        val target = getPrivateAutoBackupFile(fileName)
        val dir = target.parentFile ?: filesDir
        if (!dir.exists()) {
            dir.mkdirs()
        }
        // Clean up any leftover temp files in this folder.
        dir.listFiles()?.forEach { child ->
            if (child.isFile && child.name.endsWith(".tmp")) {
                runCatching { child.delete() }
            }
        }
        val tempFile = File(dir, "$fileName.tmp")
        try {
            FileInputStream(source).use { input ->
                FileOutputStream(tempFile).use { output ->
                    input.copyTo(output)
                    output.flush()
                }
            }
            if (target.exists() && !target.delete()) {
                // Overwrite directly if target could not be unlinked first.
                FileInputStream(tempFile).use { input ->
                    FileOutputStream(target).use { output ->
                        input.copyTo(output)
                        output.flush()
                    }
                }
                tempFile.delete()
            } else if (!tempFile.renameTo(target)) {
                FileInputStream(tempFile).use { input ->
                    FileOutputStream(target).use { output ->
                        input.copyTo(output)
                        output.flush()
                    }
                }
                tempFile.delete()
            }
        } catch (e: Exception) {
            runCatching { tempFile.delete() }
            throw e
        }

        return mapOf(
            "fileName" to target.name,
            "locationLabel" to "App Storage/auto_backups/${target.name}",
            "sizeBytes" to target.length(),
            "updatedAtEpochMs" to target.lastModified(),
        )
    }

    // -------------------------------------------------------------------------
    // Widgets & Shared Images
    // -------------------------------------------------------------------------

    private fun captureWidgetActionFromIntent(intent: Intent?) {
        val action = intent?.getStringExtra(WidgetDataStore.EXTRA_WIDGET_ACTION) ?: return
        intent.removeExtra(WidgetDataStore.EXTRA_WIDGET_ACTION)
        WidgetActionHandoff.set(action)
    }

    private fun deliverWidgetActionIfReady() {
        if (!isWidgetListenerReady || widgetsChannel == null) return
        val action = WidgetActionHandoff.consume() ?: return
        widgetsChannel?.invokeMethod("onWidgetAction", action)
    }

    private fun deliverSharedImageIfReady() {
        if (!isShareListenerReady || shareChannel == null) return
        val cachedPath = SharedImageHandoff.consume() ?: return
        shareChannel?.invokeMethod("onSharedImage", cachedPath)
    }

    // -------------------------------------------------------------------------
    // Notification Capture Helpers (`auto` flavor)
    // -------------------------------------------------------------------------

    private fun isNotificationAccessGranted(): Boolean {
        val enabledPackages = NotificationManagerCompat.getEnabledListenerPackages(this)
        if (enabledPackages.contains(packageName)) return true
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        val target = ComponentName(this, TransactionNotificationListener::class.java)
            .flattenToString()
        return flat.split(':').any { it.equals(target, ignoreCase = true) }
    }

    private fun openNotificationAccessSettings() {
        try {
            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        } catch (_: ActivityNotFoundException) {
            openAppDetailsSettings()
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = getSystemService(PowerManager::class.java) ?: return false
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    @SuppressLint("BatteryLife")
    private fun requestIgnoreBatteryOptimizations() {
        try {
            val intent = Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:$packageName")
            )
            startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: ActivityNotFoundException) {
                openAppDetailsSettings()
            }
        }
    }

    private fun openAutostartSettings() {
        val oemIntents = listOf(
            Intent().setComponent(
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity"
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.powercenter.PowerSettings"
                )
            ),
        )
        for (candidate in oemIntents) {
            try {
                startActivity(candidate)
                return
            } catch (_: Exception) {
                // Try next vendor screen.
            }
        }
        openAppDetailsSettings()
    }

    private fun openAppDetailsSettings() {
        try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null)
                )
            )
        } catch (_: ActivityNotFoundException) {
            // No-op if settings cannot be opened.
        }
    }

    private fun hasPostNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestPostNotificationPermission(result: MethodChannel.Result) {
        if (hasPostNotificationPermission()) {
            result.success(true)
            return
        }
        pendingPostNotifResult?.success(hasPostNotificationPermission())
        pendingPostNotifResult = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_POST_NOTIFICATIONS
            )
        } else {
            result.success(true)
            pendingPostNotifResult = null
        }
    }

    private fun postTestNotification(
        title: String,
        text: String,
        bigText: String?,
        simulatedPackage: String,
    ): Boolean {
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!isDebuggable) return false
        if (!hasPostNotificationPermission()) return false

        val manager = getSystemService(NotificationManager::class.java) ?: return false
        if (manager.getNotificationChannel(NotificationCaptureBridge.TEST_TRIGGER_CHANNEL_ID) == null) {
            val channel = NotificationChannel(
                NotificationCaptureBridge.TEST_TRIGGER_CHANNEL_ID,
                "Notification Capture Test",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Posts real test payment notifications to verify status-bar capture."
            }
            manager.createNotificationChannel(channel)
        }

        val builder = NotificationCompat.Builder(
            this,
            NotificationCaptureBridge.TEST_TRIGGER_CHANNEL_ID
        )
            .setSmallIcon(R.drawable.ic_stat_butterfly)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)

        if (!bigText.isNullOrBlank()) {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(bigText))
        }

        val tag = "${NotificationCaptureBridge.TEST_TAG_PREFIX}$simulatedPackage"
        return try {
            manager.notify(tag, testNotificationId.incrementAndGet(), builder.build())
            true
        } catch (_: SecurityException) {
            false
        }
    }

    // -------------------------------------------------------------------------
    // OTA APK Installer
    // -------------------------------------------------------------------------

    private fun canInstallPackages(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    private fun requestInstallPermission(result: MethodChannel.Result) {
        if (canInstallPackages()) {
            result.success(true)
            return
        }
        pendingInstallPermResult?.success(canInstallPackages())
        pendingInstallPermResult = result

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            )
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQUEST_INSTALL_PACKAGES)
            } catch (_: ActivityNotFoundException) {
                pendingInstallPermResult?.success(false)
                pendingInstallPermResult = null
            }
        } else {
            result.success(true)
        }
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        val apkFile = File(path)
        if (!apkFile.exists()) {
            result.error("FILE_NOT_FOUND", "APK not found at $path", null)
            return
        }
        try {
            val flags = PackageManager.PackageInfoFlags.of(
                PackageManager.GET_SIGNING_CERTIFICATES.toLong(),
            )
            val archiveInfo = packageManager.getPackageArchiveInfo(apkFile.absolutePath, flags)
            if (archiveInfo == null) {
                result.error("INVALID_APK", "Downloaded file is not a valid Android APK.", null)
                return
            }
            if (archiveInfo.packageName != packageName) {
                result.error(
                    "PACKAGE_MISMATCH",
                    "APK package (${archiveInfo.packageName}) does not match installed app ($packageName).",
                    null,
                )
                return
            }
            val currentInfo = packageManager.getPackageInfo(packageName, flags)
            val archiveSigners = archiveInfo.signingInfo?.let { info ->
                if (info.hasMultipleSigners()) info.apkContentsSigners else info.signingCertificateHistory
            }?.map { it.toCharsString() }?.toSet().orEmpty()
            val currentSigners = currentInfo.signingInfo?.let { info ->
                if (info.hasMultipleSigners()) info.apkContentsSigners else info.signingCertificateHistory
            }?.map { it.toCharsString() }?.toSet().orEmpty()
            if (archiveSigners.isEmpty() ||
                currentSigners.isEmpty() ||
                archiveSigners.intersect(currentSigners).isEmpty()
            ) {
                result.error(
                    "SIGNATURE_MISMATCH",
                    "APK signing certificate does not match the installed app.",
                    null,
                )
                return
            }

            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", apkFile)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("INSTALL_ERROR", e.message, null)
        }
    }

    private fun shareImageFile(
        path: String,
        mimeType: String,
        text: String?,
        subject: String?,
        result: MethodChannel.Result,
    ) {
        val imageFile = File(path)
        if (!imageFile.exists()) {
            result.error("FILE_NOT_FOUND", "Image file not found at $path", null)
            return
        }
        try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", imageFile)
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!text.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                clipData = ClipData.newUri(contentResolver, subject ?: "Collection Receipt", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(sendIntent, subject ?: "Share Collection Receipt")
            chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(chooser)
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_ERROR", e.message, null)
        }
    }

    private val qrDecodeExecutor = Executors.newSingleThreadExecutor()

    private fun decodeQrFromImageBytes(
        bytes: ByteArray,
        result: MethodChannel.Result,
    ) {
        val replied = AtomicBoolean(false)
        fun replyOnce(value: String?) {
            if (replied.compareAndSet(false, true)) {
                runOnUiThread { result.success(value) }
            }
        }

        try {
            qrDecodeExecutor.execute {
                var bitmap: Bitmap? = null
                var scanner: BarcodeScanner? = null
                var handedOffToMlKit = false
                try {
                    bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    if (bitmap == null) {
                        replyOnce(null)
                        return@execute
                    }

                    // 1. Instant offline ZXing decode (handles PNG/JPEG & colored QR modules).
                    val zxingValue = try {
                        tryDecodeQrWithZxing(bitmap)
                    } catch (_: Throwable) {
                        null
                    }
                    if (!zxingValue.isNullOrBlank()) {
                        replyOnce(zxingValue)
                        return@execute
                    }

                    // 2. Fallback to Google Play Services ML Kit Barcode Scanning for
                    // angled photos, logos, or dense low-contrast QR exports.
                    val options = BarcodeScannerOptions.Builder()
                        .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
                        .build()
                    val mlScanner = BarcodeScanning.getClient(options)
                    scanner = mlScanner
                    val inputImage = InputImage.fromBitmap(bitmap, 0)
                    val bmpForMlKit = bitmap
                    handedOffToMlKit = true
                    mlScanner.process(inputImage)
                        .addOnSuccessListener { barcodes ->
                            val payload = barcodes
                                .firstOrNull { !it.rawValue.isNullOrBlank() }
                                ?.rawValue
                            try {
                                mlScanner.close()
                            } catch (_: Throwable) {
                            }
                            if (!bmpForMlKit.isRecycled) bmpForMlKit.recycle()
                            replyOnce(payload)
                        }
                        .addOnFailureListener {
                            try {
                                mlScanner.close()
                            } catch (_: Throwable) {
                            }
                            if (!bmpForMlKit.isRecycled) bmpForMlKit.recycle()
                            replyOnce(null)
                        }
                        .addOnCanceledListener {
                            try {
                                mlScanner.close()
                            } catch (_: Throwable) {
                            }
                            if (!bmpForMlKit.isRecycled) bmpForMlKit.recycle()
                            replyOnce(null)
                        }
                } catch (_: Throwable) {
                    try {
                        scanner?.close()
                    } catch (_: Throwable) {
                    }
                    handedOffToMlKit = false
                    replyOnce(null)
                } finally {
                    if (!handedOffToMlKit) {
                        bitmap?.let { if (!it.isRecycled) it.recycle() }
                    }
                }
            }
        } catch (_: Throwable) {
            replyOnce(null)
        }
    }

    private fun compressQrImageBytes(
        bytes: ByteArray,
        maxDimension: Int,
        quality: Int,
        result: MethodChannel.Result,
    ) {
        val replied = AtomicBoolean(false)
        fun replyOnce(value: ByteArray?) {
            if (replied.compareAndSet(false, true)) {
                runOnUiThread { result.success(value) }
            }
        }

        try {
            qrDecodeExecutor.execute {
                var decoded: Bitmap? = null
                var scaled: Bitmap? = null
                try {
                    decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    val src = decoded
                    if (src == null || src.width <= 0 || src.height <= 0) {
                        replyOnce(null)
                        return@execute
                    }
                    val targetMax = maxDimension.coerceIn(128, 1024)
                    val maxSide = maxOf(src.width, src.height)
                    val work = if (maxSide > targetMax) {
                        val scale = targetMax.toFloat() / maxSide.toFloat()
                        val dstW = (src.width * scale).toInt().coerceAtLeast(1)
                        val dstH = (src.height * scale).toInt().coerceAtLeast(1)
                        Bitmap.createScaledBitmap(src, dstW, dstH, true).also {
                            if (it !== src) scaled = it
                        }
                    } else {
                        src
                    }
                    val baos = ByteArrayOutputStream()
                    val ok = work.compress(
                        Bitmap.CompressFormat.JPEG,
                        quality.coerceIn(60, 95),
                        baos,
                    )
                    if (!ok) {
                        replyOnce(null)
                        return@execute
                    }
                    val jpegBytes = baos.toByteArray()
                    replyOnce(if (jpegBytes.isNotEmpty() && jpegBytes.size < bytes.size) jpegBytes else null)
                } catch (_: Throwable) {
                    replyOnce(null)
                } finally {
                    scaled?.let { if (!it.isRecycled) it.recycle() }
                    decoded?.let { if (!it.isRecycled) it.recycle() }
                }
            }
        } catch (_: Throwable) {
            replyOnce(null)
        }
    }

    private fun tryDecodeQrWithZxing(bitmap: Bitmap): String? {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= 0 || h <= 0) return null
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
        val source = RGBLuminanceSource(w, h, pixels)
        val hints = EnumMap<DecodeHintType, Any>(DecodeHintType::class.java).apply {
            put(DecodeHintType.TRY_HARDER, true)
            put(DecodeHintType.CHARACTER_SET, "UTF-8")
        }
        val reader = QRCodeReader()
        for (binarizer in listOf(HybridBinarizer(source), GlobalHistogramBinarizer(source))) {
            try {
                reader.reset()
                val decoded = reader.decode(BinaryBitmap(binarizer), hints)
                if (!decoded.text.isNullOrBlank()) {
                    return decoded.text
                }
            } catch (_: Exception) {
                // Try next binarizer or fall back to ML Kit.
            }
        }
        return null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQUEST_INSTALL_PACKAGES -> {
                pendingInstallPermResult?.success(canInstallPackages())
                pendingInstallPermResult = null
            }
            REQUEST_SAF_PICK_FILE -> {
                val callback = pendingSafPickResult
                pendingSafPickResult = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    callback?.success(null)
                    return
                }
                val uri = data.data!!
                ioExecutor.execute {
                    try {
                        val copied = copyPickedUriToCache(uri)
                        runOnUiThread { callback?.success(copied) }
                    } catch (e: Exception) {
                        runOnUiThread { callback?.error("SAF_PICK_ERROR", e.message, null) }
                    }
                }
            }
            REQUEST_SAF_SAVE_FILE -> {
                val callback = pendingSafSaveResult
                val sourcePath = pendingSafSaveSourcePath
                pendingSafSaveResult = null
                pendingSafSaveSourcePath = null
                if (resultCode != Activity.RESULT_OK || data?.data == null || sourcePath == null) {
                    callback?.success(null)
                    return
                }
                val uri = data.data!!
                ioExecutor.execute {
                    try {
                        val savedName = copyFileToSafUri(sourcePath, uri)
                        runOnUiThread { callback?.success(savedName) }
                    } catch (e: Exception) {
                        runOnUiThread { callback?.error("SAF_SAVE_ERROR", e.message, null) }
                    }
                }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_POST_NOTIFICATIONS) {
            pendingPostNotifResult?.success(hasPostNotificationPermission())
            pendingPostNotifResult = null
        }
    }

    private fun launchQrCodeScanner(result: MethodChannel.Result) {
        try {
            val options = GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
                .enableAutoZoom()
                .build()
            val scanner = GmsBarcodeScanning.getClient(this, options)
            scanner.startScan()
                .addOnSuccessListener { barcode ->
                    result.success(barcode.rawValue)
                }
                .addOnCanceledListener {
                    result.success(null)
                }
                .addOnFailureListener { e ->
                    result.error(
                        "QR_SCAN_ERROR",
                        e.message ?: "QR scanner unavailable on this device.",
                        null,
                    )
                }
        } catch (e: Exception) {
            result.error("QR_SCAN_ERROR", e.message, null)
        }
    }

    private fun acquireMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) return
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            val lock = wifi?.createMulticastLock("butterfly_lan_sync_discovery")
            lock?.setReferenceCounted(false)
            lock?.acquire()
            multicastLock = lock
        } catch (_: Exception) {
            // Ignore on emulators/devices without Wi-Fi service.
        }
    }

    private fun releaseMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
            multicastLock = null
        } catch (_: Exception) {
        }
    }

    companion object {
        private const val CONFIG_CHANNEL = "com.angyorg.butterfly/config"
        private const val STORAGE_CHANNEL = "com.angyorg.butterfly/storage"
        private const val UPDATER_CHANNEL = "com.angyorg.butterfly/updater"
        private const val SHARE_CHANNEL = "com.angyorg.butterfly/share"
        private const val NOTIFICATIONS_CHANNEL = "com.angyorg.butterfly/notifications"
        private const val WIDGETS_CHANNEL = "com.angyorg.butterfly/widgets"
        private const val AICORE_CHANNEL = "com.angyorg.butterfly/aicore"
        private const val LAN_SYNC_CHANNEL = "com.angyorg.butterfly/lan_sync"
        private const val HYPER_ISLAND_CHANNEL = "com.angyorg.butterfly/hyper_island"
        private const val REQUEST_INSTALL_PACKAGES = 4103
        private const val REQUEST_POST_NOTIFICATIONS = 4104
        private const val REQUEST_SAF_PICK_FILE = 4105
        private const val REQUEST_SAF_SAVE_FILE = 4106
        private const val AUTO_BACKUP_PREFS_NAME = "butterfly_auto_backup_prefs"
        private const val KEY_AUTO_BACKUP_URI_PREFIX = "uri_"
        private val AUTO_BACKUP_RELATIVE_PATH = "${Environment.DIRECTORY_DOWNLOADS}/Butterfly/"
        private val autoBackupLock = Any()
        private val ioExecutor = Executors.newCachedThreadPool()
    }
}
