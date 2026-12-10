package com.classclock.android.alarm

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.classclock.android.data.ReminderDatabase
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class ReminderActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(ReminderAlarmScheduler.EXTRA_ID) ?: return
        context.getSystemService(NotificationManager::class.java).cancel(id.hashCode())
        context.stopService(Intent(context, AlarmPlaybackService::class.java))
        if (intent.action != ACTION_SNOOZE) return
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val item = ReminderDatabase.get(context).reminders().all().firstOrNull { it.id == id }
                    ?: return@launch
                ReminderAlarmScheduler(context).schedule(item, snooze = true)
            } finally { pending.finish() }
        }
    }
    companion object {
        const val ACTION_SNOOZE = "com.classclock.android.SNOOZE"
        const val ACTION_DISMISS = "com.classclock.android.DISMISS"
    }
}
