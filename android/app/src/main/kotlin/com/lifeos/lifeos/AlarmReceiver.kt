package com.lifeos.lifeos

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Starts the ringing service when an alarm fires; restores alarms on boot. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            AlarmStore.ACTION_FIRE -> {
                val ringId = intent.getIntExtra(AlarmStore.EXTRA_RING_ID, -1)
                val entry = AlarmStore.find(context, ringId) ?: return
                AlarmService.start(context, entry)
                // Repeating alarms: book the next occurrence now, so they keep
                // ringing even if the app is never opened.
                val next = AlarmStore.nextTime(entry, System.currentTimeMillis() + 60_000)
                if (next != null) AlarmStore.schedule(context, ringId, next)
            }
            else -> AlarmStore.rescheduleAll(context)
        }
    }
}
