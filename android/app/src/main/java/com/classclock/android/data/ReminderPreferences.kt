package com.classclock.android.data

import android.content.Context

class ReminderPreferences(context: Context) {
    private val prefs = context.getSharedPreferences("class_clock_reminder_preferences", Context.MODE_PRIVATE)
    fun isEnabled(): Boolean = prefs.getBoolean("enabled", false)
    fun setEnabled(enabled: Boolean) { prefs.edit().putBoolean("enabled", enabled).apply() }
}
