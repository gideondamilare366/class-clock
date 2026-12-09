package com.classclock.android.data

import com.classclock.android.BuildConfig
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.engine.android.Android
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.request.bearerAuth
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.parameter
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId

class ClassClockApi(private val sessions: SecureSessionStore) {
    private val baseUrl = BuildConfig.SUPABASE_URL.trimEnd('/')
    private val apiKey = BuildConfig.SUPABASE_PUBLISHABLE_KEY
    private val institutionId = BuildConfig.INSTITUTION_ID
    private val http = HttpClient(Android) {
        expectSuccess = true
        install(ContentNegotiation) { json(Json { ignoreUnknownKeys = true }) }
    }

    fun isConfigured() = baseUrl.startsWith("https://") && apiKey.isNotBlank() &&
        institutionId.matches(Regex("^[0-9a-fA-F-]{36}$"))

    suspend fun signIn(email: String, password: String) {
        require(isConfigured()) { "This build needs the Supabase URL, publishable key and provisioned institution ID." }
        val response = http.post("$baseUrl/auth/v1/token?grant_type=password") {
            header("apikey", apiKey)
            contentType(ContentType.Application.Json)
            setBody(SignInRequest(email.trim(), password))
        }.body<AuthSession>()
        sessions.save(StoredSession(
            response.accessToken, response.refreshToken, response.user.id,
            Instant.now().epochSecond + response.expiresIn
        ))
    }

    suspend fun currentSession(): StoredSession? {
        val current = sessions.read() ?: return null
        if (current.expiresAtEpochSeconds > Instant.now().epochSecond + 60) return current
        return runCatching {
            val refreshed = http.post("$baseUrl/auth/v1/token?grant_type=refresh_token") {
                header("apikey", apiKey)
                contentType(ContentType.Application.Json)
                setBody(RefreshRequest(current.refreshToken))
            }.body<AuthSession>()
            StoredSession(
                refreshed.accessToken, refreshed.refreshToken, refreshed.user.id,
                Instant.now().epochSecond + refreshed.expiresIn
            ).also(sessions::save)
        }.getOrNull()
    }

    suspend fun loadEligibleTimetable(): List<AlarmPlan> {
        val session = currentSession() ?: error("Your session expired. Sign in again.")
        val membership = getList<Membership>(session, "institution_memberships", mapOf(
            "select" to "institution_id,department_id,academic_level,role,status,matric_verification_status",
            "user_id" to "eq.${session.userId}", "institution_id" to "eq.$institutionId",
            "role" to "eq.student", "status" to "eq.active", "limit" to "1"
        )).firstOrNull() ?: error("No active Student membership exists in this institution.")
        require(membership.institutionId == institutionId) { "Institution scope mismatch." }
        require(membership.matricVerificationStatus == "verified") {
            "Your matric number must be verified before native class alarms can be enabled."
        }
        val department = membership.departmentId ?: error("Your department is not assigned.")
        val level = membership.academicLevel ?: error("Your academic level is not assigned.")
        val entries = getList<TimetableEntry>(session, "timetable_entries", mapOf(
            "select" to "id,timetable_id,class_id,day_of_week,starts_at,venue",
            "institution_id" to "eq.$institutionId"
        ))
        if (entries.isEmpty()) return emptyList()

        val classes = getList<ClassRecord>(session, "classes", mapOf(
            "select" to "id,course_id,name,department_id,academic_level,status",
            "id" to inFilter(entries.map { it.classId }.distinct()),
            "institution_id" to "eq.$institutionId", "department_id" to "eq.$department", "academic_level" to "eq.$level", "status" to "eq.active"
        ))
        val courses = getList<CourseRecord>(session, "courses", mapOf(
            "select" to "id,code,title,status",
            "id" to inFilter(classes.map { it.courseId }.distinct()),
            "institution_id" to "eq.$institutionId", "status" to "eq.active"
        ))
        val timetables = getList<TimetableRecord>(session, "timetables", mapOf(
            "select" to "id,academic_session_id,department_id,status",
            "id" to inFilter(entries.map { it.timetableId }.distinct()),
            "institution_id" to "eq.$institutionId", "department_id" to "eq.$department", "status" to "eq.published"
        ))
        val currentSessions = getList<AcademicSession>(session, "academic_sessions", mapOf(
            "select" to "id,is_current",
            "id" to inFilter(timetables.mapNotNull { it.academicSessionId }.distinct()),
            "institution_id" to "eq.$institutionId", "is_current" to "eq.true"
        )).map { it.id }.toSet()

        val classById = classes.associateBy { it.id }
        val courseById = courses.associateBy { it.id }
        val validTimetableIds = timetables.filter {
            it.academicSessionId != null && it.academicSessionId in currentSessions
        }.map { it.id }.toSet()
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val now = Instant.now()
        val plans = mutableListOf<AlarmPlan>()

        entries.forEach { entry ->
            val klass = classById[entry.classId] ?: return@forEach
            val course = courseById[klass.courseId] ?: return@forEach
            if (entry.timetableId !in validTimetableIds || entry.dayOfWeek !in 0..6) return@forEach
            val time = runCatching { LocalTime.parse(entry.startsAt.take(5)) }.getOrNull() ?: return@forEach
            for (offset in 0..13) {
                val date = today.plusDays(offset.toLong())
                if (date.dayOfWeek.value % 7 != entry.dayOfWeek) continue
                val start = LocalDateTime.of(date, time).atZone(zone).toInstant()
                val reminder = start.minusSeconds(30 * 60L)
                if (!reminder.isAfter(now) || !start.isAfter(now)) continue
                plans += AlarmPlan(
                    id = "${entry.id}:${start.toEpochMilli()}", entryId = entry.id,
                    courseCode = course.code, courseTitle = course.title, venue = entry.venue,
                    startsAtEpochMillis = start.toEpochMilli(), remindAtEpochMillis = reminder.toEpochMilli(),
                    localDate = date.toString(), localStartTime = time.toString(), timeZone = zone.id
                )
            }
        }
        return plans
    }

    private suspend inline fun <reified T> getList(
        session: StoredSession, table: String, params: Map<String, String>
    ): List<T> = http.get("$baseUrl/rest/v1/$table") {
        header("apikey", apiKey)
        bearerAuth(session.accessToken)
        params.forEach { (key, value) -> parameter(key, value) }
    }.body()

    private fun inFilter(ids: List<String>) =
        if (ids.isEmpty()) "in.(00000000-0000-0000-0000-000000000000)"
        else "in.(" + ids.joinToString(",") + ")"
}
