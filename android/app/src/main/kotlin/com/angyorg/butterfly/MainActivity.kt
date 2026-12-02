// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.atomic.AtomicInteger

/**
 * Exposes public shared-storage access over [STORAGE_CHANNEL], in-app APK
 * installation over [UPDATER_CHANNEL], Android Share image intake over
 * [SHARE_CHANNEL], and notification auto-capture + background keep-alive over
 * [NOTIFICATIONS_CHANNEL].
 */
class MainActivity : FlutterActivity() {
    private var pendingAccessResult: MethodChannel.Result? = null
    private var pendingInstallPermResult: MethodChannel.Result? = null
    private var pendingPostNotifResult: MethodChannel.Result? = null
    private var shareChannel: MethodChannel? = null
    private var notificationsChannel: MethodChannel? = null
    private var widgetsChannel: MethodChannel? = null
    private var isShareListenerReady: Boolean = false
    private var isWidgetListenerReady: Boolean = false
    private val testNotificationId = AtomicInteger(8500)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Keep the active intent updated on warm-start transitions.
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
        if (NotificationCaptureBridge.isKeepAliveEnabled(this) &&
            !BackgroundKeepAliveService.isRunning
        ) {
            BackgroundKeepAliveService.start(this)
        }
    }

    override fun onDestroy() {
        NotificationCaptureBridge.setLiveListener(null)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STORAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPublicDocumentsPath" -> result.success(
                        Environment.getExternalStoragePublicDirectory(
                            Environment.DIRECTORY_DOCUMENTS
                        ).absolutePath
                    )
                    "hasStorageAccess" -> result.success(hasStorageAccess())
                    "requestStorageAccess" -> requestStorageAccess(result)
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path != null) {
                            MediaScannerConnection.scanFile(this, arrayOf(path), null, null)
                        }
                        result.success(null)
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
                        else -> result.notImplemented()
                    }
                }
            }

        notificationsChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATIONS_CHANNEL)
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        when (call.method) {
                            "isNotificationAccessGranted" ->
                                result.success(isNotificationAccessGranted())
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
                            "drainInbox" ->
                                result.success(NotificationCaptureBridge.drainInbox(this))
                            "scanActiveNotifications" ->
                                result.success(
                                    NotificationCaptureBridge.scanActiveNotifications(this)
                                )
                            "clearInbox" -> {
                                NotificationCaptureBridge.clearInbox(this)
                                result.success(true)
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

        NotificationCaptureBridge.setLiveListener { jsonLine ->
            runOnUiThread {
                notificationsChannel?.invokeMethod("onNotificationCaptured", jsonLine)
            }
        }

        widgetsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGETS_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "updateWidgetSnapshot" -> {
                            val json = call.argument<String>("json").orEmpty()
                            if (json.isNotEmpty()) {
                                WidgetDataStore.saveSnapshot(this, json)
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
    }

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
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
            startActivity(intent)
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

    private fun hasStorageAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

    private fun requestStorageAccess(result: MethodChannel.Result) {
        if (hasStorageAccess()) {
            result.success(true)
            return
        }
        // Only one request can be in flight; settle any earlier one.
        pendingAccessResult?.success(hasStorageAccess())
        pendingAccessResult = result

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val appSpecific = Intent(
                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:$packageName")
            )
            try {
                startActivityForResult(appSpecific, REQUEST_ALL_FILES_ACCESS)
            } catch (_: ActivityNotFoundException) {
                // Some OEM ROMs lack the per-app screen; fall back to the global list.
                startActivityForResult(
                    Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION),
                    REQUEST_ALL_FILES_ACCESS
                )
            }
        } else {
            requestPermissions(
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                ),
                REQUEST_LEGACY_STORAGE
            )
        }
    }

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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_ALL_FILES_ACCESS) {
            // The Settings screen returns no meaningful result code; re-check the actual state.
            pendingAccessResult?.success(hasStorageAccess())
            pendingAccessResult = null
        } else if (requestCode == REQUEST_INSTALL_PACKAGES) {
            pendingInstallPermResult?.success(canInstallPackages())
            pendingInstallPermResult = null
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_LEGACY_STORAGE) {
            pendingAccessResult?.success(hasStorageAccess())
            pendingAccessResult = null
        } else if (requestCode == REQUEST_POST_NOTIFICATIONS) {
            pendingPostNotifResult?.success(hasPostNotificationPermission())
            pendingPostNotifResult = null
        }
    }

    companion object {
        private const val STORAGE_CHANNEL = "com.angyorg.butterfly/storage"
        private const val UPDATER_CHANNEL = "com.angyorg.butterfly/updater"
        private const val SHARE_CHANNEL = "com.angyorg.butterfly/share"
        private const val NOTIFICATIONS_CHANNEL = "com.angyorg.butterfly/notifications"
        private const val WIDGETS_CHANNEL = "com.angyorg.butterfly/widgets"
        private const val REQUEST_ALL_FILES_ACCESS = 4101
        private const val REQUEST_LEGACY_STORAGE = 4102
        private const val REQUEST_INSTALL_PACKAGES = 4103
        private const val REQUEST_POST_NOTIFICATIONS = 4104
    }
}
