package com.classclock.android

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate

class ReminderScheduleTest {
    @Test fun sundayMatchesDatabaseWeekdayZero() {
        assertEquals(0, DayOfWeek.SUNDAY.value % 7)
    }
    @Test fun mondayMatchesDatabaseWeekdayOne() {
        assertEquals(1, DayOfWeek.MONDAY.value % 7)
    }
    @Test fun fourteenDayHorizonIsExclusiveEnd() {
        assertEquals("2026-12-23", LocalDate.parse("2026-12-09").plusDays(14).toString())
    }
}
