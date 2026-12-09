package com.classclock.android.alarm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.classclock.android.MainActivity

class ClassReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ReminderAlarmScheduler.ACTION_CLASS_REMINDER) return
        val id = intent.getStringExtra(ReminderAlarmScheduler.EXTRA_ID) ?: return
        val code = intent.getStringExtra(ReminderAlarmScheduler.EXTRA_COURSE) ?: "Class"
        val title = intent.getStringExtra(ReminderAlarmScheduler.EXTRA_TITLE) ?: "Starts in 30 minutes"
        val venue = intent.getStringExtra(ReminderAlarmScheduler.EXTRA_VENUE)
        if (ReminderAlarmScheduler(context).canScheduleExact()) {
            val playback = Intent(context, AlarmPlaybackService::class.java).apply { putExtras(intent) }
            try {
                ContextCompat.startForegroundService(context, playback)
                return
            } catch (_: Exception) {
                // Fall back to a normal alarm notification if Android rejects playback startup.
            }
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        ensureChannel(manager)
        val open = PendingIntent.getActivity(context, id.hashCode(),
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val snooze = actionPending(context, id, ReminderActionReceiver.ACTION_SNOOZE, intent)
        val dismiss = actionPending(context, id, ReminderActionReceiver.ACTION_DISMISS, intent)
        val body = buildString {
            append("Your $code class starts in 30 minutes.")
            if (!venue.isNullOrBlank()) append(" Venue: $venue")
        }
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title).setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true).setContentIntent(open)
            .addAction(0, "Snooze 10 min", snooze).addAction(0, "Dismiss", dismiss)
            .build()
        manager.notify(id.hashCode(), notification)
    }

    private fun actionPending(context: Context, id: String, action: String, source: Intent): PendingIntent {
        val intent = Intent(context, ReminderActionReceiver::class.java).apply {
            this.action = action
            putExtra(ReminderAlarmScheduler.EXTRA_ID, id)
            putExtra(ReminderAlarmScheduler.EXTRA_COURSE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_COURSE))
            putExtra(ReminderAlarmScheduler.EXTRA_TITLE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_TITLE))
            putExtra(ReminderAlarmScheduler.EXTRA_VENUE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_VENUE))
            putExtra(ReminderAlarmScheduler.EXTRA_START, source.getLongExtra(ReminderAlarmScheduler.EXTRA_START, 0L))
        }
        val code = id.hashCode() + if (action == ReminderActionReceiver.ACTION_SNOOZE) 1 else 2
        return PendingIntent.getBroadcast(context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun ensureChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || manager.getNotificationChannel(CHANNEL_ID) != null) return
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, "Class reminders",
            NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Time-sensitive class reminders."
            setSound(sound, attrs)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 700, 350, 700, 350, 900)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        })
    }

    companion object { const val CHANNEL_ID = "class_clock_class_alarms" }
}
