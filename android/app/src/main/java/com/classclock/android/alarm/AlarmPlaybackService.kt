package com.classclock.android.alarm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

class AlarmPlaybackService : Service() {
    private var player: MediaPlayer? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        val id = intent?.getStringExtra(ReminderAlarmScheduler.EXTRA_ID) ?: run {
            stopSelf()
            return START_NOT_STICKY
        }
        createChannel()
        val notification = buildNotification(intent, id)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceCompat.startForeground(
                this,
                id.hashCode(),
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED
            )
        } else {
            startForeground(id.hashCode(), notification)
        }
        startAlarmPlayback()
        return START_NOT_STICKY
    }

    private fun buildNotification(source: Intent, id: String) =
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(source.getStringExtra(ReminderAlarmScheduler.EXTRA_TITLE) ?: "Class starts soon")
            .setContentText("Your ${source.getStringExtra(ReminderAlarmScheduler.EXTRA_COURSE) ?: "class"} starts in 30 minutes.")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .addAction(0, "Snooze 10 min", actionPending(source, id, ReminderActionReceiver.ACTION_SNOOZE))
            .addAction(0, "Dismiss", actionPending(source, id, ReminderActionReceiver.ACTION_DISMISS))
            .build()

    private fun actionPending(source: Intent, id: String, action: String): PendingIntent {
        val intent = Intent(this, ReminderActionReceiver::class.java).apply {
            this.action = action
            putExtra(ReminderAlarmScheduler.EXTRA_ID, id)
            putExtra(ReminderAlarmScheduler.EXTRA_COURSE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_COURSE))
            putExtra(ReminderAlarmScheduler.EXTRA_TITLE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_TITLE))
            putExtra(ReminderAlarmScheduler.EXTRA_VENUE, source.getStringExtra(ReminderAlarmScheduler.EXTRA_VENUE))
            putExtra(ReminderAlarmScheduler.EXTRA_START, source.getLongExtra(ReminderAlarmScheduler.EXTRA_START, 0L))
        }
        val requestCode = id.hashCode() + if (action == ReminderActionReceiver.ACTION_SNOOZE) 1 else 2
        return PendingIntent.getBroadcast(
            this, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Active class alarms", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "An active alarm for an upcoming class."
                setSound(null, null)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 700, 350, 700, 350, 900)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            }
        )
    }

    private fun startAlarmPlayback() {
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) ?: return
        runCatching {
            MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                setWakeMode(this@AlarmPlaybackService, PowerManager.PARTIAL_WAKE_LOCK)
                isLooping = true
                setDataSource(this@AlarmPlaybackService, uri)
                prepare()
                start()
            }
        }.onSuccess { created ->
            player?.let { existing -> runCatching { existing.stop(); existing.release() } }
            player = created
        }
    }

    override fun onDestroy() {
        player?.let { existing -> runCatching { existing.stop(); existing.release() } }
        player = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val CHANNEL_ID = "class_clock_active_alarm"
        const val ACTION_STOP = "com.classclock.android.STOP_ALARM_PLAYBACK"
    }
}
