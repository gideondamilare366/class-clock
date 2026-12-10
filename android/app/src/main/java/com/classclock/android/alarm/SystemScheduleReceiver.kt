package com.classclock.android.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.classclock.android.data.ReminderDatabase
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId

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
                                id = "${old.entryId}:${start.toEpochMilli()}",
                                startsAtEpochMillis = start.toEpochMilli(),
                                remindAtEpochMillis = reminder.toEpochMilli(),
                                timeZone = zone.id
                            )
                        }.getOrNull()
                    }
                    try {
                        stored.forEach(scheduler::cancel)
                        dao.replaceAllAtomically(recalculated)
                        scheduler.scheduleAll(recalculated)
                    } catch (error: Throwable) {
                        val rollbackFailures = mutableListOf<Throwable>()
                        recalculated.forEach { item ->
                            runCatching { scheduler.cancel(item) }
                                .onFailure { rollbackFailures.add(it) }
                        }
                        runCatching { dao.replaceAllAtomically(stored) }
                            .onFailure { rollbackFailures.add(it) }
                        runCatching { scheduler.scheduleAll(stored) }
                            .onFailure { rollbackFailures.add(it) }
                        rollbackFailures.forEach(error::addSuppressed)
                        throw error
                    }
                } else {
                    scheduler.scheduleAll(stored)
                }


            } finally {
                pending.finish()
            }
        }
    }
}
