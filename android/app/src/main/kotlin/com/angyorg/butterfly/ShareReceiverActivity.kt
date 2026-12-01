// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.core.content.IntentCompat
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

/**
 * In-process handoff between [ShareReceiverActivity] and [MainActivity] so
 * cached image paths never cross an untrusted Intent boundary.
 */
object SharedImageHandoff {
    @Volatile
    private var pendingPath: String? = null

    fun set(path: String) {
        pendingPath = path
    }

    fun consume(): String? {
        val current = pendingPath
        pendingPath = null
        return current
    }
}

/**
 * Translucent trampoline Activity that receives Android `ACTION_SEND` image
 * shares, safely copies the shared content URI into private cache storage while
 * the sender's temporary read grant is active, and routes into [MainActivity]'s
 * own task via `FLAG_ACTIVITY_NEW_TASK`.
 *
 * Keeping the share filter on this dedicated trampoline prevents the Flutter
 * [MainActivity] from ever being embedded inside the sharing app's (e.g.
 * Gallery / Immich / Camera) Recents task.
 */
class ShareReceiverActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val cachedPath = handleShareIntent(intent)
        if (cachedPath != null) {
            SharedImageHandoff.set(cachedPath)
            val launchMain = Intent(this, MainActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
            }
            startActivity(launchMain)
        }

        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }

    private fun handleShareIntent(incomingIntent: Intent?): String? {
        if (incomingIntent == null || incomingIntent.action != Intent.ACTION_SEND) {
            return null
        }

        val sharedUri = extractSafeSharedImageUri(incomingIntent)
        if (sharedUri == null) {
            Log.w(TAG, "Ignored invalid or non-image ACTION_SEND intent")
            return null
        }

        return copySharedImageToCache(sharedUri)
    }

    private fun extractSafeSharedImageUri(incomingIntent: Intent): Uri? {
        val streamUri = try {
            IntentCompat.getParcelableExtra(incomingIntent, Intent.EXTRA_STREAM, Uri::class.java)
        } catch (e: Exception) {
            Log.w(TAG, "Malformed EXTRA_STREAM in ACTION_SEND intent", e)
            return null
        }

        val uri = streamUri ?: incomingIntent.clipData?.let { clip ->
            if (clip.itemCount > 0) clip.getItemAt(0).uri else null
        } ?: return null

        // Strictly allow only content:// URIs to prevent arbitrary file:// path traversal.
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) {
            Log.w(TAG, "Rejected shared URI with disallowed scheme: ${uri.scheme}")
            return null
        }

        val resolvedMime = contentResolver.getType(uri) ?: incomingIntent.type
        if (resolvedMime == null || !resolvedMime.startsWith("image/", ignoreCase = true)) {
            Log.w(TAG, "Rejected shared URI with non-image MIME type: $resolvedMime")
            return null
        }

        return uri
    }

    private fun copySharedImageToCache(uri: Uri): String? {
        val mime = contentResolver.getType(uri)
        val ext = MimeTypeMap.getSingleton()
            .getExtensionFromMimeType(mime)
            ?.takeIf { it.all { ch -> ch.isLetterOrDigit() } }
            ?: "jpg"
        val destFile = File(cacheDir, "shared_receipt_${UUID.randomUUID()}.$ext")

        return try {
            val input = contentResolver.openInputStream(uri) ?: return null
            var totalBytes = 0L
            input.use { inStream ->
                FileOutputStream(destFile).use { outStream ->
                    val buffer = ByteArray(16 * 1024)
                    while (true) {
                        val read = inStream.read(buffer)
                        if (read == -1) break
                        totalBytes += read
                        if (totalBytes > MAX_SHARED_IMAGE_BYTES) {
                            throw IllegalStateException("Shared image exceeds size limit")
                        }
                        outStream.write(buffer, 0, read)
                    }
                }
            }
            if (totalBytes <= 0L) {
                destFile.delete()
                return null
            }
            destFile.absolutePath
        } catch (e: Exception) {
            Log.w(TAG, "Failed to read shared image URI", e)
            destFile.delete()
            null
        }
    }

    companion object {
        private const val TAG = "ButterflyShare"
        private const val MAX_SHARED_IMAGE_BYTES = 25L * 1024L * 1024L
    }
}
