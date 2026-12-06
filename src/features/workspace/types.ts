export type Weekday = 1 | 2 | 3 | 4 | 5 | 6 | 7;

export type Course = {
  id: string;
  code: string;
  title: string;
  units: number;
};

export type ClassSession = {
  id: string;
  courseId: string;
  weekday: Weekday;
  startTime: string;
  endTime: string;
  room: string;
};

export type StudyTask = {
  id: string;
  title: string;
  dueDate: string;
  completed: boolean;
};

export type AttendanceStatus = "present" | "absent" | "cancelled";

export type AttendanceRecord = {
  id: string;
  sessionId: string;
  courseId: string;
  date: string;
  status: AttendanceStatus;
};

export type Exam = {
  id: string;
  courseId: string;
  title: string;
  startsAt: string;
  venue: string;
  notes: string;
};

export type Habit = {
  id: string;
  title: string;
  createdAt: string;
  completedDates: string[];
};

export type StudentWorkspaceData = {
  courses: Course[];
  sessions: ClassSession[];
  tasks: StudyTask[];
  attendance: AttendanceRecord[];
  exams: Exam[];
  habits: Habit[];
};

export type NavigationSection =
  | "overview"
  | "timetable"
  | "courses"
  | "planner"
  | "attendance"
  | "exams"
  | "focus"
  | "habits";

export const WEEKDAYS: ReadonlyArray<{ value: Weekday; short: string; full: string }> = [
  { value: 1, short: "Mon", full: "Monday" },
  { value: 2, short: "Tue", full: "Tuesday" },
  { value: 3, short: "Wed", full: "Wednesday" },
  { value: 4, short: "Thu", full: "Thursday" },
  { value: 5, short: "Fri", full: "Friday" },
  { value: 6, short: "Sat", full: "Saturday" },
  { value: 7, short: "Sun", full: "Sunday" },
];

export const EMPTY_WORKSPACE: StudentWorkspaceData = {
  courses: [],
  sessions: [],
  tasks: [],
  attendance: [],
  exams: [],
  habits: [],
};
