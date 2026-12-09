package com.classclock.android.data
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable data class AuthUser(val id: String)
@Serializable data class AuthSession(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String,
    @SerialName("expires_in") val expiresIn: Long,
    val user: AuthUser
)
@Serializable data class StoredSession(
    val accessToken: String, val refreshToken: String, val userId: String, val expiresAtEpochSeconds: Long
)
@Serializable data class Membership(
    @SerialName("institution_id") val institutionId: String,
    @SerialName("department_id") val departmentId: String? = null,
    @SerialName("academic_level") val academicLevel: String? = null,
    val role: String, val status: String,
    @SerialName("matric_verification_status") val matricVerificationStatus: String? = null
)
@Serializable data class TimetableEntry(
    val id: String, @SerialName("timetable_id") val timetableId: String,
    @SerialName("class_id") val classId: String, @SerialName("day_of_week") val dayOfWeek: Int,
    @SerialName("starts_at") val startsAt: String, val venue: String? = null
)
@Serializable data class ClassRecord(
    val id: String, @SerialName("course_id") val courseId: String, val name: String,
    @SerialName("department_id") val departmentId: String? = null,
    @SerialName("academic_level") val academicLevel: String? = null, val status: String
)
@Serializable data class CourseRecord(val id: String, val code: String, val title: String, val status: String)
@Serializable data class TimetableRecord(
    val id: String, @SerialName("academic_session_id") val academicSessionId: String? = null,
    @SerialName("department_id") val departmentId: String? = null, val status: String
)
@Serializable data class AcademicSession(val id: String, @SerialName("is_current") val isCurrent: Boolean)
@Serializable data class AlarmPlan(
    val id: String, val entryId: String, val courseCode: String, val courseTitle: String,
    val venue: String?, val startsAtEpochMillis: Long, val remindAtEpochMillis: Long,
    val localDate: String, val localStartTime: String, val timeZone: String
)
@Serializable data class SignInRequest(val email: String, val password: String)
@Serializable data class RefreshRequest(@SerialName("refresh_token") val refreshToken: String)
