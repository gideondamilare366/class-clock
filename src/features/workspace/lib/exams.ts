export function getDaysUntilExam(startsAt: string, now = new Date()): number | null {
  const examDate = new Date(startsAt);
  if (Number.isNaN(examDate.getTime())) {
    return null;
  }
  if (examDate.getTime() < now.getTime()) {
    return -1;
  }

  const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const examDayStart = new Date(
    examDate.getFullYear(),
    examDate.getMonth(),
    examDate.getDate(),
  ).getTime();

  return Math.round((examDayStart - todayStart) / 86_400_000);
}

export function getExamCountdownLabel(startsAt: string, now = new Date()): string {
  const days = getDaysUntilExam(startsAt, now);
  if (days === null) return "Date unavailable";
  if (days < 0) return "Completed";
  if (days === 0) return "Today";
  if (days === 1) return "Tomorrow";
  return `In ${days} days`;
}
