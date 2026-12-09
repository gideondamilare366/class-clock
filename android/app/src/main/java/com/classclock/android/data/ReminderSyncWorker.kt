package com.classclock.android.data

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.classclock.android.alarm.ReminderAlarmScheduler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class ReminderSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        runCatching {
            if (!ReminderPreferences(applicationContext).isEnabled()) return@withContext Result.success()
            val api = ClassClockApi(SecureSessionStore(applicationContext))
            if (api.currentSession() == null) return@withContext Result.success()
            val plans = api.loadEligibleTimetable()
            val dao = ReminderDatabase.get(applicationContext).reminders()
            val old = dao.all()
            val next = plans.map(AlarmPlan::toEntity)
            val nextIds = next.map { it.id }.toSet()
            val scheduler = ReminderAlarmScheduler(applicationContext)
            old.filter { it.id !in nextIds }.forEach(scheduler::cancel)
            dao.clear()
            dao.replaceAll(next)
            scheduler.scheduleAll(next)
            Result.success()
        }.getOrElse { Result.retry() }
    }
}
