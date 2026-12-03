import { WEEKDAYS, type ClassSession, type Weekday } from "../types";

export function toWeekday(date: Date): Weekday {
  const day = date.getDay();
  return (day === 0 ? 7 : day) as Weekday;
}

export function formatTime(value: string): string {
  const [hoursText, minutesText] = value.split(":");
  const hours = Number(hoursText);
  const minutes = Number(minutesText);

  if (
    !Number.isInteger(hours) ||
    !Number.isInteger(minutes) ||
    hours < 0 ||
    hours > 23 ||
    minutes < 0 ||
    minutes > 59
  ) {
    return value;
  }

  const date = new Date();
  date.setHours(hours, minutes, 0, 0);
  return new Intl.DateTimeFormat("en", {
    hour: "numeric",
    minute: "2-digit",
  }).format(date);
}

export function getWeekdayLabel(day: Weekday): string {
  return WEEKDAYS.find((weekday) => weekday.value === day)?.full ?? "Unknown day";
}

export function hasTimeConflict(
  sessions: readonly ClassSession[],
  candidate: Pick<ClassSession, "weekday" | "startTime" | "endTime">,
): boolean {
  const candidateStart = timeToMinutes(candidate.startTime);
  const candidateEnd = timeToMinutes(candidate.endTime);

  if (candidateStart === null || candidateEnd === null || candidateEnd <= candidateStart) {
    return false;
  }

  return sessions.some((session) => {
    if (session.weekday !== candidate.weekday) {
      return false;
    }

    const existingStart = timeToMinutes(session.startTime);
    const existingEnd = timeToMinutes(session.endTime);

    if (existingStart === null || existingEnd === null) {
      return false;
    }

    return candidateStart < existingEnd && candidateEnd > existingStart;
  });
}

export function sortSessions(sessions: readonly ClassSession[]): ClassSession[] {
  return [...sessions].sort((first, second) => {
    if (first.weekday !== second.weekday) {
      return first.weekday - second.weekday;
    }

    return (timeToMinutes(first.startTime) ?? 0) - (timeToMinutes(second.startTime) ?? 0);
  });
}

function timeToMinutes(value: string): number | null {
  const match = /^(\\d{2}):(\\d{2})$/.exec(value);

  if (!match) {
    return null;
  }

  const hours = Number(match[1]);
  const minutes = Number(match[2]);

  if (hours > 23 || minutes > 59) {
    return null;
  }

  return hours * 60 + minutes;
}
