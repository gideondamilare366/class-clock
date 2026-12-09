package com.classclock.android.data

import kotlinx.serialization.Serializable

@Serializable
data class AlarmPlan(
    val id: String,
    val entryId: String,
    val courseCode: String,
    val courseTitle: String,
    val venue: String?,
    val startsAtEpochMillis: Long,
    val remindAtEpochMillis: Long,
    val localDate: String,
    val localStartTime: String,
    val timeZone: String
)
