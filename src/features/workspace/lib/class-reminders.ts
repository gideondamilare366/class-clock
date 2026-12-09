export type ReminderClass = {
  id: string;
  courseCode: string;
  courseTitle: string;
  weekday: number;
  startsAt: string;
  venue?: string | null;
};

export type ClassOccurrence = ReminderClass & {
  startAt: Date;
  reminderAt: Date;
};

export const CLASS_REMINDER_LEAD_MINUTES = 30;

export function getNextClassOccurrence(
  classes: readonly ReminderClass[],
  now: Date,
): ClassOccurrence | null {
  if (!Number.isFinite(now.getTime())) return null;

  const today = new Date(now);
  today.setHours(0, 0, 0, 0);
  const candidates: ClassOccurrence[] = [];

  for (const classItem of classes) {
    if (!Number.isInteger(classItem.weekday) || classItem.weekday < 0 || classItem.weekday > 6) continue;
    const match = /^(?:([01]\d|2[0-3])):([0-5]\d)(?::[0-5]\d)?$/.exec(classItem.startsAt);
    if (!match) continue;

    const hours = Number(match[1]);
    const minutes = Number(match[2]);
    const dayOffset = (classItem.weekday - today.getDay() + 7) % 7;
    const startAt = new Date(today);
    startAt.setDate(today.getDate() + dayOffset);
    startAt.setHours(hours, minutes, 0, 0);

    if (startAt.getTime() <= now.getTime()) {
      startAt.setDate(startAt.getDate() + 7);
    }

    candidates.push({
      ...classItem,
      startAt,
      reminderAt: new Date(startAt.getTime() - CLASS_REMINDER_LEAD_MINUTES * 60_000),
    });
  }

  candidates.sort((first, second) => first.startAt.getTime() - second.startAt.getTime());
  return candidates[0] ?? null;
}

export function isClassReminderDue(occurrence: ClassOccurrence, now: Date): boolean {
  const currentTime = now.getTime();
  return currentTime >= occurrence.reminderAt.getTime() && currentTime < occurrence.startAt.getTime();
}

export function getClassReminderOccurrenceKey(occurrence: ClassOccurrence): string {
  const year = occurrence.startAt.getFullYear();
  const month = String(occurrence.startAt.getMonth() + 1).padStart(2, "0");
  const day = String(occurrence.startAt.getDate()).padStart(2, "0");
  return `class-clock.reminder.sent.${occurrence.id}.${year}-${month}-${day}`;
}
