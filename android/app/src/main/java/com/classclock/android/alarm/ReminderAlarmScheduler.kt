package com.classclock.android.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.classclock.android.MainActivity
import android.os.Build
import com.classclock.android.data.ReminderEntity

class ReminderAlarmScheduler(private val context: Context) {
    private val manager = context.getSystemService(AlarmManager::class.java)
    fun canScheduleExact(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()

    fun scheduleAll(items: List<ReminderEntity>) = items.forEach(::schedule)

    fun schedule(item: ReminderEntity, snooze: Boolean = false) {
        val triggerAt = if (snooze) System.currentTimeMillis() + 10 * 60_000L else item.remindAtEpochMillis
        if (triggerAt <= System.currentTimeMillis()) return
        val intent = Intent(context, ClassReminderReceiver::class.java).apply {
            action = ACTION_CLASS_REMINDER
            putExtra(EXTRA_ID, item.id); putExtra(EXTRA_COURSE, item.courseCode)
            putExtra(EXTRA_TITLE, item.courseTitle); putExtra(EXTRA_VENUE, item.venue)
            putExtra(EXTRA_START, item.startsAtEpochMillis)
        }
        val pending = PendingIntent.getBroadcast(context, item.id.hashCode() + if (snooze) 1 else 0,
            intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (canScheduleExact()) {
            val showIntent = PendingIntent.getActivity(
                context, item.id.hashCode(),
                Intent(context, MainActivity::class.java).addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                ),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(triggerAt, showIntent), pending)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }

    fun cancel(item: ReminderEntity) {
        listOf(item.id.hashCode(), item.id.hashCode() + 1).forEach { requestCode ->
            val intent = Intent(context, ClassReminderReceiver::class.java).apply {
                action = ACTION_CLASS_REMINDER
                putExtra(EXTRA_ID, item.id)
            }
            val pending = PendingIntent.getBroadcast(
                context, requestCode, intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            ) ?: return@forEach
            manager.cancel(pending)
            pending.cancel()
        }
    }

    companion object {
        const val ACTION_CLASS_REMINDER = "com.classclock.android.CLASS_REMINDER"
        const val EXTRA_ID = "reminder_id"
        const val EXTRA_COURSE = "course_code"
        const val EXTRA_TITLE = "course_title"
        const val EXTRA_VENUE = "venue"
        const val EXTRA_START = "starts_at"
    }
}
