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
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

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
    const val KEY_MERGED_DEFAULTS_V5 = "merged_ph_wallets_sms_v5"
    const val KEY_KEEP_ALIVE_ENABLED = "keep_alive_enabled"
    const val KEEP_ALIVE_CHANNEL_ID = "butterfly_keep_alive"
    const val TEST_TRIGGER_CHANNEL_ID = "butterfly_test_trigger"
    const val TEST_TAG_PREFIX = "sim:"
    private const val INBOX_FILE_NAME = "notif_inbox.jsonl"

    private val fileLock = Any()
    private val connectWaiters = CopyOnWriteArrayList<CountDownLatch>()
    private val recentAppendedKeys = object : LinkedHashMap<String, Boolean>(128, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Boolean>?): Boolean =
            size > 256
    }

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
        "com.samsung.android.messaging",        // Samsung Messages (Bank/Card SMS)
        "com.securitybank.bbx",                 // Security Bank
        "com.lazada.android",                   // Lazada / LazPayLater
        "com.shopee.ph",                        // Shopee / ShopeePay / SPayLater
        "com.grabtaxi.passenger",               // Grab / GrabPay
        "com.paypal.android.p2pmobile",         // PayPal
        "ph.atome.paylater",                    // Atome
        "com.wefund.luvit.app",                 // Luvit
        "ph.billeasev2.mobile",                 // BillEase
        "ph.homecredit.capp",                   // Home Credit
        "com.bpi.ng.mobilebanking",             // BPI
        "com.bdo.retail",                       // BDO Online
        "ph.bdo.retail",                        // BDO Digital
        "ph.com.bdo.pay",                       // BDO Pay
        "com.unionbankph.online",               // UnionBank
        "ph.seabank.seabank",                   // SeaBank / MariBank PH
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

    private val newlyAddedPackagesV5: Set<String> = setOf(
        "com.samsung.android.messaging",
        "com.securitybank.bbx",
        "ph.billeasev2.mobile",
        "ph.homecredit.capp",
        "ph.com.bdo.pay",
        "com.bdo.retail",
        "com.unionbankph.online",
        "com.lazada.android",
        "com.shopee.ph",
        "com.grabtaxi.passenger",
        "com.paypal.android.p2pmobile",
    )

    fun setLiveListener(listener: ((String) -> Unit)?) {
        liveListener = listener
    }

    fun isServiceBound(): Boolean = activeService != null

    fun setActiveService(service: TransactionNotificationListener) {
        activeService = service
        for (latch in connectWaiters) {
            latch.countDown()
        }
    }

    fun clearActiveService(service: TransactionNotificationListener) {
        if (activeService === service) {
            activeService = null
        }
    }

    fun requestRebindIfNeeded(context: Context) {
        if (activeService != null) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                NotificationListenerService.requestRebind(
                    ComponentName(context, TransactionNotificationListener::class.java)
                )
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "requestRebind failed", e)
            }
        }
    }

    /**
     * Actively scans notifications currently sitting in the Android status bar
     * through the bound [TransactionNotificationListener] without mutating
     * `notif_inbox.jsonl`. If the listener was unbound (e.g. after HyperOS
     * OneKeyClean or an OTA update), requests a rebind and waits up to
     * [rebindTimeoutMs] on a background thread before collecting payloads.
     */
    fun scanActiveNotificationsAsync(
        context: Context,
        rebindTimeoutMs: Long = 2500L,
        onComplete: (List<String>) -> Unit,
    ) {
        val current = activeService
        if (current != null) {
            onComplete(current.collectActiveNotificationPayloads())
            return
        }

        val appContext = context.applicationContext
        val latch = CountDownLatch(1)
        connectWaiters.add(latch)
        requestRebindIfNeeded(appContext)

        Thread({
            try {
                if (activeService == null) {
                    latch.await(rebindTimeoutMs, TimeUnit.MILLISECONDS)
                }
                val bound = activeService
                val payloads = bound?.collectActiveNotificationPayloads() ?: emptyList()
                onComplete(payloads)
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "scanActiveNotificationsAsync interrupted", e)
                onComplete(emptyList())
            } finally {
                connectWaiters.remove(latch)
            }
        }, "butterfly-notif-scan").apply {
            isDaemon = true
            start()
        }
    }

    fun getEnabledPackages(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val saved = prefs.getStringSet(KEY_ENABLED_PACKAGES, null) ?: return defaultPackages
        val needsV2 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V2, false)
        val needsV3 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V3, false)
        val needsV4 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V4, false)
        val needsV5 = !prefs.getBoolean(KEY_MERGED_DEFAULTS_V5, false)
        if (needsV2 || needsV3 || needsV4 || needsV5) {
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
                if (needsV5) {
                    addAll(newlyAddedPackagesV5)
                }
            }
            prefs.edit()
                .putStringSet(KEY_ENABLED_PACKAGES, merged)
                .putBoolean(KEY_MERGED_DEFAULTS_V2, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V3, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V4, true)
                .putBoolean(KEY_MERGED_DEFAULTS_V5, true)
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
            .putBoolean(KEY_MERGED_DEFAULTS_V5, true)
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

    fun appendEvent(context: Context, jsonLine: String): Boolean {
        val notifKey = try {
            JSONObject(jsonLine).optString("notificationKey", "")
        } catch (_: Exception) {
            ""
        }
        synchronized(fileLock) {
            if (notifKey.isNotEmpty() && recentAppendedKeys.containsKey(notifKey)) {
                return false
            }
            if (notifKey.isNotEmpty()) {
                recentAppendedKeys[notifKey] = true
            }
            try {
                val file = File(context.filesDir, INBOX_FILE_NAME)
                file.appendText("$jsonLine\n")
            } catch (e: Exception) {
                Log.w("ButterflyNotif", "Failed to append notification event", e)
            }
        }
        liveListener?.invoke(jsonLine)
        return true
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
        WidgetDataStore.refreshIfStaleDate(applicationContext)
        Log.i(TAG, "NotificationListener connected")
        // Catch up on financial notifications already sitting in the status bar
        // that arrived while the listener was unbound (e.g. HyperOS OneKeyClean,
        // LockScreenClean, reboot, or OTA update).
        val appContext = applicationContext
        Thread({
            try {
                val payloads = collectActiveNotificationPayloads()
                for (payload in payloads) {
                    NotificationCaptureBridge.appendEvent(appContext, payload)
                }
                if (payloads.isNotEmpty()) {
                    Log.i(TAG, "Caught up ${payloads.size} active notification(s) on listener connect")
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to catch up active notifications on connect", e)
            }
        }, "butterfly-notif-catchup").apply {
            isDaemon = true
            start()
        }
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
        WidgetDataStore.refreshIfStaleDate(applicationContext)
        if (sbn == null) return
        val payloads = extractPayloadsIfRelevant(sbn, allowTestTriggers = true)
        for (payload in payloads) {
            val appended = NotificationCaptureBridge.appendEvent(applicationContext, payload)
            if (appended) {
                HyperIslandManager.onBackgroundPaymentCaptured(applicationContext, payload)
            }
        }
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
            .flatMap { sbn ->
                extractPayloadsIfRelevant(sbn, allowTestTriggers = false)
            }
    }

    private fun extractPayloadsIfRelevant(
        sbn: StatusBarNotification,
        allowTestTriggers: Boolean,
    ): List<String> {
        val notification = sbn.notification ?: return emptyList()

        // Ignore ongoing notifications (e.g. our own keep-alive notification, music players)
        // and Android group summaries (which duplicate individual notification alerts).
        if (sbn.isOngoing) return emptyList()
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return emptyList()

        val channelId = notification.channelId ?: ""
        if (channelId == NotificationCaptureBridge.KEEP_ALIVE_CHANNEL_ID ||
            channelId == HyperIslandManager.CHANNEL_LIVE ||
            channelId == HyperIslandManager.CHANNEL_QUIET
        ) return emptyList()

        val isTestTrigger = isTrustedDevTestTrigger(sbn, channelId)
        if (isTestTrigger && !allowTestTriggers) return emptyList()

        val enabledPackages = NotificationCaptureBridge.getEnabledPackages(applicationContext)
        if (!isTestTrigger && !enabledPackages.contains(sbn.packageName)) {
            return emptyList()
        }

        val extras = notification.extras ?: return emptyList()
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

        val baseTitle = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim()
            .takeUnless { it.isNullOrEmpty() }
            ?: extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString()?.trim()
                .takeUnless { it.isNullOrEmpty() }
            ?: ""
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()
        val isSmsPackage = effectivePackage in NotificationCaptureBridge.smsPackages

        // 1. MessagingStyle (Google Messages, Samsung Messages, Xiaomi Messages):
        // Emit one payload per individual message so earlier unread payment SMS
        // in the same thread are never hidden by a newer promo/OTP message, and
        // key each message by its own timestamp so reused thread sbn.keys never
        // lock out future messages from that sender.
        val messagingEntries = extractMessagingStyleEntries(extras)
        if (messagingEntries.isNotEmpty()) {
            val results = mutableListOf<String>()
            messagingEntries.forEachIndexed { idx, entry ->
                val senderTitle = entry.sender.ifEmpty { baseTitle }
                if (isSmsPackage && !isFinancialSmsSender(senderTitle) && !isFinancialSmsSender(baseTitle)) {
                    return@forEachIndexed
                }
                val body = entry.text
                if (body.isBlank()) return@forEachIndexed
                val combined = listOf(senderTitle, body, subText)
                    .filter { it.isNotEmpty() }
                    .joinToString(" ")
                if (!isTestTrigger && !isRelevantFinancialNotification(combined)) {
                    return@forEachIndexed
                }
                val msgTime = if (entry.timeMillis > 0L) entry.timeMillis else sbn.postTime
                val instanceKey = "${sbn.key}#msg:$msgTime:$idx"
                results.add(
                    buildPayloadJson(
                        effectivePackage = effectivePackage,
                        title = senderTitle,
                        text = body,
                        bigText = body,
                        subText = subText,
                        postTime = msgTime,
                        isTestTrigger = isTestTrigger,
                        notificationKey = instanceKey,
                    )
                )
            }
            return results
        }

        // 2. InboxStyle (stacked bank / e-wallet notifications using EXTRA_TEXT_LINES):
        val inboxLines = extractInboxStyleLines(extras)
        if (inboxLines.size > 1) {
            val results = mutableListOf<String>()
            inboxLines.forEachIndexed { idx, line ->
                val senderCandidate = line.substringBefore(':').trim()
                if (isSmsPackage &&
                    !isFinancialSmsSender(baseTitle) &&
                    !isFinancialSmsSender(senderCandidate)
                ) {
                    return@forEachIndexed
                }
                val combined = listOf(baseTitle, line, subText)
                    .filter { it.isNotEmpty() }
                    .joinToString(" ")
                if (!isTestTrigger && !isRelevantFinancialNotification(combined)) {
                    return@forEachIndexed
                }
                val instanceKey = "${sbn.key}#line:$idx:${sbn.postTime}"
                results.add(
                    buildPayloadJson(
                        effectivePackage = effectivePackage,
                        title = if (isSmsPackage && !isFinancialSmsSender(baseTitle) && isFinancialSmsSender(senderCandidate)) {
                            senderCandidate
                        } else {
                            baseTitle
                        },
                        text = line,
                        bigText = line,
                        subText = subText,
                        postTime = sbn.postTime,
                        isTestTrigger = isTestTrigger,
                        notificationKey = instanceKey,
                    )
                )
            }
            if (results.isNotEmpty()) return results
        }

        // 3. Standard / BigTextStyle notification:
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
            .ifEmpty { inboxLines.firstOrNull().orEmpty() }

        if (isSmsPackage && !isFinancialSmsSender(baseTitle)) {
            return emptyList()
        }

        val combined = listOf(baseTitle, text, bigText, subText)
            .filter { it.isNotEmpty() }
            .joinToString(" ")
        if (combined.isBlank()) return emptyList()

        if (!isTestTrigger && !isRelevantFinancialNotification(combined)) {
            return emptyList()
        }

        // Include sbn.postTime in the instance key so apps that reuse a fixed
        // notification ID (e.g. Google Wallet, SMS threads, bank apps) do not
        // lock out future transactions while repeated scans of the exact same
        // status-bar notification still dedupe cleanly.
        val instanceKey = "${sbn.key}@${sbn.postTime}"
        return listOf(
            buildPayloadJson(
                effectivePackage = effectivePackage,
                title = baseTitle,
                text = text,
                bigText = bigText,
                subText = subText,
                postTime = sbn.postTime,
                isTestTrigger = isTestTrigger,
                notificationKey = instanceKey,
            )
        )
    }

    private fun buildPayloadJson(
        effectivePackage: String,
        title: String,
        text: String,
        bigText: String,
        subText: String,
        postTime: Long,
        isTestTrigger: Boolean,
        notificationKey: String,
    ): String = JSONObject().apply {
        put("packageName", effectivePackage)
        put("title", title)
        put("text", text)
        put("bigText", bigText)
        put("subText", subText)
        put("postTime", postTime)
        put("isTestTrigger", isTestTrigger)
        put("notificationKey", notificationKey)
    }.toString()

    private data class MessagingEntry(
        val sender: String,
        val text: String,
        val timeMillis: Long,
    )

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
    private fun extractMessagingStyleEntries(extras: Bundle): List<MessagingEntry> {
        val rawMessages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES, Bundle::class.java)
        } else {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        } ?: return emptyList()
        if (rawMessages.isEmpty()) return emptyList()

        val out = mutableListOf<MessagingEntry>()
        for (raw in rawMessages) {
            val bundle = raw as? Bundle ?: continue
            val text = bundle.getCharSequence("text")?.toString()?.trim().orEmpty()
            if (text.isEmpty()) continue
            var sender = ""
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val person = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    bundle.getParcelable("sender_person", android.app.Person::class.java)
                } else {
                    bundle.getParcelable("sender_person") as? android.app.Person
                }
                sender = person?.name?.toString()?.trim().orEmpty()
            }
            if (sender.isEmpty()) {
                sender = bundle.getCharSequence("sender")?.toString()?.trim().orEmpty()
            }
            val time = bundle.getLong("time", 0L)
            out.add(MessagingEntry(sender = sender, text = text, timeMillis = time))
        }
        return out
    }

    private fun extractInboxStyleLines(extras: Bundle): List<String> {
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES) ?: return emptyList()
        return lines.mapNotNull { it?.toString()?.trim()?.takeIf { s -> s.isNotEmpty() } }
    }

    private fun isFinancialSmsSender(senderTitle: String): Boolean {
        val normalized = senderTitle
            .lowercase()
            .replace(Regex("[^a-z0-9\\s]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (normalized.isEmpty()) return false
        if (FINANCIAL_SMS_SENDERS.any { sender ->
                normalized == sender ||
                    normalized.startsWith("$sender ") ||
                    normalized.endsWith(" $sender") ||
                    normalized.contains(" $sender ")
            }
        ) {
            return true
        }
        val compact = normalized.replace(" ", "")
        return FINANCIAL_SMS_COMPACT_TOKENS.any { token ->
            compact.contains(token)
        }
    }

    companion object {
        private const val TAG = "ButterflyNotif"

        /**
         * Returns `true` only when [combinedText] contains a positive monetary
         * amount and is not a login/security/OTP/promotional notification —
         * matching Dart's `NotificationParserV2.parse` gate so HyperIsland and
         * the inbox never fire for non-actionable notifications.
         */
        fun isRelevantFinancialNotification(combinedText: String): Boolean {
            if (combinedText.isBlank()) return false
            if (!hasPositiveAmount(combinedText)) return false
            return !isNoiseNotification(combinedText)
        }

        fun isNoiseNotification(combinedText: String): Boolean {
            val lower = combinedText.lowercase()
            if (HARD_NOISE_KEYWORDS.any { lower.contains(it) }) return true
            if (OTP_NOISE_KEYWORDS.any { lower.contains(it) }) {
                return !hasTransactionalDetails(combinedText)
            }
            if (PROMO_NOISE_KEYWORDS.any { lower.contains(it) } ||
                PROMO_WIN_WORD_REGEX.containsMatchIn(lower)
            ) {
                return !hasCompletedTransactionDetails(combinedText)
            }
            return false
        }

        fun hasPositiveAmount(text: String): Boolean {
            val leading = AMOUNT_REGEX.find(text)
            if (leading != null) {
                val parsed = leading.groupValues[2].replace(",", "").toDoubleOrNull()
                if (parsed != null && parsed > 0.0) return true
            }
            val trailing = TRAILING_CURRENCY_AMOUNT_REGEX.find(text)
            if (trailing != null) {
                val parsed = trailing.groupValues[1].replace(",", "").toDoubleOrNull()
                if (parsed != null && parsed > 0.0) return true
            }
            return false
        }

        private fun hasTransactionalDetails(text: String): Boolean {
            if (!hasPositiveAmount(text)) return false
            return TRANSACTIONAL_OTP_ACTION_REGEX.containsMatchIn(text)
        }

        private fun hasCompletedTransactionDetails(text: String): Boolean {
            if (!hasPositiveAmount(text)) return false
            return COMPLETED_TRANSACTION_REGEX.containsMatchIn(text)
        }

        internal val AMOUNT_REGEX = Regex(
            """(₱|\$|€|£|¥|₩|\b(?:(?:[Pp][Hh][Pp]|[Uu][Ss][Dd]|[Ee][Uu][Rr]|[Gg][Bb][Pp]|[Jj][Pp][Yy]|[Ss][Gg][Dd]|[Aa][Uu][Dd]|[Cc][Aa][Dd]|[Kk][Rr][Ww])\.?|US\$|S\$|A\$|C\$|P(?=\.?\s?[0-9])))\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\b"""
        )
        internal val TRAILING_CURRENCY_AMOUNT_REGEX = Regex(
            """\b([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(PHP|USD|EUR|GBP|JPY|SGD)\b""",
            RegexOption.IGNORE_CASE,
        )
        private val TRANSACTIONAL_OTP_ACTION_REGEX = Regex(
            """\b(?:sending|sent|transferring|transferred|transfer|paying|paid|payment|purchasing|purchase|withdrawing|withdrawal|charged|debited|spent|cash\s*in|cashing\s*in)\b""",
            RegexOption.IGNORE_CASE,
        )
        private val COMPLETED_TRANSACTION_REGEX = Regex(
            """\b(?:you\s+(?:have\s+)?(?:paid|spent|sent|received|transferred|purchased|withdrew|cashed\s+in)|(?:was|has\s+been)\s+(?:charged|debited|credited|deducted|refunded|reversed)|(?:payment|purchase|transfer|withdrawal|deposit|refund|reversal)\s+of\b|(?:debited|credited|refunded|reversed)\s+(?:from|to|with|for|on)\b|credited\s+back\b|refund\s+(?:from|for|to|credited|processed|received|successful)\b)""",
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
            "mynt",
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
            "bdo pay",
            "bdopay",
            "security bank",
            "securitybank",
            "secbank",
            "sbol",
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
            "shopee",
            "shopeepay",
            "spaylater",
            "grab",
            "grabpay",
            "paypal",
            "cimb",
            "cimb bank",
            "tonik",
            "landbank",
            "psbank",
            "aub",
        )
        // Unambiguous compact tokens matched without spaces (e.g. UnionBankPH,
        // SecurityBankPH, RCBCBankard, MetrobankCard, GCashAlert, MayaPH).
        private val FINANCIAL_SMS_COMPACT_TOKENS = setOf(
            "paymaya",
            "mayabank",
            "mayasavings",
            "mayawallet",
            "mayacredit",
            "mayacard",
            "mayablack",
            "mayaloan",
            "mayaph",
            "gcash",
            "bpialert",
            "bpicards",
            "bdoalert",
            "bdounibank",
            "bdoonline",
            "bdopay",
            "securitybank",
            "secbank",
            "unionbank",
            "seabank",
            "maribank",
            "gotyme",
            "atome",
            "luvit",
            "wefund",
            "billease",
            "lazada",
            "lazpaylater",
            "metrobank",
            "rcbc",
            "eastwest",
            "chinabank",
            "hsbc",
            "citibank",
            "homecredit",
            "shopeepay",
            "spaylater",
            "shopee",
            "grabpay",
            "paypal",
            "cimb",
            "tonik",
            "landbank",
            "psbank",
        )
        // Always noise regardless of amounts (auth/login alerts & failed payments).
        private val HARD_NOISE_KEYWORDS = listOf(
            "login alert",
            "login detected",
            "successful login",
            "account login",
            "app login",
            "recent login",
            "biometric login",
            "unrecognized login",
            "unauthorized login",
            "new sign-in",
            "sign-in alert",
            "sign in alert",
            "sign-in detected",
            "signed in",
            "new device login",
            "new device detected",
            "logged in",
            "password changed",
            "password reset",
            "pin changed",
            "mpin changed",
            "device linked",
            "device registered",
            "session expired",
            "declined",
            "insufficient balance",
            "insufficient funds",
            "payment failed",
            "transaction failed",
            "unable to process",
        )
        // Marketing/promo indicators — dropped UNLESS the notification also
        // contains a completed transaction phrase + amount (e.g. a real Maya
        // receipt that appends an "Earn up to 10% cashback" footer).
        private val PROMO_NOISE_KEYWORDS = listOf(
            "exclusive promo",
            "special promo",
            "promo code",
            "promo offer",
            "promo cashback",
            "cashback",
            "sure-win",
            "sure win",
            "scratch",
            "raffle",
            "limit up",
            "credit limit up to",
            "credit line up to",
            "0% interest",
            "being processed",
            "congrats",
            "congratulations",
            "get up to",
            "earn up to",
            "win up to",
            "save up to",
            "borrow up to",
            "loan up to",
            "unlock up to",
            "enjoy up to",
            "up to ₱",
            "up to php",
            "up to p ",
            "% off",
            "off your",
            "peso off",
            "pesos off",
            "discount code",
            "get discount",
            "enjoy discount",
            "free voucher",
            "claim your voucher",
            "claim now",
            "redeem now",
            "apply now",
            "shop now",
            "tap to claim",
            "tap to join",
            "limited time",
            "special offer",
            "exclusive offer",
            "flash sale",
            "payday sale",
            "freebie",
            "free delivery",
            "treat yourself",
            "don't miss",
            "rate your experience",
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
