package com.lifeos.lifeos

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Keeps the alarm schedule sent from Dart and registers each entry with
 * AlarmManager.setAlarmClock. The schedule is stored so that repeating alarms
 * and reboots are handled without the Flutter app running.
 */
object AlarmStore {
    private const val PREFS = "lifeos_native_alarms"
    private const val KEY = "schedule"
    const val ACTION_FIRE = "com.lifeos.lifeos.ALARM_FIRE"
    const val EXTRA_RING_ID = "ringId"

    fun load(context: Context): JSONArray {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, null) ?: return JSONArray()
        return try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun save(context: Context, entries: JSONArray) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY, entries.toString()).apply()
    }

    fun find(context: Context, ringId: Int): JSONObject? {
        val entries = load(context)
        for (i in 0 until entries.length()) {
            val entry = entries.getJSONObject(i)
            if (entry.optInt("ringId") == ringId) return entry
        }
        return null
    }

    /** Replaces every scheduled alarm with [entries]. */
    fun setAll(context: Context, entries: JSONArray) {
        val old = load(context)
        for (i in 0 until old.length()) cancel(context, old.getJSONObject(i).optInt("ringId"))
        save(context, entries)
        rescheduleAll(context)
    }

    fun rescheduleAll(context: Context) {
        val entries = load(context)
        val now = System.currentTimeMillis()
        for (i in 0 until entries.length()) {
            val entry = entries.getJSONObject(i)
            val at = nextTime(entry, now) ?: continue
            schedule(context, entry.optInt("ringId"), at)
        }
    }

    /** The next ring strictly after [now], or null for a passed one-time alarm. */
    fun nextTime(entry: JSONObject, now: Long): Long? {
        val onceAt = entry.optLong("onceAt", 0)
        if (onceAt > 0) return if (onceAt > now) onceAt else null
        val hour = entry.optInt("hour")
        val minute = entry.optInt("minute")
        val weekday = entry.optInt("weekday", 0)
        for (offset in 0..7) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = now
            cal.add(Calendar.DAY_OF_YEAR, offset)
            cal.set(Calendar.HOUR_OF_DAY, hour)
            cal.set(Calendar.MINUTE, minute)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            if (cal.timeInMillis <= now) continue
            // Calendar: Sunday = 1. ISO: Monday = 1 ... Sunday = 7.
            val iso = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            if (weekday == 0 || weekday == iso) return cal.timeInMillis
        }
        return null
    }

    private fun fireIntent(context: Context, ringId: Int, flags: Int): PendingIntent? {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(ACTION_FIRE)
            .putExtra(EXTRA_RING_ID, ringId)
        return PendingIntent.getBroadcast(
            context, ringId, intent, flags or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun schedule(context: Context, ringId: Int, at: Long) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val operation = fireIntent(context, ringId, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            manager.canScheduleExactAlarms()
        if (canExact) {
            val show = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), operation)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
        }
    }

    private fun cancel(context: Context, ringId: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val operation = fireIntent(context, ringId, PendingIntent.FLAG_NO_CREATE) ?: return
        manager.cancel(operation)
        operation.cancel()
    }
}
