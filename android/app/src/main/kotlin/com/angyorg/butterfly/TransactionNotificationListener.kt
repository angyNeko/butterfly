// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

package com.angyorg.butterfly

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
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
    const val KEY_MERGED_DEFAULTS_V4 = "merged_bank_sms_defaults_v4"
    const val KEY_KEEP_ALIVE_ENABLED = "keep_alive_enabled"
    const val KEEP_ALIVE_CHANNEL_ID = "butterfly_keep_alive"
    const val TEST_TRIGGER_CHANNEL_ID = "butterfly_test_trigger"
    const val TEST_TAG_PREFIX = "sim:"
    private const val INBOX_FILE_NAME = "notif_inbox.jsonl"

    private val fileLock = Any()

    @Volatile
    private var liveListener: ((String) -> Unit)? = null

    @Volatile
    private var activeService: TransactionNotificationListener? = null

    val smsPackages: Set<String> = setOf(
        "com.google.android.apps.messaging",    // Google Messages (Bank/Card SMS only)
        "com.android.mms",                      // System / Xiaomi Messages (Bank/Card SMS only)
        "com.samsung.android.messaging",        // Samsung Messages (Bank/Card SMS only)
    )

    val defaultPackages: Set<String> = setOf(
        "com.google.android.apps.walletnfcrel", // Google Wallet
        "com.globe.gcash.android",              // GCash
        "com.paymaya",                          // Maya
        "com.google.android.apps.messaging",    // Google Messages (Bank/Card SMS)
        "com.android.mms",                      // System SMS (Bank/Card SMS)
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

    private val newlyAddedPackagesV4: Set<String> = setOf(
        "com.google.android.apps.messaging",
        "com.android.mms",
    )

    fun setLiveListener(listener: ((String) -> Unit)?) {
        liveListener = listener
    }

    fun setActiveService(service: TransactionNotificationListener) {
        activeService = service
    }

    fun clearActiveService(service: TransactionNotificationListener) {
        if (activeService === service) {
            activeService = null
        }
    }

    /**
     * Actively scans notifications currently sitting in the Android status bar
     * through the bound [TransactionNotificationListener] without mutating
     * `notif_inbox.jsonl`. If the service is currently unbound, requests a
     * system rebind and returns an empty list.
     */
    fun scanActiveNotifications(context: Context): List<String> {
        val service = activeService
        if (service == null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                try {
                    NotificationListenerService.requestRebind(
                        ComponentName(context, TransactionNotificationListener::class.java)
                    )
                } catch (e: Exception) {
                    Log.w("ButterflyNotif", "requestRebind during scan failed", e)
                }
            }
            return emptyList()
        }
        return service.collectActiveNotificationPayloads()
    }

    fun getEnabledPackages(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val saved = prefs.getStringSet(KEY_ENABLED_PACKAGES, null) ?: return defaultPackages
        val needsV2 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V2, false)
        val needsV3 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V3, false)
        val needsV4 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V4, false)
        if (needsV2 || needsV3 || needsV4) {
            val merged = saved.toMutableSet().apply {
                if (needsV2) {
                    remove("com.gotyme.bank")
                    addAll(newlyAddedPackagesV2)
                }
                if (needsV3) {
                    addAll(newlyAddedPackagesV3)
                }
                if (needsV4) {
                    addAll(newlyAddedPackagesV4)
                }
            }
            prefs.edit()
                .putStringSet(KEY_ENABLED_PACKAGES, merged)
                .putBoolean(KEY_MERGED_DEFAULTS_V2, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V3, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V4, true)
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
            .putBoolean(KEY_MERGED_DEFAULTS_V4, true)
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
 * (plus verified financial bank/wallet SMS alerts and debug-only test triggers)
 * and queues them for parsing into Butterfly's Pending Inbox.
 */
class TransactionNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        super.onListenerConnected()
        NotificationCaptureBridge.setActiveService(this)
        Log.i(TAG, "NotificationListener connected")
    }

    override fun onListenerDisconnected() {
        NotificationCaptureBridge.clearActiveService(this)
        super.onListenerDisconnected()
        Log.w(TAG, "NotificationListener disconnected; requesting rebind")
        try {
            requestRebind(ComponentName(this, TransactionNotificationListener::class.java))
        } catch (e: Exception) {
            Log.w(TAG, "requestRebind failed", e)
        }
    }

    override fun onDestroy() {
        NotificationCaptureBridge.clearActiveService(this)
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val payload = extractPayloadIfRelevant(sbn, allowTestTriggers = true) ?: return
        NotificationCaptureBridge.appendEvent(applicationContext, payload)
    }

    /**
     * Collects relevant financial notification payloads currently present in
     * the Android status bar, ordered oldest-first so cross-package dedupe
     * behaves deterministically. Excludes simulated dev test triggers.
     */
    fun collectActiveNotificationPayloads(): List<String> {
        val active = try {
            activeNotifications
        } catch (e: Exception) {
            Log.w(TAG, "Failed to read activeNotifications", e)
            return emptyList()
        } ?: return emptyList()

        return active
            .sortedBy { it.postTime }
            .mapNotNull { sbn ->
                extractPayloadIfRelevant(sbn, allowTestTriggers = false)
            }
    }

    private fun extractPayloadIfRelevant(
        sbn: StatusBarNotification,
        allowTestTriggers: Boolean,
    ): String? {
        val notification = sbn.notification ?: return null

        // Ignore ongoing notifications (e.g. our own keep-alive notification, music players)
        // and Android group summaries (which duplicate individual notification alerts).
        if (sbn.isOngoing) return null
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return null

        val channelId = notification.channelId ?: ""
        if (channelId == NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID) return null

        val isTestTrigger = isTrustedDevTestTrigger(sbn, channelId)
        if (isTestTrigger && !allowTestTriggers) return null

        val enabledPackages = NotificationCaptureBridge.getEnabledPackages(applicationContext)
        if (!isTestTrigger && !enabledPackages.contains(sbn.packageName)) {
            return null
        }

        val extras = notification.extras ?: return null
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim()
            .takeUnless { it.isNullOrEmpty() }
            ?: extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString()?.trim()
                .takeUnless { it.isNullOrEmpty() }
            ?: extractLatestMessagingStyleSender(extras)
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        var bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()

        // Google Messages & Android MessagingStyle SMS notifications store the
        // full untruncated message inside EXTRA_MESSAGES even when EXTRA_TEXT
        // is ellipsized on the lock screen / shade.
        val latestMessagingText = extractLatestMessagingStyleText(extras)
        if (latestMessagingText.length > bigText.length) {
            bigText = latestMessagingText
        }

        // Strict privacy gate for SMS apps: ONLY forward notifications whose
        // sender title matches a known bank, e-wallet, or BNPL sender ID so
        // personal conversations are never captured or written to disk.
        val effectivePackage = if (isTestTrigger) {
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

        if (effectivePackage in NotificationCaptureBridge.smsPackages &&
            !isFinancialSmsSender(title)
        ) {
            return null
        }

        val combined = listOf(title, text, bigText, subText)
            .filter { it.isNotEmpty() }
            .joinToString(" ")
        if (combined.isBlank()) return null

        if (!isTestTrigger && isNoiseNotification(combined)) {
            return null
        }

        return JSONObject().apply {
            put("packageName", effectivePackage)
            put("title", title)
            put("text", text)
            put("bigText", bigText)
            put("subText", subText)
            put("postTime", sbn.postTime)
            put("isTestTrigger", isTestTrigger)
            put("notificationKey", sbn.key)
        }.toString()
    }

    /**
     * Accepts simulated test triggers posted by either this debug app itself
     * or a locally sideloaded debuggable companion `.dev` build
     * (`com.angyorg.butterfly.dev`) on the dedicated test channel with a `sim:`
     * tag, so developers can test the release build end-to-end safely.
     */
    private fun isTrustedDevTestTrigger(
        sbn: StatusBarNotification,
        channelId: String,
    ): Boolean {
        if (channelId != NotificationCaptureBridge.TEST_TRIGGER_CHANNEL_ID) return false
        val tag = sbn.tag.orEmpty()
        if (!tag.startsWith(NotificationCaptureBridge.TEST_TAG_PREFIX)) return false

        val senderPkg = sbn.packageName
        val isSelf = senderPkg == packageName
        val isCompanionDev = senderPkg == "$packageName.dev"
        if (!isSelf && !isCompanionDev) return false

        return try {
            val senderInfo = packageManager.getApplicationInfo(senderPkg, 0)
            (senderInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun extractLatestMessagingStyleText(extras: Bundle): String {
        val rawMessages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES, Bundle::class.java)
        } else {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        } ?: return ""
        if (rawMessages.isEmpty()) return ""
        val last = rawMessages.lastOrNull() as? Bundle ?: return ""
        return last.getCharSequence("text")?.toString()?.trim().orEmpty()
    }

    @Suppress("DEPRECATION")
    private fun extractLatestMessagingStyleSender(extras: Bundle): String {
        val rawMessages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES, Bundle::class.java)
        } else {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        } ?: return ""
        if (rawMessages.isEmpty()) return ""
        val last = rawMessages.lastOrNull() as? Bundle ?: return ""
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val person = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                last.getParcelable("sender_person", android.app.Person::class.java)
            } else {
                last.getParcelable("sender_person") as? android.app.Person
            }
            val personName = person?.name?.toString()?.trim().orEmpty()
            if (personName.isNotEmpty()) return personName
        }
        return last.getCharSequence("sender")?.toString()?.trim().orEmpty()
    }

    private fun isFinancialSmsSender(senderTitle: String): Boolean {
        val normalized = senderTitle
            .lowercase()
            .replace(Regex("[^a-z0-9\\s]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (normalized.isEmpty()) return false
        return FINANCIAL_SMS_SENDERS.any { sender ->
            normalized == sender ||
                normalized.startsWith("$sender ") ||
                normalized.endsWith(" $sender") ||
                normalized.contains(" $sender ")
        }
    }

    private fun isNoiseNotification(combinedText: String): Boolean {
        val lower = combinedText.lowercase()
        if (HARD_NOISE_KEYWORDS.any { lower.contains(it) }) return true
        if (PROMO_WIN_WORD_REGEX.containsMatchIn(lower)) return true
        if (OTP_NOISE_KEYWORDS.any { lower.contains(it) }) {
            return !hasTransactionalDetails(combinedText)
        }
        return false
    }

    private fun hasTransactionalDetails(text: String): Boolean {
        val hasAmount = AMOUNT_REGEX.containsMatchIn(text) ||
            TRAILING_CURRENCY_AMOUNT_REGEX.containsMatchIn(text)
        if (!hasAmount) return false
        return TRANSACTIONAL_OTP_ACTION_REGEX.containsMatchIn(text)
    }

    companion object {
        private const val TAG = "ButterflyNotif"
        private val AMOUNT_REGEX = Regex(
            """(₱|\$|€|£|¥|₩|\b(?:PHP|Php|php|USD|Usd|usd|EUR|Eur|eur|GBP|Gbp|gbp|JPY|Jpy|jpy|SGD|Sgd|sgd|AUD|Aud|aud|CAD|Cad|cad|KRW|Krw|krw|US\$|S\$|A\$|C\$|P(?=\s?[0-9])))\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\b"""
        )
        private val TRAILING_CURRENCY_AMOUNT_REGEX = Regex(
            """\b([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(PHP|USD|EUR|GBP|JPY|SGD)\b""",
            RegexOption.IGNORE_CASE,
        )
        private val TRANSACTIONAL_OTP_ACTION_REGEX = Regex(
            """\b(?:sending|sent|transferring|transferred|transfer|paying|paid|payment|purchasing|purchase|withdrawing|withdrawal|charged|debited|spent|cash\s*in|cashing\s*in)\b""",
            RegexOption.IGNORE_CASE,
        )
        private val PROMO_WIN_WORD_REGEX = Regex(
            """\bwin\b""",
            RegexOption.IGNORE_CASE,
        )
        private val FINANCIAL_SMS_SENDERS = setOf(
            "maya",
            "paymaya",
            "maya bank",
            "mayabank",
            "maya savings",
            "mayasavings",
            "maya wallet",
            "mayawallet",
            "mayacredit",
            "maya credit",
            "maya card",
            "mayacard",
            "maya black",
            "mayablack",
            "maya loan",
            "mayaloan",
            "gcash",
            "bpi",
            "bpi alert",
            "bpialert",
            "bpi cards",
            "bpicards",
            "bdo",
            "bdo alert",
            "bdoalert",
            "bdo unibank",
            "bdounibank",
            "bdo online",
            "bdoonline",
            "security bank",
            "securitybank",
            "secbank",
            "unionbank",
            "union bank",
            "ubp",
            "seabank",
            "seabank ph",
            "seabankph",
            "maribank",
            "gotyme",
            "gotyme bank",
            "gotymebank",
            "atome",
            "luvit",
            "wefund",
            "billease",
            "lazada",
            "lazpaylater",
            "metrobank",
            "rcbc",
            "eastwest",
            "eastwest bank",
            "eastwestbank",
            "pnb",
            "chinabank",
            "hsbc",
            "citibank",
            "home credit",
            "homecredit",
            "shopeepay",
            "spaylater",
            "grabpay",
        )
        private val HARD_NOISE_KEYWORDS = listOf(
            "login alert",
            "new sign-in",
            "new device login",
            "logged in on",
            "exclusive promo",
            "promo cashback",
            "cashback",
            "sure-win",
            "sure win",
            "scratch",
            "raffle",
            "limit up",
            "0% interest",
            "being processed",
            "congrats",
            "congratulations",
            "get up to",
            "earn up to",
            "win up to",
            "claim your voucher",
            "rate your experience",
            "declined",
            "insufficient balance",
            "insufficient funds",
            "payment failed",
            "transaction failed",
        )
        private val OTP_NOISE_KEYWORDS = listOf(
            "one-time password",
            "one time password",
            "one-time pin",
            "one time pin",
            "verification code",
            "security code",
            "auth code",
            "your otp",
            "otp is",
            "mpin",
            "do not share this code",
            "never share your otp",
            "never share this otp",
        )
    }
}
