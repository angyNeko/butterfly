package com.angyorg.butterfly

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Thread-safe bridge between [TransactionNotificationListener] and [MainActivity]
 * so notifications captured while the app is open are delivered immediately,
 * while background captures are persisted in `notif_inbox.jsonl`.
 */
object NotificationCaptureBridge {
    const val PREFS_NAME = "butterfly_notif_prefs"
    const val KEY_ENABLED_PACKAGES = "enabled_packages"
    const val KEY_MERGED_DEFAULTS_V2 = "merged_bnpl_defaults_v2"
    const val KEY_MERGED_DEFAULTS_V3 = "merged_sb_lazada_defaults_v3"
    const val KEY_KEEP_ALIVE_ENABLED = "keep_alive_enabled"
    const val KEEP_ALIVE_CHANNEL_ID = "butterfly_keep_alive"
    const val TEST_TRIGGER_CHANNEL_ID = "butterfly_test_trigger"
    const val TEST_TAG_PREFIX = "sim:"
    private const val INBOX_FILE_NAME = "notif_inbox.jsonl"

    private val fileLock = Any()

    @Volatile
    private var liveListener: ((String) -> Unit)? = null

    val defaultPackages: Set<String> = setOf(
        "com.google.android.apps.walletnfcrel", // Google Wallet
        "com.globe.gcash.android",              // GCash
        "com.paymaya",                          // Maya
        "com.securitybank.bbx",                 // Security Bank
        "com.lazada.android",                   // Lazada / LazPayLater
        "ph.atome.paylater",                    // Atome
        "com.wefund.luvit.app",                 // Luvit
        "ph.billeasev2.mobile",                 // BillEase
        "com.bpi.ng.mobilebanking",             // BPI
        "com.bdo.retail",                       // BDO Online
        "com.unionbankph.online",               // UnionBank
        "ph.seabank.seabank",                   // SeaBank PH
        "ph.com.gotyme",                        // GoTyme Bank
    )

    private val newlyAddedPackagesV2: Set<String> = setOf(
        "ph.atome.paylater",
        "com.wefund.luvit.app",
        "ph.billeasev2.mobile",
        "ph.com.gotyme",
    )

    private val newlyAddedPackagesV3: Set<String> = setOf(
        "com.securitybank.bbx",
        "com.lazada.android",
    )

    fun setLiveListener(listener: ((String) -> Unit)?) {
        liveListener = listener
    }

    fun getEnabledPackages(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val saved = prefs.getStringSet(KEY_ENABLED_PACKAGES, null) ?: return defaultPackages
        val needsV2 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V2, false)
        val needsV3 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V3, false)
        if (needsV2 || needsV3) {
            val merged = saved.toMutableSet().apply {
                if (needsV2) {
                    remove("com.gotyme.bank")
                    addAll(newlyAddedPackagesV2)
                }
                if (needsV3) {
                    addAll(newlyAddedPackagesV3)
                }
            }
            prefs.edit()
                .putStringSet(KEY_ENABLED_PACKAGES, merged)
                .putBoolean(KEY_MERGED_DEFAULTS_V2, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V3, true)
                .apply()
            return merged
        }
        return saved
    }

    fun setEnabledPackages(context: Context, packages: Set<String>) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putStringSet(KEY_ENABLED_PACKAGES, packages.toSet())
            .putBoolean(KEY_MERGED_DEFAULTS_V2, true)
            .putBoolean(KEY_MERGED_DEFAULTS_V3, true)
            .apply()
    }

    fun isKeepAliveEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_KEEP_ALIVE_ENABLED, false)
    }

    fun setKeepAliveEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_KEEP_ALIVE_ENABLED, enabled)
            .apply()
    }

    fun appendEvent(context: Context, jsonLine: String) {
        synchronized(fileLock) {
            try {
                val file = File(context.filesDir, INBOX_FILE_NAME)
                file.appendText("$jsonLine\n")
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "Failed to append notification event", e)
            }
        }
        liveListener?.invoke(jsonLine)
    }

    fun drainInbox(context: Context): List<String> {
        synchronized(fileLock) {
            val file = File(context.filesDir, INBOX_FILE_NAME)
            if (!file.exists()) return emptyList()
            return try {
                val lines = file.readLines().filter { it.isNotBlank() }
                file.writeText("")
                lines
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "Failed to drain notification inbox", e)
                emptyList()
            }
        }
    }

    fun clearInbox(context: Context) {
        synchronized(fileLock) {
            try {
                val file = File(context.filesDir, INBOX_FILE_NAME)
                if (file.exists()) file.writeText("")
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "Failed to clear notification inbox", e)
            }
        }
    }
}

/**
 * Listens for Android status-bar notifications from user-enabled financial apps
 * (plus the app's own real notification bar test trigger) and queues them for
 * parsing into Butterfly's Pending Inbox.
 */
class TransactionNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        super.onListenerConnected()
        Log.i(TAG, "NotificationListener connected")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        Log.w(TAG, "NotificationListener disconnected; requesting rebind")
        try {
            requestRebind(ComponentName(this, TransactionNotificationListener::class.java))
        } catch (e: Exception) {
            Log.w(TAG, "requestRebind failed", e)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val notification = sbn.notification ?: return

        // Ignore ongoing notifications (e.g. our own keep-alive notification, music players)
        // and Android group summaries (which duplicate individual notification alerts).
        if (sbn.isOngoing) return
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return

        val channelId = notification.channelId ?: ""
        if (channelId == NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID) return

        val isDebuggable =
            (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val isOwnTestTrigger =
            isDebuggable &&
                sbn.packageName == packageName &&
                channelId == NotificationCaptureBridge.TEST_TRIGGER_CHANNEL_ID

        val enabledPackages = NotificationCaptureBridge.getEnabledPackages(applicationContext)
        if (!isOwnTestTrigger && !enabledPackages.contains(sbn.packageName)) {
            return
        }

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()

        val combined = listOf(title, text, bigText, subText)
            .filter { it.isNotEmpty() }
            .joinToString(" ")
        if (combined.isBlank()) return

        if (!isOwnTestTrigger && isNoiseNotification(combined)) {
            return
        }

        // Only trust simulated package tag when the notification genuinely came from our own app.
        val effectivePackage = if (isOwnTestTrigger) {
            val tag = sbn.tag.orEmpty()
            if (tag.startsWith(NotificationCaptureBridge.TEST_TAG_PREFIX)) {
                tag.removePrefix(NotificationCaptureBridge.TEST_TAG_PREFIX)
                    .ifBlank { sbn.packageName }
            } else {
                sbn.packageName
            }
        } else {
            sbn.packageName
        }

        val payload = JSONObject().apply {
            put("packageName", effectivePackage)
            put("title", title)
            put("text", text)
            put("bigText", bigText)
            put("subText", subText)
            put("postTime", sbn.postTime)
            put("isTestTrigger", isOwnTestTrigger)
        }.toString()

        NotificationCaptureBridge.appendEvent(applicationContext, payload)
    }

    private fun isNoiseNotification(combinedText: String): Boolean {
        val lower = combinedText.lowercase()
        return NOISE_KEYWORDS.any { lower.contains(it) }
    }

    companion object {
        private const val TAG = "ButterflyNotif"
        private val NOISE_KEYWORDS = listOf(
            "one-time password",
            "one time password",
            "verification code",
            "security code",
            "auth code",
            "your otp",
            "otp is",
            "mpin",
            "do not share this code",
            "never share your otp",
            "login alert",
            "new sign-in",
            "new device login",
            "logged in on",
            "exclusive promo",
            "win up to",
            "claim your voucher",
            "rate your experience",
        )
    }
}
