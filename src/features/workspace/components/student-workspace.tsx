"use client";

import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties, type FormEvent } from "react";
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
  type PublishedTimetableEntry,
  type StudentWorkspaceData,
  type StudyTask,
  type Weekday,
} from "../types";
import { calculateAttendanceSummary, getAttendanceMonthGrid } from "../lib/attendance";
import { PublishedTimetableSection } from "./published-timetable-section";
import { ClassReminderPanel } from "./class-reminder-panel";
import { getCurrentHabitStreak, isHabitCompletedOn } from "../lib/habits";
import { getExamCountdownLabel } from "../lib/exams";
import { formatTime, hasTimeConflict, sortSessions, toWeekday } from "../lib/schedule";
import { readWorkspace, isWorkspaceData, WORKSPACE_STORAGE_KEY, LEGACY_V2_STORAGE_KEY, LEGACY_WORKSPACE_STORAGE_KEY } from "../lib/workspace-storage";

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
  { id: "planner", label: "Assignments", icon: "✓" },
];

function createId(): string {
  return globalThis.crypto.randomUUID();
}

const workspaceListeners = new Set<() => void>();
let cachedWorkspace: StudentWorkspaceData = EMPTY_WORKSPACE;

function getWorkspaceSnapshot(): StudentWorkspaceData {
  return cachedWorkspace;
}

function subscribeToWorkspace(onChange: () => void): () => void {
  workspaceListeners.add(onChange);
  return () => workspaceListeners.delete(onChange);
}

function replaceWorkspace(workspace: StudentWorkspaceData): void {
  cachedWorkspace = workspace;
  workspaceListeners.forEach((listener) => listener());
}

function updateWorkspace(
  updater: (current: StudentWorkspaceData) => StudentWorkspaceData,
): StudentWorkspaceData {
  const nextWorkspace = updater(cachedWorkspace);
  replaceWorkspace(nextWorkspace);
  return nextWorkspace;
}

function getServerWorkspaceSnapshot(): StudentWorkspaceData {
  return EMPTY_WORKSPACE;
}

function subscribeToClock(onChange: () => void): () => void {
  const intervalId = window.setInterval(() => {
    clockSnapshot = Date.now();
    onChange();
  }, 60_000);
  return () => window.clearInterval(intervalId);
}

let clockSnapshot = Date.now();

function getClockSnapshot(): number {
  return clockSnapshot;
}

function getServerClockSnapshot(): number {
  return 0;
}

export function StudentWorkspace() {
  const workspace = useSyncExternalStore(
    subscribeToWorkspace,
    getWorkspaceSnapshot,
    getServerWorkspaceSnapshot,
  );
  const [activeSection, setActiveSection] = useState<NavigationSection>("overview");
  const [publishedEntries, setPublishedEntries] = useState<PublishedTimetableEntry[]>([]);
  const handlePublishedEntriesChange = useCallback((entries: PublishedTimetableEntry[]) => {
    setPublishedEntries(entries);
  }, []);
  const [notice, setNotice] = useState("");
  const noticeTimeoutRef = useRef<number | null>(null);
  const [isWorkspaceLoaded, setIsWorkspaceLoaded] = useState(false);
  const [workspaceLoadFailed, setWorkspaceLoadFailed] = useState(false);
  const [isWorkspaceSaved, setIsWorkspaceSaved] = useState(false);
  const [isWorkspaceSaving, setIsWorkspaceSaving] = useState(false);
  const saveQueueRef = useRef<Promise<void>>(Promise.resolve());
  const saveRevisionRef = useRef(0);

  const showNotice = useCallback((message: string) => {
    if (noticeTimeoutRef.current !== null) {
      window.clearTimeout(noticeTimeoutRef.current);
    }

    setNotice(message);
    noticeTimeoutRef.current = window.setTimeout(() => {
      setNotice("");
      noticeTimeoutRef.current = null;
    }, 3500);
  }, []);

  useEffect(() => {
    return () => {
      if (noticeTimeoutRef.current !== null) {
        window.clearTimeout(noticeTimeoutRef.current);
      }
    };
  }, []);

  useEffect(() => {
    let cancelled = false;

    async function loadCloudWorkspace() {
      try {
        const response = await fetch("/api/student-workspace", { cache: "no-store" });
        if (!response.ok) throw new Error("Workspace request failed.");

        const payload: unknown = await response.json();
        if (
          typeof payload !== "object" ||
          payload === null ||
          !("workspace" in payload) ||
          !isWorkspaceData(payload.workspace) ||
          !("exists" in payload) ||
          typeof payload.exists !== "boolean"
        ) {
          throw new Error("Workspace response was invalid.");
        }

        let workspace = payload.workspace;
        let synced = true;

        if (!payload.exists) {
          let legacyWorkspace = EMPTY_WORKSPACE;
          try {
            legacyWorkspace = readWorkspace(window.localStorage);
          } catch {
            // Private browsing/storage restrictions should not block cloud access.
          }

          const hasLegacyData =
            legacyWorkspace.courses.length > 0 ||
            legacyWorkspace.sessions.length > 0 ||
            legacyWorkspace.tasks.length > 0 ||
            legacyWorkspace.attendance.length > 0 ||
            legacyWorkspace.exams.length > 0 ||
            legacyWorkspace.habits.length > 0 ||
            (legacyWorkspace.attendanceTarget ?? 75) !== 75 ||
            Object.keys(legacyWorkspace.courseAttendanceTargets ?? {}).length > 0;
          if (hasLegacyData) {
            workspace = legacyWorkspace;
            const migrationResponse = await fetch("/api/student-workspace", {
              method: "PUT",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({ workspace: legacyWorkspace }),
            });

            synced = migrationResponse.ok;
            if (synced) {
              for (const key of [WORKSPACE_STORAGE_KEY, LEGACY_V2_STORAGE_KEY, LEGACY_WORKSPACE_STORAGE_KEY]) {
                try {
                  window.localStorage.removeItem(key);
                } catch {
                  // The cloud copy is authoritative after a successful import.
                }
              }
            }
          }
        }

        if (cancelled) return;
        replaceWorkspace(workspace);
        setWorkspaceLoadFailed(false);
        setIsWorkspaceLoaded(true);
        setIsWorkspaceSaved(synced);
        if (!synced) showNotice("Your previous workspace is loaded, but its cloud import failed. Use Retry sync when your connection is stable.");
      } catch {
        if (cancelled) return;
        setWorkspaceLoadFailed(true);
        setIsWorkspaceSaved(false);
        showNotice("Your cloud workspace could not be loaded. Retry the connection before making changes.");
      }
    }

    void loadCloudWorkspace();
    return () => {
      cancelled = true;
    };
  }, [showNotice]);
  const currentTime = useSyncExternalStore(
    subscribeToClock,
    getClockSnapshot,
    getServerClockSnapshot,
  );
  const currentDate = new Date(currentTime);
  const todayLabel = currentTime === 0
    ? "Your academic day, organised."
    : new Intl.DateTimeFormat("en", {
        weekday: "long",
        month: "long",
        day: "numeric",
      }).format(currentDate);
  const hour = currentDate.getHours();
  const greeting = currentTime === 0
    ? "Welcome"
    : hour < 12
      ? "Good morning"
      : hour < 17
        ? "Good afternoon"
        : "Good evening";
  const today = currentTime === 0 ? 1 : toWeekday(currentDate);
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

  const attendanceSessions = useMemo(() => {
    const officialSessions: ClassSession[] = publishedEntries.flatMap((entry) => {
      const weekday = entry.dayOfWeek === 0 ? 7 : entry.dayOfWeek;
      if (!Number.isInteger(weekday) || weekday < 1 || weekday > 7) return [];
      return [{
        id: entry.id,
        courseId: entry.courseId,
        weekday: weekday as Weekday,
        startTime: entry.startsAt.slice(0, 5),
        endTime: entry.endsAt.slice(0, 5),
        room: entry.venue ?? "",
        classId: entry.classId,
        source: "official" as const,
        occurrenceKey: `${entry.classId}:${entry.dayOfWeek}:${entry.startsAt.slice(0, 5)}`,
      }];
    });
    return officialSessions.length ? officialSessions : workspace.sessions;
  }, [publishedEntries, workspace.sessions]);

  const attendanceCourses = useMemo(() => {
    const byId = new Map(workspace.courses.map((course) => [course.id, course]));
    for (const entry of publishedEntries) {
      if (!byId.has(entry.courseId)) {
        byId.set(entry.courseId, {
          id: entry.courseId,
          code: entry.courseCode,
          title: entry.courseTitle,
          units: 1,
        });
      }
    }
    return [...byId.values()];
  }, [publishedEntries, workspace.courses]);

  function saveWorkspaceChange(
    updater: (current: StudentWorkspaceData) => StudentWorkspaceData,
    successMessage?: string,
  ) {
    const nextWorkspace = updateWorkspace(updater);
    const revision = ++saveRevisionRef.current;
    setIsWorkspaceSaving(true);
    setIsWorkspaceSaved(false);

    saveQueueRef.current = saveQueueRef.current
      .catch(() => undefined)
      .then(async () => {
        const response = await fetch("/api/student-workspace", {
          method: "PUT",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ workspace: nextWorkspace }),
        });
        if (!response.ok) throw new Error("Workspace sync failed.");

        if (revision === saveRevisionRef.current) {
          setIsWorkspaceSaving(false);
          setIsWorkspaceSaved(true);
          if (successMessage) showNotice(successMessage);
        }
      })
      .catch(() => {
        if (revision === saveRevisionRef.current) {
          setIsWorkspaceSaving(false);
          setIsWorkspaceSaved(false);
          showNotice("Changes are not synced to the cloud. Check your connection and retry.");
        }
      });
  }

  function addCourse(course: Omit<Course, "id">) {
    saveWorkspaceChange((current) => ({
      ...current,
      courses: [...current.courses, { ...course, id: createId() }],
    }), "Course added to your workspace.");
  }

  function addSession(session: Omit<ClassSession, "id">): boolean {
    if (hasTimeConflict(workspace.sessions, session)) return false;

    saveWorkspaceChange((current) => ({
      ...current,
      sessions: [...current.sessions, { ...session, id: createId() }],
    }), "Class added to your timetable.");
    return true;
  }

  function removeSession(sessionId: string) {
    saveWorkspaceChange((current) => ({
      ...current,
      sessions: current.sessions.filter((session) => session.id !== sessionId),
    }), "Class removed.");
  }

  function saveAttendance(record: Omit<AttendanceRecord, "id">) {
    saveWorkspaceChange((current) => {
      const existing = current.attendance.find((item) => {
        if (item.date !== record.date) return false;
        if (record.occurrenceKey && item.occurrenceKey) {
          return item.occurrenceKey === record.occurrenceKey;
        }
        return item.sessionId === record.sessionId;
      });

      if (existing) {
        return {
          ...current,
          attendance: current.attendance.map((item) =>
            item.id === existing.id ? { ...item, ...record } : item,
          ),
        };
      }

      return {
        ...current,
        attendance: [...current.attendance, { ...record, id: createId() }],
      };
    }, "Attendance saved.");
  }

  function setAttendanceTarget(target: number) {
    saveWorkspaceChange(
      (current) => ({ ...current, attendanceTarget: target }),
      "Overall attendance target saved.",
    );
  }

  function setCourseAttendanceTarget(courseId: string, target: number | null) {
    saveWorkspaceChange((current) => {
      const nextTargets = { ...(current.courseAttendanceTargets ?? {}) };
      if (target === null) {
        delete nextTargets[courseId];
      } else {
        nextTargets[courseId] = target;
      }
      return { ...current, courseAttendanceTargets: nextTargets };
    }, "Course attendance target saved.");
  }

  function addExam(exam: Omit<Exam, "id">) {
    saveWorkspaceChange((current) => ({
      ...current,
      exams: [...current.exams, { ...exam, id: createId() }],
    }), "Exam added to your calendar.");
  }

  function removeExam(examId: string) {
    saveWorkspaceChange((current) => ({
      ...current,
      exams: current.exams.filter((exam) => exam.id !== examId),
    }), "Exam removed.");
  }

  function addHabit(title: string) {
    saveWorkspaceChange((current) => ({
      ...current,
      habits: [
        ...current.habits,
        { id: createId(), title, createdAt: new Date().toISOString(), completedDates: [] },
      ],
    }), "Habit added.");
  }

  function toggleHabit(habitId: string) {
    const todayDate = getLocalDateValue();
    saveWorkspaceChange((current) => ({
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
  }

  function removeHabit(habitId: string) {
    saveWorkspaceChange((current) => ({
      ...current,
      habits: current.habits.filter((habit) => habit.id !== habitId),
    }), "Habit removed.");
  }

  function addTask(task: Omit<StudyTask, "id" | "completed">) {
    saveWorkspaceChange((current) => ({
      ...current,
      tasks: [...current.tasks, { ...task, id: createId(), completed: false }],
    }), "Study task added.");
  }

  function toggleTask(taskId: string) {
    saveWorkspaceChange((current) => ({
      ...current,
      tasks: current.tasks.map((task) =>
        task.id === taskId ? { ...task, completed: !task.completed } : task,
      ),
    }));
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
              disabled={!isWorkspaceLoaded}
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
            <span className={isWorkspaceSaved ? "local-badge" : "local-badge local-badge-warning"}><span /> {workspaceLoadFailed ? "Cloud unavailable" : !isWorkspaceLoaded ? "Connecting to cloud" : isWorkspaceSaving ? "Syncing changes" : isWorkspaceSaved ? "Cloud synced" : "Sync issue"}</span>
            {workspaceLoadFailed ? (
              <button className="sync-retry-button" type="button" onClick={() => window.location.reload()}>Retry connection</button>
            ) : isWorkspaceLoaded && !isWorkspaceSaved && !isWorkspaceSaving ? (
              <button className="sync-retry-button" type="button" onClick={() => saveWorkspaceChange((current) => current, "Workspace synced.")}>Retry sync</button>
            ) : null}
            <div className="avatar avatar-small" aria-hidden="true">S</div>
          </div>
        </header>

        <div className="content-area">
          {!isWorkspaceLoaded ? (
            <div className="workspace-loading" role="status">{workspaceLoadFailed ? "Your secure workspace could not be reached. Retry the connection to continue." : "Connecting to your secure workspace…"}</div>
          ) : (
            <>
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

          <PublishedTimetableSection
            active={activeSection === "timetable"}
            onEntriesChange={handlePublishedEntriesChange}
          />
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
              courses={attendanceCourses}
              sessions={attendanceSessions}
              records={workspace.attendance}
              attendanceTarget={workspace.attendanceTarget ?? 75}
              courseAttendanceTargets={workspace.courseAttendanceTargets ?? {}}
              onSaveAttendance={saveAttendance}
              onSetAttendanceTarget={setAttendanceTarget}
              onSetCourseAttendanceTarget={setCourseAttendanceTarget}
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
              now={currentTime}
            />
          ) : null}

          {activeSection === "courses" ? (
            <CoursesSection courses={workspace.courses} onAddCourse={addCourse} />
          ) : null}

          <FocusTimerSection hidden={activeSection !== "focus"} />

          {activeSection === "habits" ? (
            <HabitsSection
              habits={workspace.habits}
              onAddHabit={addHabit}
              onToggleHabit={toggleHabit}
              onRemoveHabit={removeHabit}
              now={currentTime}
            />
          ) : null}

          {activeSection === "planner" ? (
            <PlannerSection
              tasks={workspace.tasks}
              onAddTask={addTask}
              onToggleTask={toggleTask}
            />
          ) : null}

          <ClassReminderPanel
            hidden={activeSection !== "overview"}
            entries={publishedEntries}
            sessions={workspace.sessions}
            courses={workspace.courses}
            now={currentTime}
          />

            </>
          )}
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
          <p>Keep your classes, courses, assignments and deadlines organised in one place.</p>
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
  const [expandedSessionId, setExpandedSessionId] = useState<string | null>(null);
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
          <h1>Personal schedule<span>.</span></h1>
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
                    const isExpanded = expandedSessionId === session.id;
                    const [startHour, startMinute] = session.startTime.split(":").map(Number);
                    const [endHour, endMinute] = session.endTime.split(":").map(Number);
                    const durationMinutes = (endHour * 60 + endMinute) - (startHour * 60 + startMinute);
                    return (
                      <article className={`timetable-entry${isExpanded ? " is-expanded" : ""}`} key={session.id}>
                        <button
                          className="entry-expand"
                          type="button"
                          aria-expanded={isExpanded}
                          aria-controls={`session-details-${session.id}`}
                          onClick={() => setExpandedSessionId(isExpanded ? null : session.id)}
                        >
                          <span className="entry-time"><strong>{formatTime(session.startTime)}</strong><span>{formatTime(session.endTime)}</span></span>
                          <span className="entry-main"><strong>{course?.code ?? "Course removed"}</strong><span>{course?.title ?? "Update this timetable entry"}</span><small>{session.room || "Venue not set"}</small></span>
                          <span className="entry-expand-mark" aria-hidden="true">{isExpanded ? "−" : "+"}</span>
                        </button>
                        <button className="icon-button delete-entry" type="button" onClick={() => onRemoveSession(session.id)} aria-label={`Remove ${course?.code ?? "class"} on ${day.full}`}>×</button>
                        <div className="entry-details" id={`session-details-${session.id}`} hidden={!isExpanded}>
                          <span><small>DAY</small><strong>{day.full}</strong></span>
                          <span><small>DURATION</small><strong>{durationMinutes} minutes</strong></span>
                          <span><small>VENUE</small><strong>{session.room || "Not set"}</strong></span>
                        </div>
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
        <div><p className="eyebrow">ASSIGNMENTS & DEADLINES</p><h1>Assignments & deadlines<span>.</span></h1><p className="heading-subtitle">Track coursework, submissions and due dates in one place.</p></div>
        <button className="button button-primary" type="button" onClick={() => setIsFormOpen((open) => !open)}><span aria-hidden="true">＋</span> Add assignment</button>
      </div>

      {isFormOpen ? (
        <form className="form-panel" onSubmit={handleSubmit}>
          <div className="form-heading"><div><p className="eyebrow">MAKE A PLAN</p><h2>New assignment</h2></div><button className="close-button" type="button" onClick={() => setIsFormOpen(false)} aria-label="Close form">×</button></div>
          <div className="form-grid">
            <label className="field-wide">Task or assignment<input required maxLength={120} value={title} onChange={(event) => setTitle(event.target.value)} placeholder="e.g. Review lecture notes" /></label>
            <label>Due date<input required type="date" value={dueDate} onChange={(event) => setDueDate(event.target.value)} /></label>
          </div>
          {error ? <p className="form-error" role="alert">{error}</p> : null}
          <div className="form-actions"><button className="button button-secondary" type="button" onClick={() => setIsFormOpen(false)}>Cancel</button><button className="button button-primary" type="submit">Save assignment</button></div>
        </form>
      ) : null}

      <div className="planner-grid">
        <section className="panel planner-panel"><div className="panel-heading"><div><p className="eyebrow">YOUR NEXT STEPS</p><h2>To do <span className="count-pill">{pendingTasks.length}</span></h2></div></div>{pendingTasks.length ? <div className="task-list">{pendingTasks.map((task) => <TaskRow key={task.id} task={task} onToggle={onToggleTask} />)}</div> : <EmptyState icon="✓" title="You&apos;re all caught up." description="Add a task when there&apos;s something you want to work on." action="Add an assignment" onAction={() => setIsFormOpen(true)} />}</section>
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

function getLocalDateValue(date = new Date()): string {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function AttendanceSection({
  courses,
  sessions,
  records,
  attendanceTarget,
  courseAttendanceTargets,
  onSaveAttendance,
  onSetAttendanceTarget,
  onSetCourseAttendanceTarget,
  onNavigate,
}: {
  courses: Course[];
  sessions: ClassSession[];
  records: AttendanceRecord[];
  attendanceTarget: number;
  courseAttendanceTargets: Record<string, number>;
  onSaveAttendance: (record: Omit<AttendanceRecord, "id">) => void;
  onSetAttendanceTarget: (target: number) => void;
  onSetCourseAttendanceTarget: (courseId: string, target: number | null) => void;
  onNavigate: (section: NavigationSection) => void;
}) {
  const [sessionId, setSessionId] = useState(sessions[0]?.id ?? "");
  const [date, setDate] = useState(getLocalDateValue);
  const [status, setStatus] = useState<AttendanceStatus>("present");
  const [error, setError] = useState("");
  const [calendarMonth, setCalendarMonth] = useState(() => getLocalDateValue().slice(0, 7));

  const selectedSession = sessions.find((session) => session.id === sessionId) ?? sessions[0];
  const targetValue = Math.min(100, Math.max(1, attendanceTarget));
  const today = getLocalDateValue();
  const todayWeekday = toWeekday(new Date(`${today}T00:00:00`));
  const todaySessions = sessions
    .filter((session) => session.weekday === todayWeekday)
    .sort((first, second) => first.startTime.localeCompare(second.startTime));
  const overall = calculateAttendanceSummary(records, targetValue);
  const courseSummaries = courses
    .filter((course) =>
      sessions.some((session) => session.courseId === course.id) ||
      records.some((record) => record.courseId === course.id),
    )
    .map((course) => {
      const courseRecords = records.filter((record) => record.courseId === course.id);
      const target = courseAttendanceTargets[course.id] ?? targetValue;
      return {
        course,
        records: courseRecords,
        summary: calculateAttendanceSummary(courseRecords, target),
        target,
        usesOverallTarget: courseAttendanceTargets[course.id] === undefined,
      };
    });
  const calendarCells = getAttendanceMonthGrid(calendarMonth, records);
  const calendarLabel = new Intl.DateTimeFormat("en-NG", {
    month: "long",
    year: "numeric",
  }).format(new Date(`${calendarMonth}-01T00:00:00`));

  function findRecord(session: ClassSession, recordDate: string) {
    return records.find((record) => {
      if (record.date !== recordDate) return false;
      if (session.occurrenceKey && record.occurrenceKey) {
        return record.occurrenceKey === session.occurrenceKey;
      }
      return record.sessionId === session.id;
    });
  }

  function saveForSession(session: ClassSession, nextStatus: AttendanceStatus, recordDate: string) {
    onSaveAttendance({
      sessionId: session.id,
      courseId: session.courseId,
      date: recordDate,
      status: nextStatus,
      ...(session.classId ? { classId: session.classId } : {}),
      source: session.source ?? "personal",
      ...(session.occurrenceKey ? { occurrenceKey: session.occurrenceKey } : {}),
    });
  }

  function shiftCalendarMonth(offset: number) {
    const [year, month] = calendarMonth.split("-").map(Number);
    const next = new Date(year, month - 1 + offset, 1);
    setCalendarMonth(
      `${next.getFullYear()}-${String(next.getMonth() + 1).padStart(2, "0")}`,
    );
  }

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

    saveForSession(selectedSession, status, date);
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
          <select value={String(targetValue)} onChange={(event) => onSetAttendanceTarget(Number(event.target.value))}>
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

      <section className="panel attendance-today-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">ONE-TAP CHECK-IN</p><h2>Today&apos;s classes</h2></div>
          <span className="count-pill">{todaySessions.length} scheduled</span>
        </div>
        {todaySessions.length ? (
          <div className="attendance-today-list">
            {todaySessions.map((session) => {
              const course = courses.find((item) => item.id === session.courseId);
              const existing = findRecord(session, today);
              return (
                <article className="attendance-today-row" key={session.occurrenceKey ?? session.id}>
                  <div className="attendance-today-course">
                    <strong>{course?.code ?? "Course"}</strong>
                    <span>{course?.title ?? "Class session"}</span>
                    <small>{formatTime(session.startTime)}–{formatTime(session.endTime)}{session.room ? ` · ${session.room}` : ""}</small>
                  </div>
                  <div className="attendance-quick-actions" aria-label={`Mark ${course?.code ?? "class"} attendance`}>
                    {([
                      ["present", "Present"],
                      ["absent", "Absent"],
                      ["cancelled", "Cancelled"],
                    ] as const).map(([nextStatus, label]) => (
                      <button
                        type="button"
                        key={nextStatus}
                        className={`attendance-quick-status attendance-quick-${nextStatus}${existing?.status === nextStatus ? " is-selected" : ""}`}
                        aria-pressed={existing?.status === nextStatus}
                        onClick={() => saveForSession(session, nextStatus, today)}
                      >
                        {label}
                      </button>
                    ))}
                  </div>
                </article>
              );
            })}
          </div>
        ) : (
          <div className="completed-empty">
            <span aria-hidden="true">◷</span>
            <p>No classes are scheduled for today. You can still record a previous class below.</p>
          </div>
        )}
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
                <select value={selectedSession?.id ?? ""} onChange={(event) => setSessionId(event.target.value)} required>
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
            {courseSummaries.map(({ course, summary, target, usesOverallTarget }) => (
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
                <div className="attendance-course-target">
                  <label>
                    Attendance target
                    <select
                      value={usesOverallTarget ? "default" : String(target)}
                      onChange={(event) => onSetCourseAttendanceTarget(
                        course.id,
                        event.target.value === "default" ? null : Number(event.target.value),
                      )}
                    >
                      <option value="default">Use overall ({targetValue}%)</option>
                      {[60, 65, 70, 75, 80, 85, 90, 95, 100].map((value) => (
                        <option value={value} key={value}>{value}%</option>
                      ))}
                    </select>
                  </label>
                  <span>
                    {summary.classesToAttend === null
                      ? "A missed class cannot be recovered at 100%."
                      : summary.classesToAttend > 0
                        ? `${summary.classesToAttend} consecutive classes to recover`
                        : `At or above ${target}%`}
                  </span>
                </div>
              </article>
            ))}
          </div>
        ) : (
          <div className="completed-empty"><span aria-hidden="true">◷</span><p>Your course attendance will appear here after you mark a class.</p></div>
        )}
      </section>

      <section className="panel attendance-timeline-panel">
        <div className="panel-heading attendance-calendar-heading">
          <div><p className="eyebrow">TERM TIMELINE</p><h2>Attendance calendar</h2></div>
          <div className="attendance-calendar-nav">
            <button type="button" aria-label="Previous month" onClick={() => shiftCalendarMonth(-1)}>‹</button>
            <strong>{calendarLabel}</strong>
            <button type="button" aria-label="Next month" onClick={() => shiftCalendarMonth(1)}>›</button>
            <button type="button" className="attendance-calendar-today" onClick={() => setCalendarMonth(today.slice(0, 7))}>Today</button>
          </div>
        </div>
        <div className="attendance-calendar-grid">
          {["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map((day) => (
            <span className="attendance-calendar-weekday" key={day}>{day}</span>
          ))}
          {calendarCells.map((cell, index) => cell ? (
            <button
              type="button"
              key={cell.date}
              className={`attendance-calendar-day${cell.total ? " has-records" : ""}${cell.date === today ? " is-today" : ""}${cell.date === date ? " is-selected" : ""}`}
              aria-label={`${cell.date}: ${cell.present} present, ${cell.absent} absent, ${cell.cancelled} cancelled`}
              onClick={() => setDate(cell.date)}
            >
              <span>{Number(cell.date.slice(-2))}</span>
              {cell.total ? <small>{cell.total}</small> : null}
              <span className="attendance-calendar-dots" aria-hidden="true">
                {cell.present ? <i className="present" /> : null}
                {cell.absent ? <i className="absent" /> : null}
                {cell.cancelled ? <i className="cancelled" /> : null}
              </span>
            </button>
          ) : (
            <span className="attendance-calendar-empty" key={`empty-${calendarMonth}-${index}`} />
          ))}
        </div>
        <div className="attendance-calendar-legend">
          <span><i className="present" /> Present</span>
          <span><i className="absent" /> Absent</span>
          <span><i className="cancelled" /> Cancelled</span>
        </div>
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

function ExamSection({
  courses,
  exams,
  onAddExam,
  onRemoveExam,
  onNavigate,
  now,
}: {
  courses: Course[];
  exams: Exam[];
  onAddExam: (exam: Omit<Exam, "id">) => void;
  onRemoveExam: (examId: string) => void;
  onNavigate: (section: NavigationSection) => void;
  now: number;
}) {
  const [title, setTitle] = useState("");
  const [courseId, setCourseId] = useState(courses[0]?.id ?? "");
  const [startsAt, setStartsAt] = useState("");
  const [venue, setVenue] = useState("");
  const [notes, setNotes] = useState("");
  const [error, setError] = useState("");
  const sortedExams = [...exams].sort((first, second) => {
    const firstTime = Date.parse(first.startsAt);
    const secondTime = Date.parse(second.startsAt);
    const firstIsPast = firstTime < now;
    const secondIsPast = secondTime < now;
    if (firstIsPast !== secondIsPast) return firstIsPast ? 1 : -1;
    return firstIsPast ? secondTime - firstTime : firstTime - secondTime;
  });

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");

    if (!courses.some((course) => course.id === courseId)) {
      setError("Choose a course for this exam.");
      return;
    }

    if (!title.trim()) {
      setError("Enter an exam title.");
      return;
    }

    if (!startsAt || Number.isNaN(Date.parse(startsAt))) {
      setError("Choose a valid exam date and time.");
      return;
    }

    const duplicate = exams.some(
      (exam) =>
        exam.courseId === courseId &&
        exam.title.trim().toLowerCase() === title.trim().toLowerCase() &&
        exam.startsAt === startsAt,
    );
    if (duplicate) {
      setError("This exam is already in your calendar.");
      return;
    }

    onAddExam({ courseId, title: title.trim(), startsAt, venue: venue.trim(), notes: notes.trim() });
    setTitle("");
    setStartsAt("");
    setVenue("");
    setNotes("");
  }

  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">PLAN AHEAD</p>
          <h1>Exams & tests<span>.</span></h1>
          <p className="heading-subtitle">Keep every assessment visible, with a countdown that makes the next deadline hard to miss.</p>
        </div>
        <div className="exam-heading-count"><strong>{exams.filter((exam) => Date.parse(exam.startsAt) >= now).length}</strong><span>upcoming assessments</span></div>
      </div>

      {courses.length ? (
        <div className="exam-workspace-grid">
          <section className="panel exam-form-panel">
            <div className="panel-heading"><div><p className="eyebrow">ADD TO CALENDAR</p><h2>New exam</h2></div></div>
            <form className="exam-form" onSubmit={handleSubmit}>
              <label>Exam title<input value={title} onChange={(event) => setTitle(event.target.value)} placeholder="e.g. Data Structures test" required maxLength={90} /></label>
              <label>Course<select value={courseId} onChange={(event) => setCourseId(event.target.value)} required>{courses.map((course) => <option value={course.id} key={course.id}>{course.code} · {course.title}</option>)}</select></label>
              <label>Date and time<input type="datetime-local" value={startsAt} onChange={(event) => setStartsAt(event.target.value)} required /></label>
              <label>Venue <span className="optional-label">Optional</span><input value={venue} onChange={(event) => setVenue(event.target.value)} placeholder="e.g. LT 2" maxLength={80} /></label>
              <label>Notes <span className="optional-label">Optional</span><textarea value={notes} onChange={(event) => setNotes(event.target.value)} placeholder="What should you remember?" rows={3} maxLength={500} /></label>
              {error ? <p className="form-error" role="alert">{error}</p> : null}
              <button className="button button-primary" type="submit">Add exam</button>
            </form>
          </section>

          <section className="panel exam-list-panel">
            <div className="panel-heading"><div><p className="eyebrow">YOUR CALENDAR</p><h2>Upcoming assessments</h2></div><span className="count-pill">{exams.length}</span></div>
            {sortedExams.length ? (
              <div className="exam-list">
                {sortedExams.map((exam) => {
                  const course = courses.find((item) => item.id === exam.courseId);
                  const countdown = getExamCountdownLabel(exam.startsAt, new Date(now));
                  return (
                    <article className="exam-card" key={exam.id}>
                      <div className="exam-card-date"><strong>{new Intl.DateTimeFormat("en", { day: "2-digit" }).format(new Date(exam.startsAt))}</strong><span>{new Intl.DateTimeFormat("en", { month: "short" }).format(new Date(exam.startsAt))}</span></div>
                      <div className="exam-card-main">
                        <div className="exam-card-top"><span className="course-code">{course?.code ?? "Course"}</span><span className={countdown === "Completed" ? "exam-countdown completed" : "exam-countdown"}>{countdown}</span></div>
                        <strong>{exam.title}</strong>
                        <span>{new Intl.DateTimeFormat("en", { weekday: "short", hour: "numeric", minute: "2-digit" }).format(new Date(exam.startsAt))}{exam.venue ? ` · ${exam.venue}` : ""}</span>
                        {exam.notes ? <small>{exam.notes}</small> : null}
                      </div>
                      <button className="icon-button" type="button" aria-label={`Remove ${exam.title}`} onClick={() => onRemoveExam(exam.id)}>×</button>
                    </article>
                  );
                })}
              </div>
            ) : (
              <div className="completed-empty"><span aria-hidden="true">⌁</span><p>No exams added yet. Add your next test to start the countdown.</p></div>
            )}
          </section>
        </div>
      ) : (
        <section className="panel">
          <EmptyState
            icon="⌁"
            title="Add your courses first."
            description="Exams are linked to a course so your academic calendar stays organised."
            action="Open courses"
            onAction={() => onNavigate("courses")}
          />
        </section>
      )}
    </>
  );
}

function FocusTimerSection({ hidden }: { hidden: boolean }) {
  const [mode, setMode] = useState<"focus" | "break">("focus");
  const [focusMinutes, setFocusMinutes] = useState(25);
  const [breakMinutes, setBreakMinutes] = useState(5);
  const [remainingSeconds, setRemainingSeconds] = useState(25 * 60);
  const [endsAt, setEndsAt] = useState<number | null>(null);
  const [isRunning, setIsRunning] = useState(false);
  const [completedSessions, setCompletedSessions] = useState(0);

  useEffect(() => {
    if (!isRunning || endsAt === null) return;
    const targetEndsAt = endsAt;

    function tick() {
      const remaining = Math.max(0, Math.ceil((targetEndsAt - Date.now()) / 1000));
      setRemainingSeconds(remaining);
      if (remaining === 0) {
        setIsRunning(false);
        setEndsAt(null);
        if (mode === "focus") setCompletedSessions((count) => count + 1);
      }
    }

    tick();
    const intervalId = window.setInterval(tick, 1000);
    return () => window.clearInterval(intervalId);
  }, [endsAt, isRunning, mode]);

  const totalSeconds = (mode === "focus" ? focusMinutes : breakMinutes) * 60;
  const progress = totalSeconds > 0 ? ((totalSeconds - remainingSeconds) / totalSeconds) * 100 : 0;
  const minutes = String(Math.floor(remainingSeconds / 60)).padStart(2, "0");
  const seconds = String(remainingSeconds % 60).padStart(2, "0");

  function startTimer() {
    setEndsAt(Date.now() + remainingSeconds * 1000);
    setIsRunning(true);
  }

  function pauseTimer() {
    if (endsAt !== null) {
      setRemainingSeconds(Math.max(0, Math.ceil((endsAt - Date.now()) / 1000)));
    }
    setEndsAt(null);
    setIsRunning(false);
  }

  function resetTimer() {
    setIsRunning(false);
    setEndsAt(null);
    setRemainingSeconds(totalSeconds);
  }

  function chooseMode(nextMode: "focus" | "break") {
    setIsRunning(false);
    setEndsAt(null);
    setMode(nextMode);
    setRemainingSeconds((nextMode === "focus" ? focusMinutes : breakMinutes) * 60);
  }

  function startNextMode() {
    const nextMode = mode === "focus" ? "break" : "focus";
    const nextDuration = (nextMode === "focus" ? focusMinutes : breakMinutes) * 60;
    setMode(nextMode);
    setRemainingSeconds(nextDuration);
    setEndsAt(Date.now() + nextDuration * 1000);
    setIsRunning(true);
  }

  function chooseFocusDuration(value: number) {
    setFocusMinutes(value);
    if (mode === "focus" && !isRunning) setRemainingSeconds(value * 60);
  }

  function chooseBreakDuration(value: number) {
    setBreakMinutes(value);
    if (mode === "break" && !isRunning) setRemainingSeconds(value * 60);
  }

  return (
    <div className="focus-timer-view" hidden={hidden}>
      <div className="page-heading">
        <div><p className="eyebrow">MAKE THE NEXT 25 MINUTES COUNT</p><h1>Focus timer<span>.</span></h1><p className="heading-subtitle">A simple study sprint with a proper break. No fake productivity graphs.</p></div>
        <div className="focus-session-count"><strong>{completedSessions}</strong><span>focus sessions completed</span></div>
      </div>
      <section className="focus-timer-layout">
        <div className="focus-timer-card">
          <div className="focus-mode-switch">
            <button type="button" className={mode === "focus" ? "selected" : ""} onClick={() => chooseMode("focus")}>Focus</button>
            <button type="button" className={mode === "break" ? "selected" : ""} onClick={() => chooseMode("break")}>Break</button>
          </div>
          <div className="focus-timer-ring" style={{ "--timer-progress": `${progress}%` } as CSSProperties}>
            <span className="focus-timer-mode">{mode === "focus" ? "STAY ON TASK" : "TAKE A BREATHER"}</span>
            <strong>{minutes}:{seconds}</strong>
            <span>{isRunning ? "Timer running" : remainingSeconds === 0 ? "Session complete" : "Ready when you are"}</span>
          </div>
          <div className="focus-timer-actions">
            {isRunning ? <button className="button button-primary" type="button" onClick={pauseTimer}>Pause</button> : (
              <button className="button button-primary" type="button" onClick={remainingSeconds === 0 ? startNextMode : startTimer}>
                {remainingSeconds === 0 ? (mode === "focus" ? "Start break" : "Back to focus") : "Start"}
              </button>
            )}
            <button className="button button-secondary" type="button" onClick={resetTimer}>Reset</button>
          </div>
          <p className="focus-timer-status" aria-live="polite">
            {remainingSeconds === 0 && mode === "focus"
              ? "Focus sprint complete. Take a short break before your next session."
              : remainingSeconds === 0
                ? "Break complete. Ready for another focus sprint?"
                : mode === "focus"
                  ? "Silence distractions and work on one task until the timer ends."
                  : "Step away from the screen, stretch and rest your eyes."}
          </p>
        </div>
        <aside className="panel focus-settings-panel">
          <div className="panel-heading"><div><p className="eyebrow">YOUR RHYTHM</p><h2>Timer settings</h2></div></div>
          <div className="focus-setting-group">
            <strong>Focus duration</strong>
            <div className="duration-options">{[15, 25, 45, 50].map((value) => <button type="button" key={value} className={focusMinutes === value ? "selected" : ""} disabled={isRunning} onClick={() => chooseFocusDuration(value)}>{value} min</button>)}</div>
          </div>
          <div className="focus-setting-group">
            <strong>Break duration</strong>
            <div className="duration-options">{[5, 10, 15].map((value) => <button type="button" key={value} className={breakMinutes === value ? "selected" : ""} disabled={isRunning} onClick={() => chooseBreakDuration(value)}>{value} min</button>)}</div>
          </div>
          <div className="focus-tip"><span>✦</span><p>Pick one task before starting. A timer is useful; staring at it while avoiding the task is less useful.</p></div>
          <p className="form-hint">The timer recalculates when you return to the app, but it does not run as a guaranteed background alarm when Class Clock is closed.</p>
        </aside>
      </section>
    </div>
  );
}

function HabitsSection({
  habits,
  onAddHabit,
  onToggleHabit,
  onRemoveHabit,
  now,
}: {
  habits: Habit[];
  onAddHabit: (title: string) => void;
  onToggleHabit: (habitId: string) => void;
  onRemoveHabit: (habitId: string) => void;
  now: number;
}) {
  const [title, setTitle] = useState("");
  const [error, setError] = useState("");
  const today = getLocalDateValue(new Date(now));
  const completedToday = habits.filter((habit) => isHabitCompletedOn(habit.completedDates, today)).length;

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const normalizedTitle = title.trim();
    if (!normalizedTitle) {
      setError("Enter a habit name.");
      return;
    }
    if (habits.some((habit) => habit.title.toLowerCase() === normalizedTitle.toLowerCase())) {
      setError("You already track this habit.");
      return;
    }
    setError("");
    onAddHabit(normalizedTitle);
    setTitle("");
  }

  return (
    <>
      <div className="page-heading">
        <div><p className="eyebrow">SMALL ACTIONS, REPEATED</p><h1>Study habits<span>.</span></h1><p className="heading-subtitle">Track the routines that support your learning, one day at a time.</p></div>
        <div className="habit-today-count"><strong>{completedToday}/{habits.length}</strong><span>completed today</span></div>
      </div>
      <div className="habit-workspace-grid">
        <section className="panel habit-form-panel">
          <div className="panel-heading"><div><p className="eyebrow">BUILD A ROUTINE</p><h2>Add a habit</h2></div></div>
          <form className="habit-form" onSubmit={handleSubmit}>
            <label>Habit name<input value={title} onChange={(event) => setTitle(event.target.value)} placeholder="e.g. Review notes for 20 minutes" maxLength={80} required /></label>
            {error ? <p className="form-error" role="alert">{error}</p> : null}
            <button className="button button-primary" type="submit">Add habit</button>
          </form>
          <p className="form-hint">Keep habits specific and realistic. You can mark each one complete once per day.</p>
        </section>
        <section className="panel habit-list-panel">
          <div className="panel-heading"><div><p className="eyebrow">YOUR ROUTINES</p><h2>Daily habits</h2></div><span className="count-pill">{habits.length}</span></div>
          {habits.length ? (
            <div className="habit-list">
              {habits.map((habit) => {
                const isComplete = isHabitCompletedOn(habit.completedDates, today);
                const streak = getCurrentHabitStreak(habit.completedDates, today);
                return (
                  <article className={isComplete ? "habit-row is-complete" : "habit-row"} key={habit.id}>
                    <button type="button" className="habit-check" aria-pressed={isComplete} aria-label={isComplete ? `Mark ${habit.title} incomplete` : `Mark ${habit.title} complete`} onClick={() => onToggleHabit(habit.id)}>{isComplete ? "✓" : ""}</button>
                    <div className="habit-row-main"><strong>{habit.title}</strong><span>{streak} day streak{isComplete ? " · completed today" : ""}</span></div>
                    <button type="button" className="icon-button" aria-label={`Remove ${habit.title}`} onClick={() => onRemoveHabit(habit.id)}>×</button>
                  </article>
                );
              })}
            </div>
          ) : (
            <div className="completed-empty"><span aria-hidden="true">✦</span><p>No habits yet. Start with one small routine you can repeat.</p></div>
          )}
        </section>
      </div>
    </>
  );
}

