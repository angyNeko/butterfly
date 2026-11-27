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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes public shared-storage access to Dart over [CHANNEL].
 *
 * - Android 11+ (API 30+): "All files access" (MANAGE_EXTERNAL_STORAGE), granted by the user
 *   on a system Settings screen.
 * - Android 8-10 (API 26-29): the classic WRITE_EXTERNAL_STORAGE runtime permission
 *   (Android 10 additionally relies on requestLegacyExternalStorage in the manifest).
 */
class MainActivity : FlutterActivity() {
    private var pendingAccessResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_ALL_FILES_ACCESS) {
            // The Settings screen returns no meaningful result code; re-check the actual state.
            pendingAccessResult?.success(hasStorageAccess())
            pendingAccessResult = null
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
        private const val CHANNEL = "com.angyorg.butterfly/storage"
        private const val REQUEST_ALL_FILES_ACCESS = 4101
        private const val REQUEST_LEGACY_STORAGE = 4102
    }
}
