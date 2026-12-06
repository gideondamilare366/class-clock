export function isHabitCompletedOn(
  completedDates: readonly string[],
  date: string,
): boolean {
  return completedDates.includes(date);
}

export function getCurrentHabitStreak(
  completedDates: readonly string[],
  today: string,
): number {
  if (!isValidDateString(today)) {
    return 0;
  }

  const completed = new Set(completedDates.filter(isValidDateString));
  let cursor = completed.has(today) ? today : shiftDate(today, -1);
  let streak = 0;

  while (completed.has(cursor)) {
    streak += 1;
    cursor = shiftDate(cursor, -1);
  }

  return streak;
}

function shiftDate(value: string, amount: number): string {
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(year, month - 1, day + amount);
  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, "0"),
    String(date.getDate()).padStart(2, "0"),
  ].join("-");
}

function isValidDateString(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(year, month - 1, day);
  return (
    date.getFullYear() === year &&
    date.getMonth() === month - 1 &&
    date.getDate() === day
  );
}
