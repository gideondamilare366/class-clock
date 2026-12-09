package com.classclock.android

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import com.classclock.android.alarm.ReminderAlarmScheduler
import com.classclock.android.data.ClassClockApi
import com.classclock.android.data.ReminderDatabase
import com.classclock.android.data.ReminderSyncWorker
import com.classclock.android.data.SecureSessionStore
import com.classclock.android.data.toEntity
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

class MainActivity : ComponentActivity() {
    private lateinit var sessions: SecureSessionStore
    private lateinit var api: ClassClockApi

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sessions = SecureSessionStore(this)
        api = ClassClockApi(sessions)
        askForNotifications()
        setContent {
            MaterialTheme {
                var email by remember { mutableStateOf("") }
                var password by remember { mutableStateOf("") }
                var message by remember { mutableStateOf(
                    if (api.isConfigured()) "Sign in to sync your verified timetable." else "Build configuration is missing the Supabase URL or publishable key."
                ) }
                var busy by remember { mutableStateOf(false) }
                var exactAllowed by remember { mutableStateOf(ReminderAlarmScheduler(this).canScheduleExact()) }
                val scope = rememberCoroutineScope()
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    Column(
                        Modifier.fillMaxSize().padding(24.dp),
                        verticalArrangement = Arrangement.spacedBy(16.dp)
                    ) {
                        Text("Class Clock", style = MaterialTheme.typography.headlineLarge)
                        Text("Native class reminders", style = MaterialTheme.typography.titleMedium)
                        Text("Android stores your next 14 days of class reminders locally. Once synced, reminders do not need an internet connection to fire.")
                        OutlinedTextField(
                            value = email, onValueChange = { email = it },
                            label = { Text("Email address") }, modifier = Modifier.fillMaxWidth(),
                            singleLine = true
                        )
                        OutlinedTextField(
                            value = password, onValueChange = { password = it },
                            label = { Text("Password") }, modifier = Modifier.fillMaxWidth(),
                            singleLine = true
                        )
                        Button(
                            enabled = !busy && api.isConfigured() && email.isNotBlank() && password.isNotBlank(),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    busy = true
                                    message = runCatching {
                                        api.signIn(email, password)
                                        val plans = api.loadEligibleTimetable()
                                        val entities = plans.map { it.toEntity() }
                                        val dao = ReminderDatabase.get(this@MainActivity).reminders()
                                        val old = dao.all()
                                        val newIds = entities.map { it.id }.toSet()
                                        val scheduler = ReminderAlarmScheduler(this@MainActivity)
                                        old.filter { it.id !in newIds }.forEach(scheduler::cancel)
                                        dao.clear()
                                        dao.replaceAll(entities)
                                        scheduler.scheduleAll(entities)
                                        val periodic = PeriodicWorkRequestBuilder<ReminderSyncWorker>(12, TimeUnit.HOURS)
                                            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                                            .build()
                                        WorkManager.getInstance(this@MainActivity).enqueueUniquePeriodicWork(
                                            "class-clock-timetable-sync", ExistingPeriodicWorkPolicy.UPDATE, periodic
                                        )
                                        "Synced ${entities.size} class reminders for the next 14 days."
                                    }.getOrElse { "Could not sync: ${it.message ?: "Check your connection and try again."}" }
                                    exactAllowed = ReminderAlarmScheduler(this@MainActivity).canScheduleExact()
                                    busy = false
                                }
                            }
                        ) { Text(if (busy) "Syncing…" else "Sign in and sync timetable") }
                        Button(
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                                }
                            }
                        ) { Text("Enable precise alarms") }
                        Text(
                            if (exactAllowed) "Precise alarm access: enabled"
                            else "Precise alarm access: off. Android may delay reminders until this is enabled."
                        )
                        Button(
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    sessions.clear()
                                    val dao = ReminderDatabase.get(this@MainActivity).reminders()
                                    val old = dao.all()
                                    old.forEach(ReminderAlarmScheduler(this@MainActivity)::cancel)
                                    dao.clear()
                                    message = "Signed out. Local reminders and session data were cleared."
                                }
                            }
                        ) { Text("Sign out and clear local reminders") }
                        Text(message, style = MaterialTheme.typography.bodyMedium)
                        Text(
                            "Notifications must remain enabled. Android volume, Do Not Disturb and manufacturer battery controls still apply. A force-stopped app cannot restore alarms until it is opened again.",
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (::sessions.isInitialized) {
            val scheduler = ReminderAlarmScheduler(this)
            if (scheduler.canScheduleExact()) {
                kotlinx.coroutines.MainScope().launch {
                    ReminderDatabase.get(this@MainActivity).reminders()
                        .upcoming(System.currentTimeMillis()).also(scheduler::scheduleAll)
                }
            }
        }
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4102)
    }
}
