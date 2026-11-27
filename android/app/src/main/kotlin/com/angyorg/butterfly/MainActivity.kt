package com.angyorg.butterfly

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Exposes public shared-storage access over [STORAGE_CHANNEL] and in-app APK
 * installation over [UPDATER_CHANNEL].
 *
 * - Android 11+ (API 30+): "All files access" (MANAGE_EXTERNAL_STORAGE), granted by the user
 *   on a system Settings screen.
 * - Android 8-10 (API 26-29): the classic WRITE_EXTERNAL_STORAGE runtime permission
 *   (Android 10 additionally relies on requestLegacyExternalStorage in the manifest).
 */
class MainActivity : FlutterActivity() {
    private var pendingAccessResult: MethodChannel.Result? = null
    private var pendingInstallPermResult: MethodChannel.Result? = null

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
        }
    }

    companion object {
        private const val STORAGE_CHANNEL = "com.angyorg.butterfly/storage"
        private const val UPDATER_CHANNEL = "com.angyorg.butterfly/updater"
        private const val REQUEST_ALL_FILES_ACCESS = 4101
        private const val REQUEST_LEGACY_STORAGE = 4102
        private const val REQUEST_INSTALL_PACKAGES = 4103
    }
}
