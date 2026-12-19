package com.angyorg.butterfly

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles one-tap Dismiss / Hide actions directly from HyperIsland capsules
 * without forcing the app into the foreground.
 */
class HyperIslandActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent == null) return
        val notifId = intent.getIntExtra(HyperIslandManager.EXTRA_DISMISS_NOTIF_ID, -1)
        val markUnpinned = intent.getBooleanExtra(
            HyperIslandManager.EXTRA_MARK_SPEND_UNPINNED,
            false,
        )
        if (markUnpinned) {
            HyperIslandManager.markDailySpendUnpinnedToday(context)
        }
        if (notifId > 0) {
            HyperIslandManager.cancelNotification(context, notifId)
        }
    }
}
