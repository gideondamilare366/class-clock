package com.classclock.android.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import com.classclock.android.data.ReminderDatabase
import com.classclock.android.data.ReminderSyncWorker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

class SystemScheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val stored = ReminderDatabase.get(context).reminders().upcoming(System.currentTimeMillis())
                ReminderAlarmScheduler(context).scheduleAll(stored)
                val workManager = WorkManager.getInstance(context)
                val periodic = PeriodicWorkRequestBuilder<ReminderSyncWorker>(12, TimeUnit.HOURS)
                    .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build()
                workManager.enqueueUniquePeriodicWork("class-clock-timetable-sync", ExistingPeriodicWorkPolicy.KEEP, periodic)
                if (intent.action == Intent.ACTION_TIME_CHANGED ||
                    intent.action == Intent.ACTION_TIMEZONE_CHANGED ||
                    intent.action == "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED") {
                    val refresh = OneTimeWorkRequestBuilder<ReminderSyncWorker>()
                        .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build()
                    workManager.enqueue(refresh)
                }
            } finally { pending.finish() }
        }
    }
}
