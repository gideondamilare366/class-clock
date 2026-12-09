package com.classclock.android.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Room
import androidx.room.RoomDatabase

@Entity(tableName = "class_reminders")
data class ReminderEntity(
    @PrimaryKey val id: String,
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

@Dao
interface ReminderDao {
    @Query("SELECT * FROM class_reminders WHERE remindAtEpochMillis > :now ORDER BY remindAtEpochMillis")
    suspend fun upcoming(now: Long): List<ReminderEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun replaceAll(items: List<ReminderEntity>)
    @Query("DELETE FROM class_reminders")
    suspend fun clear()
    @Query("SELECT * FROM class_reminders ORDER BY remindAtEpochMillis")
    suspend fun all(): List<ReminderEntity>
    @Transaction
    suspend fun replaceAllAtomically(items: List<ReminderEntity>) {
        clear()
        replaceAll(items)
    }
}

@Database(entities = [ReminderEntity::class], version = 1, exportSchema = false)
abstract class ReminderDatabase : RoomDatabase() {
    abstract fun reminders(): ReminderDao
    companion object {
        @Volatile private var instance: ReminderDatabase? = null
        fun get(context: Context): ReminderDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext,
                ReminderDatabase::class.java, "class-clock-reminders.db").build().also { instance = it }
        }
    }
}

fun AlarmPlan.toEntity() = ReminderEntity(
    id, entryId, courseCode, courseTitle, venue, startsAtEpochMillis,
    remindAtEpochMillis, localDate, localStartTime, timeZone
)
