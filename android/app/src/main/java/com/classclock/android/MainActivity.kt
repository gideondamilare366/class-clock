package com.classclock.android

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.webkit.SslErrorHandler
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebChromeClient
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.classclock.android.alarm.ReminderAlarmScheduler
import com.classclock.android.data.AlarmPlan
import com.classclock.android.data.ReminderDatabase
import com.classclock.android.data.ReminderPreferences
import com.classclock.android.data.toEntity
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.UUID

@Serializable
private data class NativeAlarmCommand(
    val requestId: String,
    val action: String,
    val plans: List<AlarmPlan> = emptyList()
)

@Serializable
private data class NativeAlarmReply(
    val requestId: String,
    val ok: Boolean,
    val message: String,
    val scheduled: Int? = null,
    val exactAlarmAccess: Boolean? = null
)

class MainActivity : ComponentActivity() {
    private val json = Json { ignoreUnknownKeys = false }
    private lateinit var preferences: ReminderPreferences
    private lateinit var notificationPermissionLauncher: ActivityResultLauncher<String>
    private var pendingPermissionCommand: Pair<NativeAlarmCommand, JavaScriptReplyProxy>? = null
    private var webView: WebView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        preferences = ReminderPreferences(this)
        notificationPermissionLauncher = registerForActivityResult(
            ActivityResultContracts.RequestPermission()
        ) { granted ->
            val pending = pendingPermissionCommand
            pendingPermissionCommand = null
            if (pending != null) {
                lifecycleScope.launch {
                    if (granted) executeCommand(pending.first, pending.second)
                    else reply(pending.second, NativeAlarmReply(
                        pending.first.requestId, false,
                        "Allow notifications for Class Clock in Android settings before enabling class alarms."
                    ))
                }
            }
        }

        val configuredUrl = BuildConfig.WEB_APP_URL.trim()
        val uri = runCatching { Uri.parse(configuredUrl) }.getOrNull()
        if (uri == null || uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null) {
            showConfigurationMessage(
                "Class Clock needs its Student web address configured. Set CLASS_CLOCK_WEB_URL to the verified HTTPS Student app URL in the Android Gradle properties."
            )
            return
        }

        val origin = normalizedOrigin(uri)
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            showConfigurationMessage("This Android System WebView is too old for the secure Class Clock alarm bridge. Update Android System WebView and try again.")
            return
        }

        @SuppressLint("SetJavaScriptEnabled")
        val view = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.databaseEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            settings.javaScriptCanOpenWindowsAutomatically = false
            settings.setSupportMultipleWindows(false)
            settings.mixedContentMode = android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
            settings.safeBrowsingEnabled = true
            WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG)
            webChromeClient = WebChromeClient()
            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    val target = request.url
                    val sameAppOrigin = normalizedOrigin(target) == origin
                    val trustedOAuthNavigation = target.scheme == "https" && (
                        target.host == BuildConfig.SUPABASE_AUTH_HOST || target.host == "accounts.google.com"
                    )
                    return !sameAppOrigin && !trustedOAuthNavigation
                }

                override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: android.net.http.SslError) {
                    handler.cancel()
                }
            }
        }

        WebViewCompat.addWebMessageListener(
            view,
            "ClassClockNative",
            setOf(origin),
            WebViewCompat.WebMessageListener { _, message, sourceOrigin, isMainFrame, replyProxy ->
                if (!isMainFrame || sourceOrigin.toString() != origin) {
                    reply(replyProxy, NativeAlarmReply("", false, "Untrusted page origin."))
                    return@WebMessageListener
                }
                val raw = message.data ?: ""
                if (raw.length > MAX_BRIDGE_MESSAGE_LENGTH) {
                    reply(replyProxy, NativeAlarmReply("", false, "Reminder request is too large."))
                    return@WebMessageListener
                }
                val command = runCatching { json.decodeFromString<NativeAlarmCommand>(raw) }.getOrNull()
                if (command == null || command.requestId.length !in 1..80) {
                    reply(replyProxy, NativeAlarmReply("", false, "Invalid native alarm request."))
                    return@WebMessageListener
                }
                if (
                    command.action == "schedule" &&
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    if (pendingPermissionCommand != null) {
                        reply(replyProxy, NativeAlarmReply(command.requestId, false, "Another notification permission request is already open."))
                    } else {
                        pendingPermissionCommand = command to replyProxy
                        notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                    }
                } else {
                    lifecycleScope.launch { executeCommand(command, replyProxy) }
                }
            }
        )

        webView = view
        setContentView(view)
        view.loadUrl(configuredUrl)

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (view.canGoBack()) view.goBack() else finish()
            }
        })
    }

    private fun normalizedOrigin(uri: Uri): String {
        val scheme = uri.scheme ?: return ""
        val host = uri.host ?: return ""
        val defaultPort = if (scheme == "https") 443 else 80
        return if (uri.port == -1 || uri.port == defaultPort) "$scheme://$host"
        else "$scheme://$host:${uri.port}"
    }

    private fun showConfigurationMessage(message: String) {
        setContentView(TextView(this).apply {
            text = message
            textSize = 16f
            setPadding(48, 48, 48, 48)
            contentDescription = message
        })
    }

    private suspend fun executeCommand(command: NativeAlarmCommand, replyProxy: JavaScriptReplyProxy) {
        try {
            when (command.action) {
                "schedule" -> {
                    validatePlans(command.plans)
                    val dao = ReminderDatabase.get(this).reminders()
                    val previous = dao.all()
                    val next = command.plans.map { it.toEntity() }
                    val scheduler = ReminderAlarmScheduler(this)
                    try {
                        previous.forEach(scheduler::cancel)
                        dao.replaceAllAtomically(next)
                        scheduler.scheduleAll(next)
                        preferences.setEnabled(true)
                        reply(replyProxy, NativeAlarmReply(
                            command.requestId, true, "Native class alarms updated.",
                            scheduled = next.size, exactAlarmAccess = scheduler.canScheduleExact()
                        ))
                    } catch (error: Throwable) {
                        // A partial AlarmManager failure must not leave a mixed
                        // schedule or a Room database that disagrees with it.
                        val rollbackFailures = mutableListOf<Throwable>()
                        next.forEach { item ->
                            runCatching { scheduler.cancel(item) }
                                .onFailure { rollbackFailures.add(it) }
                        }
                        runCatching { dao.replaceAllAtomically(previous) }
                            .onFailure { rollbackFailures.add(it) }
                        runCatching { scheduler.scheduleAll(previous) }
                            .onFailure { rollbackFailures.add(it) }
                        rollbackFailures.forEach(error::addSuppressed)
                        throw error
                    }
                }
                "disable" -> {
                    val dao = ReminderDatabase.get(this).reminders()
                    val scheduler = ReminderAlarmScheduler(this)
                    dao.all().forEach(scheduler::cancel)
                    dao.clear()
                    preferences.setEnabled(false)
                    reply(replyProxy, NativeAlarmReply(command.requestId, true, "All native class alarms were cancelled.", 0, scheduler.canScheduleExact()))
                }
                "request_exact_alarm" -> {
                    val scheduler = ReminderAlarmScheduler(this)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !scheduler.canScheduleExact()) {
                        startActivity(Intent(
                            android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                            Uri.parse("package:$packageName")
                        ))
                    }
                    reply(replyProxy, NativeAlarmReply(
                        command.requestId, true, "Check Android's exact-alarm access setting.",
                        exactAlarmAccess = scheduler.canScheduleExact()
                    ))
                }
                else -> reply(replyProxy, NativeAlarmReply(command.requestId, false, "Unsupported native alarm action."))
            }
        } catch (error: Throwable) {
            reply(replyProxy, NativeAlarmReply(
                command.requestId, false, error.message ?: "Android could not update class alarms."
            ))
        }
    }

    private fun validatePlans(plans: List<AlarmPlan>) {
        require(plans.size <= MAX_REMINDERS) { "The timetable produced too many reminders. Refresh and try again." }
        val now = System.currentTimeMillis()
        val maximum = now + MAX_HORIZON_MILLIS
        require(plans.map { it.id }.distinct().size == plans.size) { "Duplicate class reminders were received." }
        plans.forEach { plan ->
            require(runCatching { UUID.fromString(plan.entryId) }.isSuccess) { "Invalid timetable entry." }
            require(plan.id == "${plan.entryId}:${plan.startsAtEpochMillis}") { "Invalid reminder identifier." }
            require(plan.courseCode.isNotBlank() && plan.courseCode.length <= 32) { "Invalid course code." }
            require(plan.courseTitle.isNotBlank() && plan.courseTitle.length <= 120) { "Invalid course title." }
            require(plan.venue == null || plan.venue.length <= 120) { "Invalid class venue." }
            require(plan.remindAtEpochMillis > now && plan.startsAtEpochMillis <= maximum) { "A reminder is outside the allowed 14-day schedule." }
            require(plan.startsAtEpochMillis - plan.remindAtEpochMillis == THIRTY_MINUTES_MILLIS) { "Class alarms must use the 30-minute lead time." }
            val zone = ZoneId.of(plan.timeZone)
            val start = Instant.ofEpochMilli(plan.startsAtEpochMillis).atZone(zone)
            require(start.toLocalDate() == LocalDate.parse(plan.localDate)) { "Class date does not match the selected timezone." }
            require(start.toLocalTime().withSecond(0).withNano(0) == LocalTime.parse(plan.localStartTime)) { "Class time does not match the selected timezone." }
        }
    }

    private fun reply(proxy: JavaScriptReplyProxy, value: NativeAlarmReply) {
        runCatching { proxy.postMessage(json.encodeToString(value)) }
    }

    override fun onDestroy() {
        webView?.apply {
            stopLoading()
            WebViewCompat.removeWebMessageListener(this, "ClassClockNative")
            loadUrl("about:blank")
            clearHistory()
            removeAllViews()
            destroy()
        }
        webView = null
        super.onDestroy()
    }

    companion object {
        private const val MAX_BRIDGE_MESSAGE_LENGTH = 100_000
        private const val MAX_REMINDERS = 200
        private const val MAX_HORIZON_MILLIS = 15L * 24 * 60 * 60 * 1000
        private const val THIRTY_MINUTES_MILLIS = 30L * 60 * 1000
    }
}
