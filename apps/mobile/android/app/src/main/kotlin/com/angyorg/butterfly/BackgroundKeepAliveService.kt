// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.service.notification.NotificationListenerService
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Low-priority persistent foreground service that keeps the app process warm
 * in the background (especially on Xiaomi/HyperOS devices that aggressively
 * sleep background apps) so [TransactionNotificationListener] stays bound and
 * captures payment notifications reliably.
 */
class BackgroundKeepAliveService : Service() {

    private val wakeDateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent?) {
            WidgetDataStore.refreshIfStaleDate(context)
            NotificationCaptureBridge.requestRebindIfNeeded(context)
        }
    }
    private var wakeDateReceiverRegistered = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        try {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_USER_PRESENT)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_DATE_CHANGED)
                addAction(Intent.ACTION_TIME_CHANGED)
                addAction(Intent.ACTION_TIMEZONE_CHANGED)
            }
            ContextCompat.registerReceiver(
                this,
                wakeDateReceiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED
            )
            wakeDateReceiverRegistered = true
        } catch (e: Exception) {
            Log.w(TAG, "Unable to register wake/date widget refresh receiver", e)
        }
        WidgetDataStore.refreshIfStaleDate(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            isRunning = false
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        ensureKeepAliveChannel(this)
        val notification = buildKeepAliveNotification()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            isRunning = true
        } catch (e: Exception) {
            Log.e(TAG, "Unable to enter foreground keep-alive mode", e)
            isRunning = false
            stopSelf()
            return START_NOT_STICKY
        }

        // Proactively ask Android to rebind the NotificationListenerService if granted.
        try {
            NotificationListenerService.requestRebind(
                ComponentName(this, TransactionNotificationListener::class.java)
            )
        } catch (e: Exception) {
            Log.w(TAG, "Could not request listener rebind", e)
        }

        return START_STICKY
    }

    override fun onDestroy() {
        if (wakeDateReceiverRegistered) {
            try {
                unregisterReceiver(wakeDateReceiver)
            } catch (_: Exception) {
            }
            wakeDateReceiverRegistered = false
        }
        isRunning = false
        super.onDestroy()
    }

    private fun buildKeepAliveNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val appLabel = applicationInfo.loadLabel(packageManager)?.toString() ?: "Red Cracker"

        return NotificationCompat.Builder(this, NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID)
            .setContentTitle("$appLabel is active in background")
            .setContentText("Listening for payment notifications")
            .setSmallIcon(R.drawable.ic_stat_butterfly)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setContentIntent(contentIntent)
            .build()
    }

    companion object {
        private const val TAG = "ButterflyKeepAlive"
        private const val NOTIFICATION_ID = 7401
        private const val ACTION_STOP = "com.angyorg.butterfly.ACTION_STOP_KEEP_ALIVE"

        @Volatile
        var isRunning: Boolean = false
            private set

        fun ensureKeepAliveChannel(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID) != null) {
                return
            }
            val channel = NotificationChannel(
                NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID,
                "Background Notification Listener",
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                description = "Keeps payment notification capture active in the background."
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
            }
            manager.createNotificationChannel(channel)
        }

        fun start(context: Context): Boolean {
            return try {
                val intent = Intent(context, BackgroundKeepAliveService::class.java)
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start keep-alive service", e)
                false
            }
        }

        fun stop(context: Context) {
            isRunning = false
            try {
                context.stopService(Intent(context, BackgroundKeepAliveService::class.java))
            } catch (e: Exception) {
                Log.w(TAG, "Failed to stop keep-alive service", e)
            }
            try {
                context.getSystemService(NotificationManager::class.java)
                    ?.cancel(NOTIFICATION_ID)
            } catch (_: Exception) {
            }
        }
    }
}

/**
 * Restores [BackgroundKeepAliveService] after device reboot or app update when
 * the user has enabled Always-On Background Capture.
 */
class BootKeepAliveReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }

        if (NotificationCaptureBridge.isKeepAliveEnabled(context)) {
            BackgroundKeepAliveService.start(context)
        }
    }
}
