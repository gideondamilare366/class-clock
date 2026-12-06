"use client";

import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties, type FormEvent } from "react";
import Link from "next/link";
import {
  EMPTY_WORKSPACE,
  WEEKDAYS,
  type AttendanceRecord,
  type AttendanceStatus,
  type ClassSession,
  type Course,
  type Exam,
  type Habit,
  type NavigationSection,
  type StudentWorkspaceData,
  type StudyTask,
  type Weekday,
} from "../types";
import { calculateAttendanceSummary } from "../lib/attendance";
import { getCurrentHabitStreak, isHabitCompletedOn } from "../lib/habits";
import { getExamCountdownLabel } from "../lib/exams";
import { formatTime, hasTimeConflict, sortSessions, toWeekday } from "../lib/schedule";
import { readWorkspace, WORKSPACE_STORAGE_KEY, writeWorkspace } from "../lib/workspace-storage";

const NAVIGATION: ReadonlyArray<{
  id: NavigationSection;
  label: string;
  icon: string;
}> = [
  { id: "overview", label: "Overview", icon: "⌂" },
  { id: "timetable", label: "Timetable", icon: "▦" },
  { id: "attendance", label: "Attendance", icon: "◷" },
  { id: "exams", label: "Exams", icon: "⌁" },
  { id: "courses", label: "My courses", icon: "▤" },
  { id: "planner", label: "Study planner", icon: "✓" },
  { id: "focus", label: "Focus timer", icon: "◴" },
  { id: "habits", label: "Habits", icon: "✦" },
];

function createId(): string {
  return globalThis.crypto.randomUUID();
}

function getTodayLabel(): string {
  return new Intl.DateTimeFormat("en", {
    weekday: "long",
    month: "long",
    day: "numeric",
  }).format(new Date());
}

function getGreeting(): string {
  const hour = new Date().getHours();

  if (hour < 12) return "Good morning";
  if (hour < 17) return "Good afternoon";
  return "Good evening";
}


const workspaceListeners = new Set<() => void>();
let cachedWorkspace: StudentWorkspaceData = EMPTY_WORKSPACE;
let hasLoadedWorkspace = false;

function readBrowserWorkspace(): StudentWorkspaceData {
  try {
    return readWorkspace(window.localStorage);
  } catch {
    return EMPTY_WORKSPACE;
  }
}

function writeBrowserWorkspace(workspace: StudentWorkspaceData): boolean {
  try {
    return writeWorkspace(window.localStorage, workspace);
  } catch {
    return false;
  }
}

function getWorkspaceSnapshot(): StudentWorkspaceData {
  if (typeof window === "undefined") return EMPTY_WORKSPACE;

  if (!hasLoadedWorkspace) {
    cachedWorkspace = readBrowserWorkspace();
    hasLoadedWorkspace = true;
  }

  return cachedWorkspace;
}

function subscribeToWorkspace(onChange: () => void): () => void {
  workspaceListeners.add(onChange);

  function handleStorage(event: StorageEvent) {
    if (event.key === WORKSPACE_STORAGE_KEY || event.key === null) {
      cachedWorkspace = readBrowserWorkspace();
      hasLoadedWorkspace = true;
      onChange();
    }
  }

  window.addEventListener("storage", handleStorage);

  return () => {
    workspaceListeners.delete(onChange);
    window.removeEventListener("storage", handleStorage);
  };
}

function updateWorkspace(
  updater: (current: StudentWorkspaceData) => StudentWorkspaceData,
): boolean {
  const nextWorkspace = updater(getWorkspaceSnapshot());
  const isSaved = writeBrowserWorkspace(nextWorkspace);

  cachedWorkspace = nextWorkspace;
  hasLoadedWorkspace = true;
  workspaceListeners.forEach((listener) => listener());
  return isSaved;
}

function getServerWorkspaceSnapshot(): StudentWorkspaceData {
  return EMPTY_WORKSPACE;
}

function subscribeToClock(onChange: () => void): () => void {
  const intervalId = window.setInterval(onChange, 60_000);
  return () => window.clearInterval(intervalId);
}

function getServerTodayLabel(): string {
  return "Your academic day, organised.";
}

function getServerGreeting(): string {
  return "Welcome";
}

function getTodayWeekday(): Weekday {
  return toWeekday(new Date());
}

function getServerTodayWeekday(): Weekday {
  return 1;
}

export function StudentWorkspace() {
  const workspace = useSyncExternalStore(
    subscribeToWorkspace,
    getWorkspaceSnapshot,
    getServerWorkspaceSnapshot,
  );
  const [activeSection, setActiveSection] = useState<NavigationSection>("overview");
  const [notice, setNotice] = useState("");
  const noticeTimeoutRef = useRef<number | null>(null);
  const [isWorkspaceSaved, setIsWorkspaceSaved] = useState(true);

  useEffect(() => {
    return () => {
      if (noticeTimeoutRef.current !== null) {
        window.clearTimeout(noticeTimeoutRef.current);
      }
    };
  }, []);
  const todayLabel = useSyncExternalStore(
    subscribeToClock,
    getTodayLabel,
    getServerTodayLabel,
  );
  const greeting = useSyncExternalStore(
    subscribeToClock,
    getGreeting,
    getServerGreeting,
  );
  const today = useSyncExternalStore(
    subscribeToClock,
    getTodayWeekday,
    getServerTodayWeekday,
  );
  const todaysSessions = useMemo(
    () =>
      sortSessions(workspace.sessions).filter((session) => session.weekday === today),
    [today, workspace.sessions],
  );
  const upcomingTasks = useMemo(
    () =>
      [...workspace.tasks]
        .filter((task) => !task.completed)
        .sort((first, second) => first.dueDate.localeCompare(second.dueDate))
        .slice(0, 4),
    [workspace.tasks],
  );

  function showNotice(message: string) {
    if (noticeTimeoutRef.current !== null) {
      window.clearTimeout(noticeTimeoutRef.current);
    }

    setNotice(message);
    noticeTimeoutRef.current = window.setTimeout(() => {
      setNotice("");
      noticeTimeoutRef.current = null;
    }, 3500);
  }

  function addCourse(course: Omit<Course, "id">) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      courses: [...current.courses, { ...course, id: createId() }],
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Course added to your workspace." : "Course added for this session, but could not be saved on this device.");
  }

  function addSession(session: Omit<ClassSession, "id">): boolean {
    if (hasTimeConflict(workspace.sessions, session)) {
      return false;
    }

    const isSaved = updateWorkspace((current) => ({
      ...current,
      sessions: [...current.sessions, { ...session, id: createId() }],
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Class added to your timetable." : "Class added for this session, but could not be saved on this device.");
    return true;
  }

  function removeSession(sessionId: string) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      sessions: current.sessions.filter((session) => session.id !== sessionId),
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Class removed." : "Class removed for this session, but the change could not be saved.");
  }

  function saveAttendance(record: Omit<AttendanceRecord, "id">) {
    const isSaved = updateWorkspace((current) => {
      const existing = current.attendance.find(
        (item) => item.sessionId === record.sessionId && item.date === record.date,
      );

      if (existing) {
        return {
          ...current,
          attendance: current.attendance.map((item) =>
            item.id === existing.id ? { ...item, status: record.status } : item,
          ),
        };
      }

      return {
        ...current,
        attendance: [...current.attendance, { ...record, id: createId() }],
      };
    });
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Attendance saved." : "Attendance updated for this session, but could not be saved on this device.");
  }

  function addExam(exam: Omit<Exam, "id">) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      exams: [...current.exams, { ...exam, id: createId() }],
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Exam added to your calendar." : "Exam added for this session, but could not be saved on this device.");
  }

  function removeExam(examId: string) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      exams: current.exams.filter((exam) => exam.id !== examId),
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Exam removed." : "Exam removed for this session, but could not be saved on this device.");
  }

  function addHabit(title: string) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      habits: [
        ...current.habits,
        { id: createId(), title, createdAt: new Date().toISOString(), completedDates: [] },
      ],
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Habit added." : "Habit added for this session, but could not be saved on this device.");
  }

  function toggleHabit(habitId: string) {
    const todayDate = getLocalDateValue();
    const isSaved = updateWorkspace((current) => ({
      ...current,
      habits: current.habits.map((habit) => {
        if (habit.id !== habitId) return habit;
        const isComplete = habit.completedDates.includes(todayDate);
        return {
          ...habit,
          completedDates: isComplete
            ? habit.completedDates.filter((date) => date !== todayDate)
            : [...habit.completedDates, todayDate],
        };
      }),
    }));
    setIsWorkspaceSaved(isSaved);
  }

  function removeHabit(habitId: string) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      habits: current.habits.filter((habit) => habit.id !== habitId),
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Habit removed." : "Habit removed for this session, but could not be saved on this device.");
  }

  function addTask(task: Omit<StudyTask, "id" | "completed">) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      tasks: [...current.tasks, { ...task, id: createId(), completed: false }],
    }));
    setIsWorkspaceSaved(isSaved);
    showNotice(isSaved ? "Study task added." : "Task added for this session, but could not be saved on this device.");
  }

  function toggleTask(taskId: string) {
    const isSaved = updateWorkspace((current) => ({
      ...current,
      tasks: current.tasks.map((task) =>
        task.id === taskId ? { ...task, completed: !task.completed } : task,
      ),
    }));
    setIsWorkspaceSaved(isSaved);
  }

  return (
    <main className="app-shell">
      <aside className="sidebar">
        <Link className="brand" href="/" aria-label="Class Clock home">
          <span className="brand-symbol">cc</span>
          <span className="brand-name">class<span>clock</span></span>
        </Link>

        <div className="sidebar-label">YOUR SPACE</div>
        <nav className="main-nav" aria-label="Student workspace">
          {NAVIGATION.map((item) => (
            <button
              className={activeSection === item.id ? "nav-item active" : "nav-item"}
              key={item.id}
              type="button"
              onClick={() => setActiveSection(item.id)}
              aria-current={activeSection === item.id ? "page" : undefined}
            >
              <span className="nav-icon" aria-hidden="true">{item.icon}</span>
              <span>{item.label}</span>
              {item.id === "planner" && workspace.tasks.some((task) => !task.completed) ? (
                <span className="nav-count">{workspace.tasks.filter((task) => !task.completed).length}</span>
              ) : null}
            </button>
          ))}
        </nav>

        <div className="sidebar-bottom">
          <div className="sidebar-tip">
            <span className="tip-icon" aria-hidden="true">✳</span>
            <p>Small steps, steady progress.</p>
            <span>Your academic day starts here.</span>
          </div>
          <div className="profile-row">
            <div className="avatar" aria-hidden="true">S</div>
            <div>
              <strong>Student workspace</strong>
              <span>Personal planner</span>
            </div>
          </div>
        </div>
      </aside>

      <section className="main-area">
        <header className="topbar">
          <div className="breadcrumb">Workspace <span>/</span> {NAVIGATION.find((item) => item.id === activeSection)?.label}</div>
          <div className="topbar-right">
            <span className={isWorkspaceSaved ? "local-badge" : "local-badge local-badge-warning"}><span /> {isWorkspaceSaved ? "Saved on this device" : "Changes not saved"}</span>
            <div className="avatar avatar-small" aria-hidden="true">S</div>
          </div>
        </header>

        <div className="content-area">
          {activeSection === "overview" ? (
            <OverviewSection
              greeting={greeting}
              todayLabel={todayLabel}
              courses={workspace.courses}
              sessions={todaysSessions}
              tasks={upcomingTasks}
              pendingTaskCount={workspace.tasks.filter((task) => !task.completed).length}
              completedTaskCount={workspace.tasks.filter((task) => task.completed).length}
              onNavigate={setActiveSection}
              onToggleTask={toggleTask}
            />
          ) : null}

          {activeSection === "timetable" ? (
            <TimetableSection
              sessions={workspace.sessions}
              courses={workspace.courses}
              onAddSession={addSession}
              onRemoveSession={removeSession}
            />
          ) : null}

          {activeSection === "attendance" ? (
            <AttendanceSection
              courses={workspace.courses}
              sessions={workspace.sessions}
              records={workspace.attendance}
              onSaveAttendance={saveAttendance}
              onNavigate={setActiveSection}
            />
          ) : null}

          {activeSection === "exams" ? (
            <ExamSection
              courses={workspace.courses}
              exams={workspace.exams}
              onAddExam={addExam}
              onRemoveExam={removeExam}
              onNavigate={setActiveSection}
            />
          ) : null}

          {activeSection === "courses" ? (
            <CoursesSection courses={workspace.courses} onAddCourse={addCourse} />
          ) : null}

          {activeSection === "focus" ? <FocusTimerSection /> : null}

          {activeSection === "habits" ? (
            <HabitsSection
              habits={workspace.habits}
              onAddHabit={addHabit}
              onToggleHabit={toggleHabit}
              onRemoveHabit={removeHabit}
            />
          ) : null}

          {activeSection === "planner" ? (
            <PlannerSection
              tasks={workspace.tasks}
              onAddTask={addTask}
              onToggleTask={toggleTask}
            />
          ) : null}
        </div>

        <footer className="main-footer">
          <span>CLASS CLOCK</span>
          <span>Your time. Your goals. Your pace.</span>
        </footer>
      </section>

      {notice ? <div className="toast" role="status">{notice}</div> : null}
    </main>
  );
}

type OverviewProps = {
  greeting: string;
  todayLabel: string;
  courses: Course[];
  sessions: ClassSession[];
  tasks: StudyTask[];
  pendingTaskCount: number;
  completedTaskCount: number;
  onNavigate: (section: NavigationSection) => void;
  onToggleTask: (taskId: string) => void;
};

function OverviewSection({
  greeting,
  todayLabel,
  courses,
  sessions,
  tasks,
  pendingTaskCount,
  completedTaskCount,
  onNavigate,
  onToggleTask,
}: OverviewProps) {

  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">YOUR STUDENT SPACE</p>
          <h1>{greeting}. <span>Let&apos;s make today count.</span></h1>
          <p className="heading-subtitle">{todayLabel || "Your academic day, organised."}</p>
        </div>
        <button className="button button-primary" type="button" onClick={() => onNavigate("timetable")}>
          <span aria-hidden="true">＋</span> Add a class
        </button>
      </div>

      <div className="welcome-banner">
        <div className="welcome-copy">
          <span className="banner-kicker">A LITTLE MORE CLARITY. A LOT MORE CONTROL.</span>
          <h2>Your semester, in one place.</h2>
          <p>Keep your classes, courses and study plans organised so you can focus on what matters.</p>
          <button className="banner-link" type="button" onClick={() => onNavigate("courses")}>
            Set up your courses <span aria-hidden="true">↗</span>
          </button>
        </div>
        <div className="banner-art" aria-hidden="true">
          <div className="art-circle art-circle-one" />
          <div className="art-circle art-circle-two" />
          <div className="art-clock">
            <span className="art-clock-hand art-hour" />
            <span className="art-clock-hand art-minute" />
            <span className="art-clock-pin" />
          </div>
          <span className="art-star">✳</span>
        </div>
      </div>

      <div className="stat-grid">
        <StatCard label="My courses" value={String(courses.length).padStart(2, "0")} detail="Courses in this semester" icon="▤" />
        <StatCard label="Classes today" value={String(sessions.length).padStart(2, "0")} detail="On your timetable" icon="▦" />
        <StatCard label="Study tasks" value={String(pendingTaskCount).padStart(2, "0")} detail="Tasks still to do" icon="✓" />
        <StatCard label="Completed" value={String(completedTaskCount).padStart(2, "0")} detail="Tasks checked off" icon="✳" />
      </div>

      <div className="overview-grid">
        <section className="panel schedule-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">STAY ONE STEP AHEAD</p>
              <h2>Today&apos;s classes</h2>
            </div>
            <button className="text-button" type="button" onClick={() => onNavigate("timetable")}>Full timetable ↗</button>
          </div>
          {sessions.length ? (
            <div className="today-list">
              {sessions.map((session) => {
                const course = courses.find((item) => item.id === session.courseId);
                return (
                  <div className="today-class" key={session.id}>
                    <div className="class-time">
                      <strong>{formatTime(session.startTime)}</strong>
                      <span>{formatTime(session.endTime)}</span>
                    </div>
                    <div className="class-color" />
                    <div className="class-details">
                      <strong>{course?.code ?? "Course removed"}</strong>
                      <span>{course?.title ?? "This course is no longer in your list"}</span>
                      <small>{session.room || "Room not set"}</small>
                    </div>
                  </div>
                );
              })}
            </div>
          ) : (
            <EmptyState
              icon="◷"
              title="Your day is open."
              description="Add your classes to see what your day looks like."
              action="Add your first class"
              onAction={() => onNavigate("timetable")}
            />
          )}
        </section>

        <section className="panel tasks-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">KEEP MOVING FORWARD</p>
              <h2>Study tasks</h2>
            </div>
            <button className="text-button" type="button" onClick={() => onNavigate("planner")}>View all ↗</button>
          </div>
          {tasks.length ? (
            <div className="task-list compact-task-list">
              {tasks.map((task) => (
                <TaskRow key={task.id} task={task} onToggle={onToggleTask} />
              ))}
            </div>
          ) : (
            <EmptyState
              icon="✳"
              title="Nothing pending."
              description="Add a study task or assignment deadline when you&apos;re ready."
              action="Open study planner"
              onAction={() => onNavigate("planner")}
            />
          )}
        </section>
      </div>
    </>
  );
}

function StatCard({
  label,
  value,
  detail,
  icon,
}: {
  label: string;
  value: string;
  detail: string;
  icon: string;
}) {
  return (
    <article className="stat-card">
      <div className="stat-top"><span>{label}</span><span className="stat-icon" aria-hidden="true">{icon}</span></div>
      <strong>{value}</strong>
      <small>{detail}</small>
    </article>
  );
}

function EmptyState({
  icon,
  title,
  description,
  action,
  onAction,
}: {
  icon: string;
  title: string;
  description: string;
  action: string;
  onAction: () => void;
}) {
  return (
    <div className="empty-state">
      <span className="empty-icon" aria-hidden="true">{icon}</span>
      <h3>{title}</h3>
      <p>{description}</p>
      <button className="text-button" type="button" onClick={onAction}>{action} ↗</button>
    </div>
  );
}

function TimetableSection({
  sessions,
  courses,
  onAddSession,
  onRemoveSession,
}: {
  sessions: ClassSession[];
  courses: Course[];
  onAddSession: (session: Omit<ClassSession, "id">) => boolean;
  onRemoveSession: (sessionId: string) => void;
}) {
  const [isFormOpen, setIsFormOpen] = useState(false);
  const [courseId, setCourseId] = useState("");
  const [weekday, setWeekday] = useState<Weekday>(1);
  const [startTime, setStartTime] = useState("09:00");
  const [endTime, setEndTime] = useState("10:00");
  const [room, setRoom] = useState("");
  const [error, setError] = useState("");

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");

    if (!courseId) {
      setError("Add a course before scheduling a class.");
      return;
    }

    if (endTime <= startTime) {
      setError("The end time must be later than the start time.");
      return;
    }

    const saved = onAddSession({ courseId, weekday, startTime, endTime, room: room.trim() });
    if (!saved) {
      setError("This time overlaps another class on the selected day.");
      return;
    }

    setIsFormOpen(false);
    setRoom("");
  }

  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">MAKE TIME FOR WHAT MATTERS</p>
          <h1>Your timetable<span>.</span></h1>
          <p className="heading-subtitle">Build a weekly view that works around your classes.</p>
        </div>
        <button className="button button-primary" type="button" onClick={() => setIsFormOpen((open) => !open)}>
          <span aria-hidden="true">＋</span> Add class
        </button>
      </div>

      {isFormOpen ? (
        <form className="form-panel" onSubmit={handleSubmit}>
          <div className="form-heading"><div><p className="eyebrow">NEW TIMETABLE ENTRY</p><h2>Add a class</h2></div><button className="close-button" type="button" onClick={() => setIsFormOpen(false)} aria-label="Close form">×</button></div>
          {courses.length ? (
            <div className="form-grid">
              <label>Course<select required value={courseId} onChange={(event) => setCourseId(event.target.value)}><option value="">Choose a course</option>{courses.map((course) => <option value={course.id} key={course.id}>{course.code} — {course.title}</option>)}</select></label>
              <label>Day<select value={weekday} onChange={(event) => setWeekday(Number(event.target.value) as Weekday)}>{WEEKDAYS.map((day) => <option value={day.value} key={day.value}>{day.full}</option>)}</select></label>
              <label>Starts<input required type="time" value={startTime} onChange={(event) => setStartTime(event.target.value)} /></label>
              <label>Ends<input required type="time" value={endTime} onChange={(event) => setEndTime(event.target.value)} /></label>
              <label className="field-wide">Room or venue<input maxLength={80} value={room} onChange={(event) => setRoom(event.target.value)} placeholder="e.g. Lecture hall 2" /></label>
            </div>
          ) : (
            <p className="form-hint">You need to add a course before creating a timetable entry. Open My courses to add one.</p>
          )}
          {error ? <p className="form-error" role="alert">{error}</p> : null}
          <div className="form-actions"><button className="button button-secondary" type="button" onClick={() => setIsFormOpen(false)}>Cancel</button><button className="button button-primary" type="submit" disabled={!courses.length}>Save class</button></div>
        </form>
      ) : null}

      <div className="timetable-list">
        {WEEKDAYS.map((day) => {
          const daySessions = sortSessions(sessions).filter((session) => session.weekday === day.value);
          return (
            <section className="day-card" key={day.value}>
              <div className="day-heading"><span>{day.short}</span><small>{daySessions.length} {daySessions.length === 1 ? "class" : "classes"}</small></div>
              {daySessions.length ? (
                <div className="day-entries">
                  {daySessions.map((session) => {
                    const course = courses.find((item) => item.id === session.courseId);
                    return (
                      <article className="timetable-entry" key={session.id}>
                        <div className="entry-time"><strong>{formatTime(session.startTime)}</strong><span>{formatTime(session.endTime)}</span></div>
                        <div className="entry-main"><strong>{course?.code ?? "Course removed"}</strong><span>{course?.title ?? "Update this timetable entry"}</span><small>{session.room || "Venue not set"}</small></div>
                        <button className="icon-button delete-entry" type="button" onClick={() => onRemoveSession(session.id)} aria-label={`Remove ${course?.code ?? "class"} on ${day.full}`}>×</button>
                      </article>
                    );
                  })}
                </div>
              ) : <p className="day-empty">No classes planned</p>}
            </section>
          );
        })}
      </div>
    </>
  );
}

function CoursesSection({
  courses,
  onAddCourse,
}: {
  courses: Course[];
  onAddCourse: (course: Omit<Course, "id">) => void;
}) {
  const [isFormOpen, setIsFormOpen] = useState(false);
  const [code, setCode] = useState("");
  const [title, setTitle] = useState("");
  const [units, setUnits] = useState("3");
  const [error, setError] = useState("");

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const normalizedCode = code.trim().toUpperCase();
    const normalizedTitle = title.trim();
    const parsedUnits = Number(units);

    if (!normalizedCode || !normalizedTitle || !Number.isInteger(parsedUnits) || parsedUnits < 1 || parsedUnits > 12) {
      setError("Enter a course code, course title and a unit value between 1 and 12.");
      return;
    }

    if (courses.some((course) => course.code.toUpperCase() === normalizedCode)) {
      setError("A course with this code is already in your list.");
      return;
    }

    onAddCourse({ code: normalizedCode, title: normalizedTitle, units: parsedUnits });
    setCode("");
    setTitle("");
    setUnits("3");
    setError("");
    setIsFormOpen(false);
  }

  return (
    <>
      <div className="page-heading">
        <div><p className="eyebrow">KNOW WHAT YOU&apos;RE WORKING TOWARDS</p><h1>My courses<span>.</span></h1><p className="heading-subtitle">Keep the details of your semester close.</p></div>
        <button className="button button-primary" type="button" onClick={() => setIsFormOpen((open) => !open)}><span aria-hidden="true">＋</span> Add course</button>
      </div>

      {isFormOpen ? (
        <form className="form-panel" onSubmit={handleSubmit}>
          <div className="form-heading"><div><p className="eyebrow">COURSE DETAILS</p><h2>Add a course</h2></div><button className="close-button" type="button" onClick={() => setIsFormOpen(false)} aria-label="Close form">×</button></div>
          <div className="form-grid">
            <label>Course code<input required maxLength={20} value={code} onChange={(event) => setCode(event.target.value)} placeholder="e.g. CSC 201" /></label>
            <label>Course units<input required type="number" min="1" max="12" step="1" value={units} onChange={(event) => setUnits(event.target.value)} /></label>
            <label className="field-wide">Course title<input required maxLength={100} value={title} onChange={(event) => setTitle(event.target.value)} placeholder="e.g. Data Structures" /></label>
          </div>
          {error ? <p className="form-error" role="alert">{error}</p> : null}
          <div className="form-actions"><button className="button button-secondary" type="button" onClick={() => setIsFormOpen(false)}>Cancel</button><button className="button button-primary" type="submit">Save course</button></div>
        </form>
      ) : null}

      {courses.length ? (
        <div className="course-grid">
          {courses.map((course, index) => (
            <article className="course-card" key={course.id}>
              <div className="course-card-top"><span className={`course-badge course-badge-${index % 4}`}>{course.code.slice(0, 2)}</span><span className="course-units">{course.units} units</span></div>
              <p className="course-code">{course.code}</p><h2>{course.title}</h2><p className="course-foot">Semester course</p>
            </article>
          ))}
        </div>
      ) : (
        <div className="panel large-empty"><EmptyState icon="▤" title="Your course list starts here." description="Add the courses you&apos;re taking this semester. You can then attach classes to each course in your timetable." action="Add your first course" onAction={() => setIsFormOpen(true)} /></div>
      )}
    </>
  );
}

function PlannerSection({
  tasks,
  onAddTask,
  onToggleTask,
}: {
  tasks: StudyTask[];
  onAddTask: (task: Omit<StudyTask, "id" | "completed">) => void;
  onToggleTask: (taskId: string) => void;
}) {
  const [isFormOpen, setIsFormOpen] = useState(false);
  const [title, setTitle] = useState("");
  const [dueDate, setDueDate] = useState("");
  const [error, setError] = useState("");
  const pendingTasks = tasks.filter((task) => !task.completed);
  const completedTasks = tasks.filter((task) => task.completed);

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!title.trim() || !dueDate) {
      setError("Add a task name and a due date.");
      return;
    }

    onAddTask({ title: title.trim(), dueDate });
    setTitle("");
    setDueDate("");
    setError("");
    setIsFormOpen(false);
  }

  return (
    <>
      <div className="page-heading">
        <div><p className="eyebrow">TURN PLANS INTO PROGRESS</p><h1>Study planner<span>.</span></h1><p className="heading-subtitle">Keep track of assignments, revision and the next thing to do.</p></div>
        <button className="button button-primary" type="button" onClick={() => setIsFormOpen((open) => !open)}><span aria-hidden="true">＋</span> Add task</button>
      </div>

      {isFormOpen ? (
        <form className="form-panel" onSubmit={handleSubmit}>
          <div className="form-heading"><div><p className="eyebrow">MAKE A PLAN</p><h2>New study task</h2></div><button className="close-button" type="button" onClick={() => setIsFormOpen(false)} aria-label="Close form">×</button></div>
          <div className="form-grid">
            <label className="field-wide">Task or assignment<input required maxLength={120} value={title} onChange={(event) => setTitle(event.target.value)} placeholder="e.g. Review lecture notes" /></label>
            <label>Due date<input required type="date" value={dueDate} onChange={(event) => setDueDate(event.target.value)} /></label>
          </div>
          {error ? <p className="form-error" role="alert">{error}</p> : null}
          <div className="form-actions"><button className="button button-secondary" type="button" onClick={() => setIsFormOpen(false)}>Cancel</button><button className="button button-primary" type="submit">Add to planner</button></div>
        </form>
      ) : null}

      <div className="planner-grid">
        <section className="panel planner-panel"><div className="panel-heading"><div><p className="eyebrow">YOUR NEXT STEPS</p><h2>To do <span className="count-pill">{pendingTasks.length}</span></h2></div></div>{pendingTasks.length ? <div className="task-list">{pendingTasks.map((task) => <TaskRow key={task.id} task={task} onToggle={onToggleTask} />)}</div> : <EmptyState icon="✓" title="You&apos;re all caught up." description="Add a task when there&apos;s something you want to work on." action="Create a task" onAction={() => setIsFormOpen(true)} />}</section>
        <section className="panel planner-panel"><div className="panel-heading"><div><p className="eyebrow">LOOK HOW FAR YOU&apos;VE COME</p><h2>Completed <span className="count-pill">{completedTasks.length}</span></h2></div></div>{completedTasks.length ? <div className="task-list">{completedTasks.map((task) => <TaskRow key={task.id} task={task} onToggle={onToggleTask} />)}</div> : <div className="completed-empty"><span aria-hidden="true">✳</span><p>Finished tasks will show up here.</p></div>}</section>
      </div>
    </>
  );
}

function TaskRow({
  task,
  onToggle,
}: {
  task: StudyTask;
  onToggle: (taskId: string) => void;
}) {
  const dueDate = new Date(`${task.dueDate}T00:00:00`);
  const dueLabel = Number.isNaN(dueDate.getTime())
    ? task.dueDate
    : new Intl.DateTimeFormat("en", { month: "short", day: "numeric" }).format(dueDate);

  return (
    <div className={task.completed ? "task-row completed" : "task-row"}>
      <label className="task-check">
        <input type="checkbox" checked={task.completed} onChange={() => onToggle(task.id)} />
        <span aria-hidden="true" />
        <span className="sr-only">{task.completed ? "Mark as not completed" : "Mark as completed"}: {task.title}</span>
      </label>
      <div className="task-copy"><strong>{task.title}</strong><span>Due {dueLabel}</span></div>
      <span className={task.completed ? "task-status done" : "task-status"}>{task.completed ? "Done" : "Pending"}</span>
    </div>
  );
}

function getLocalDateValue(): string {
  const date = new Date();
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function AttendanceSection({
  courses,
  sessions,
  records,
  onSaveAttendance,
  onNavigate,
}: {
  courses: Course[];
  sessions: ClassSession[];
  records: AttendanceRecord[];
  onSaveAttendance: (record: Omit<AttendanceRecord, "id">) => void;
  onNavigate: (section: NavigationSection) => void;
}) {
  const [sessionId, setSessionId] = useState(sessions[0]?.id ?? "");
  const [date, setDate] = useState(getLocalDateValue);
  const [status, setStatus] = useState<AttendanceStatus>("present");
  const [target, setTarget] = useState("75");
  const [error, setError] = useState("");

  const selectedSession = sessions.find((session) => session.id === sessionId);
  const targetValue = Number(target);
  const overall = calculateAttendanceSummary(records, targetValue);
  const courseSummaries = courses
    .map((course) => {
      const courseRecords = records.filter((record) => record.courseId === course.id);
      return {
        course,
        records: courseRecords,
        summary: calculateAttendanceSummary(courseRecords, targetValue),
      };
    })
    .filter((item) => item.records.length > 0);

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");

    if (!selectedSession) {
      setError("Add a class to your timetable before marking attendance.");
      return;
    }

    if (!/^\\d{4}-\\d{2}-\\d{2}$/.test(date) || Number.isNaN(new Date(`${date}T00:00:00`).getTime())) {
      setError("Choose a valid class date.");
      return;
    }

    const classDate = new Date(`${date}T00:00:00`);
    if (date > getLocalDateValue()) {
      setError("Attendance can only be marked for today or a previous class date.");
      return;
    }

    if (toWeekday(classDate) !== selectedSession.weekday) {
      setError("Choose a date that matches this class's scheduled weekday.");
      return;
    }

    onSaveAttendance({
      sessionId: selectedSession.id,
      courseId: selectedSession.courseId,
      date,
      status,
    });
  }

  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">KNOW WHERE YOU STAND</p>
          <h1>Attendance tracker<span>.</span></h1>
          <p className="heading-subtitle">Record each class and see how close you are to your attendance target.</p>
        </div>
        <label className="attendance-target-control">
          <span>Target attendance</span>
          <select value={target} onChange={(event) => setTarget(event.target.value)}>
            <option value="60">60%</option>
            <option value="65">65%</option>
            <option value="70">70%</option>
            <option value="75">75%</option>
            <option value="80">80%</option>
            <option value="85">85%</option>
            <option value="90">90%</option>
            <option value="95">95%</option>
            <option value="100">100%</option>
          </select>
        </label>
      </div>

      <section className="attendance-overview" aria-label="Overall attendance summary">
        <article className="attendance-score-card">
          <div className="attendance-score-copy">
            <p className="eyebrow">OVERALL ATTENDANCE</p>
            <strong>{overall.percentage}%</strong>
            <span>{overall.counted ? `${overall.present} attended out of ${overall.counted} counted classes` : "Mark your first class to start tracking."}</span>
          </div>
          <div
            className="attendance-ring"
            role="img"
            aria-label={`${overall.percentage} percent attendance`}
            style={{ "--attendance-value": `${overall.percentage}%` } as CSSProperties}
          >
            <span>{overall.percentage}%</span>
          </div>
        </article>
        <article className="attendance-stat-card"><span>Present</span><strong>{overall.present}</strong><small>Classes attended</small></article>
        <article className="attendance-stat-card"><span>Absent</span><strong>{overall.absent}</strong><small>Counts against target</small></article>
        <article className="attendance-stat-card"><span>Cancelled</span><strong>{overall.cancelled}</strong><small>Excluded from percentage</small></article>
      </section>

      <div className="attendance-workspace-grid">
        <section className="panel attendance-entry-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">QUICK UPDATE</p><h2>Mark a class</h2></div>
          </div>
          {sessions.length ? (
            <form className="attendance-form" onSubmit={handleSubmit}>
              <label>
                Class
                <select value={sessionId} onChange={(event) => setSessionId(event.target.value)} required>
                  {sessions.map((session) => {
                    const course = courses.find((item) => item.id === session.courseId);
                    return (
                      <option value={session.id} key={session.id}>
                        {course?.code ?? "Unknown course"} · {WEEKDAYS.find((day) => day.value === session.weekday)?.short ?? "Day"} · {session.startTime}
                      </option>
                    );
                  })}
                </select>
              </label>
              <label>
                Class date
                <input type="date" value={date} onChange={(event) => setDate(event.target.value)} required />
              </label>
              <label>
                Attendance status
                <select value={status} onChange={(event) => setStatus(event.target.value as AttendanceStatus)}>
                  <option value="present">Present</option>
                  <option value="absent">Absent</option>
                  <option value="cancelled">Cancelled</option>
                </select>
              </label>
              {error ? <p className="form-error" role="alert">{error}</p> : null}
              <button className="button button-primary" type="submit">Save attendance</button>
              <p className="form-hint">One record per class and date. Saving again updates the existing record instead of counting it twice.</p>
            </form>
          ) : (
            <EmptyState
              icon="◷"
              title="Your attendance starts with a timetable."
              description="Add your courses and weekly classes first. Then you can mark each class as present, absent or cancelled."
              action="Open timetable"
              onAction={() => onNavigate("timetable")}
            />
          )}
        </section>

        <section className="panel attendance-calculator-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">ATTENDANCE CALCULATOR</p><h2>Your safe limit</h2></div>
          </div>
          <div className="attendance-calculator-result">
            <strong>{overall.safeAbsences}</strong>
            <span>more {overall.safeAbsences === 1 ? "absence" : "absences"} within your {targetValue}% target</span>
          </div>
          <p className="calculator-note">
            {overall.counted === 0
              ? "No attendance has been recorded yet. Mark a class to get a useful recovery estimate."
              : overall.classesToAttend === null
                ? "A 100% target cannot be recovered after a missed class. Every remaining class must be attended to avoid falling further."
                : overall.classesToAttend > 0
                  ? `Attend the next ${overall.classesToAttend} classes in a row to reach your target again.`
                  : "Your current attendance is at or above your selected target."}
          </p>
          <p className="form-hint">Cancelled classes are excluded. This is an attendance estimate, not an academic grade or GPA calculation.</p>
        </section>
      </div>

      <section className="panel attendance-courses-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">BY COURSE</p><h2>Course attendance</h2></div>
        </div>
        {courseSummaries.length ? (
          <div className="attendance-course-list">
            {courseSummaries.map(({ course, summary }) => (
              <article className="attendance-course-row" key={course.id}>
                <div className="attendance-course-heading">
                  <div><strong>{course.code}</strong><span>{course.title}</span></div>
                  <strong>{summary.percentage}%</strong>
                </div>
                <div className="attendance-progress-track" role="progressbar" aria-label={`${course.code} attendance`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={summary.percentage}>
                  <span style={{ width: `${summary.percentage}%` }} />
                </div>
                <div className="attendance-course-meta">
                  <span>{summary.present} present</span>
                  <span>{summary.absent} absent</span>
                  <span>{summary.cancelled} cancelled</span>
                  <span>{summary.safeAbsences} safe absences left</span>
                </div>
              </article>
            ))}
          </div>
        ) : (
          <div className="completed-empty"><span aria-hidden="true">◷</span><p>Your course attendance will appear here after you mark a class.</p></div>
        )}
      </section>

      <section className="panel attendance-history-panel">
        <div className="panel-heading"><div><p className="eyebrow">RECENT RECORDS</p><h2>Attendance history</h2></div><span className="count-pill">{records.length}</span></div>
        {records.length ? (
          <div className="attendance-history-list">
            {[...records].sort((a, b) => b.date.localeCompare(a.date)).slice(0, 8).map((record) => {
              const course = courses.find((item) => item.id === record.courseId);
              return (
                <div className="attendance-history-row" key={record.id}>
                  <div><strong>{course?.code ?? "Course"}</strong><span>{new Intl.DateTimeFormat("en", { month: "short", day: "numeric", year: "numeric" }).format(new Date(`${record.date}T00:00:00`))}</span></div>
                  <span className={`attendance-status attendance-status-${record.status}`}>{record.status}</span>
                </div>
              );
            })}
          </div>
        ) : (
          <div className="completed-empty"><span aria-hidden="true">—</span><p>No attendance records yet.</p></div>
        )}
      </section>
    </>
  );
}

