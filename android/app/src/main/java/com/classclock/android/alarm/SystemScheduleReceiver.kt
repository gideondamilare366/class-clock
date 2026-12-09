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
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.util.concurrent.TimeUnit

class SystemScheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!com.classclock.android.data.ReminderPreferences(context).isEnabled()) return
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val dao = ReminderDatabase.get(context).reminders()
                val stored = dao.upcoming(System.currentTimeMillis())
                val scheduler = ReminderAlarmScheduler(context)
                val timeChanged = intent.action == "android.intent.action.TIME_SET" ||
                    intent.action == Intent.ACTION_TIMEZONE_CHANGED

                if (timeChanged) {
                    val zone = ZoneId.systemDefault()
                    val recalculated = stored.mapNotNull { old ->
                        runCatching {
                            val date = LocalDate.parse(old.localDate)
                            val time = LocalTime.parse(old.localStartTime)
                            val start = LocalDateTime.of(date, time).atZone(zone).toInstant()
                            val reminder = start.minusSeconds(30 * 60L)
                            old.copy(
                                id = "\${old.entryId}:\${start.toEpochMilli()}",
                                startsAtEpochMillis = start.toEpochMilli(),
                                remindAtEpochMillis = reminder.toEpochMilli(),
                                timeZone = zone.id
                            )
                        }.getOrNull()
                    }
                    stored.forEach(scheduler::cancel)
                    dao.clear()
                    dao.replaceAll(recalculated)
                    scheduler.scheduleAll(recalculated)
                } else {
                    scheduler.scheduleAll(stored)
                }

                val workManager = WorkManager.getInstance(context)
                val network = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                val periodic = PeriodicWorkRequestBuilder<ReminderSyncWorker>(12, TimeUnit.HOURS)
                    .setConstraints(network).build()
                workManager.enqueueUniquePeriodicWork(
                    "class-clock-timetable-sync", ExistingPeriodicWorkPolicy.KEEP, periodic
                )
                if (timeChanged || intent.action == "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED") {
                    val refresh = OneTimeWorkRequestBuilder<ReminderSyncWorker>().setConstraints(network).build()
                    workManager.enqueue(refresh)
                }
            } finally {
                pending.finish()
            }
        }
    }
}
