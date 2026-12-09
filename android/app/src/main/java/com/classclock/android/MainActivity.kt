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
import androidx.lifecycle.lifecycleScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import com.classclock.android.alarm.ReminderAlarmScheduler
import com.classclock.android.data.ClassClockApi
import com.classclock.android.data.ReminderDatabase
import com.classclock.android.data.ReminderPreferences
import com.classclock.android.data.ReminderSyncWorker
import com.classclock.android.data.SecureSessionStore
import com.classclock.android.data.toEntity
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

class MainActivity : ComponentActivity() {
    private val exactAlarmAccess = mutableStateOf(false)
    private lateinit var sessions: SecureSessionStore
    private lateinit var api: ClassClockApi
    private lateinit var preferences: ReminderPreferences

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sessions = SecureSessionStore(this)
        api = ClassClockApi(sessions)
        preferences = ReminderPreferences(this)
        exactAlarmAccess.value = ReminderAlarmScheduler(this).canScheduleExact()
        setContent {
            MaterialTheme {
                var email by remember { mutableStateOf("") }
                var password by remember { mutableStateOf("") }
                var signedIn by remember { mutableStateOf(sessions.read() != null) }
                var remindersEnabled by remember { mutableStateOf(preferences.isEnabled()) }
                var message by remember { mutableStateOf(
                    if (api.isConfigured()) "Sign in first. Enabling reminders is a separate, explicit action."
                    else "Build configuration needs the Supabase URL, publishable key and provisioned FUADSI institution ID."
                ) }
                var busy by remember { mutableStateOf(false) }
                val scope = rememberCoroutineScope()
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    Column(
                        Modifier.fillMaxSize().padding(24.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        Text("Class Clock", style = MaterialTheme.typography.headlineLarge)
                        Text("Native class reminders", style = MaterialTheme.typography.titleMedium)
                        Text("After you enable reminders, Android stores the next 14 days locally and can alert you without an internet connection.")
                        OutlinedTextField(
                            value = email, onValueChange = { email = it },
                            label = { Text("Email address") }, modifier = Modifier.fillMaxWidth(),
                            singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email)
                        )
                        OutlinedTextField(
                            value = password, onValueChange = { password = it },
                            label = { Text("Password") }, modifier = Modifier.fillMaxWidth(),
                            singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                            visualTransformation = PasswordVisualTransformation()
                        )
                        Button(
                            enabled = !busy && api.isConfigured() && email.isNotBlank() && password.isNotBlank(),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    busy = true
                                    message = runCatching {
                                        api.signIn(email, password)
                                        signedIn = true
                                        "Signed in. Reminders are still off until you explicitly enable them."
                                    }.getOrElse { "Sign-in failed: ${it.message ?: "Check your details and try again."}" }
                                    busy = false
                                }
                            }
                        ) { Text(if (busy) "Signing in…" else if (signedIn) "Sign in again" else "Sign in") }

                        Button(
                            enabled = !busy && signedIn && !remindersEnabled,
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                if (Build.VERSION.SDK_INT >= 33 &&
                                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
                                ) {
                                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4102)
                                    message = "Grant notification permission, then tap Enable class reminders again."
                                    return@Button
                                }
                                scope.launch {
                                    busy = true
                                    message = runCatching {
                                        val plans = api.loadEligibleTimetable()
                                        val entities = plans.map { it.toEntity() }
                                        val dao = ReminderDatabase.get(this@MainActivity).reminders()
                                        dao.clear()
                                        dao.replaceAll(entities)
                                        ReminderAlarmScheduler(this@MainActivity).scheduleAll(entities)
                                        preferences.setEnabled(true)
                                        val periodic = PeriodicWorkRequestBuilder<ReminderSyncWorker>(12, TimeUnit.HOURS)
                                            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                                            .build()
                                        WorkManager.getInstance(this@MainActivity).enqueueUniquePeriodicWork(
                                            "class-clock-timetable-sync", ExistingPeriodicWorkPolicy.UPDATE, periodic
                                        )
                                        remindersEnabled = true
                                        "Enabled and scheduled ${entities.size} upcoming class reminders."
                                    }.getOrElse { "Could not enable reminders: ${it.message ?: "Try again."}" }
                                    busy = false
                                    exactAlarmAccess.value = ReminderAlarmScheduler(this@MainActivity).canScheduleExact()
                                }
                            }
                        ) { Text(if (busy) "Working…" else "Enable class reminders") }

                        Button(
                            enabled = !busy && remindersEnabled,
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    val dao = ReminderDatabase.get(this@MainActivity).reminders()
                                    dao.all().forEach(ReminderAlarmScheduler(this@MainActivity)::cancel)
                                    dao.clear()
                                    preferences.setEnabled(false)
                                    WorkManager.getInstance(this@MainActivity).cancelUniqueWork("class-clock-timetable-sync")
                                    remindersEnabled = false
                                    message = "Class reminders are off. All locally scheduled alarms were cancelled."
                                }
                            }
                        ) { Text("Disable class reminders") }

                        Button(
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                                }
                            }
                        ) { Text("Enable precise alarms") }
                        Text(
                            if (exactAlarmAccess.value) "Precise alarm access: enabled"
                            else "Precise alarm access: off. Android may delay reminders; the app will use inexact alarms."
                        )
                        Text(
                            "Class reminders use a high-priority alarm notification with the device alarm sound and vibration. Notification permission and exact-alarm access improve delivery. Volume and Do Not Disturb remain under your control."
                        )
                        Button(
                            enabled = !busy && signedIn,
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                scope.launch {
                                    val dao = ReminderDatabase.get(this@MainActivity).reminders()
                                    dao.all().forEach(ReminderAlarmScheduler(this@MainActivity)::cancel)
                                    dao.clear()
                                    preferences.setEnabled(false)
                                    WorkManager.getInstance(this@MainActivity).cancelUniqueWork("class-clock-timetable-sync")
                                    sessions.clear()
                                    remindersEnabled = false
                                    signedIn = false
                                    message = "Signed out. Session data and local reminders were cleared."
                                }
                            }
                        ) { Text("Sign out") }
                        Text(message, style = MaterialTheme.typography.bodyMedium)
                        Text(
                            "Android may still delay alerts under manufacturer battery restrictions. A force-stopped app cannot restore alarms until it is opened again.",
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
            exactAlarmAccess.value = scheduler.canScheduleExact()
            if (preferences.isEnabled()) {
                lifecycleScope.launch {
                    ReminderDatabase.get(this@MainActivity).reminders()
                        .upcoming(System.currentTimeMillis()).also(scheduler::scheduleAll)
                }
            }
        }
    }
}
