"use client";

import { useEffect, useMemo, useState } from "react";
import type { PublishedTimetableEntry } from "../types";

type TimetableEntry = PublishedTimetableEntry;
type TimetableResponse = {
  setup?: string;
  academicLevel?: string;
  departments?: { id: string; name: string }[];
  entries?: TimetableEntry[];
  conflicts?: Array<{
    dayOfWeek: number;
    academicLevel: string;
    firstCourseCode: string;
    secondCourseCode: string;
    startsAt: string;
    endsAt: string;
  }>;
  error?: string;
};
const DAYS = [
  { value: 1, label: "Monday" },
  { value: 2, label: "Tuesday" },
  { value: 3, label: "Wednesday" },
  { value: 4, label: "Thursday" },
  { value: 5, label: "Friday" },
  { value: 6, label: "Saturday" },
  { value: 0, label: "Sunday" },
];

function displayTime(value: string) {
  const [hourText, minute] = value.slice(0, 5).split(":");
  const hour = Number(hourText);
  const suffix = hour >= 12 ? "PM" : "AM";
  return `${hour % 12 || 12}:${minute} ${suffix}`;
}

export function PublishedTimetableSection({
  previewMode = false,
  active = true,
  onEntriesChange,
}: {
  previewMode?: boolean;
  active?: boolean;
  onEntriesChange?: (entries: PublishedTimetableEntry[]) => void;
}) {
  const [payload, setPayload] = useState<TimetableResponse | null>(null);
  const [loading, setLoading] = useState(!previewMode);
  const [error, setError] = useState("");
  const [selectedDepartment, setSelectedDepartment] = useState("");
  const [submittingDepartment, setSubmittingDepartment] = useState(false);

  useEffect(() => {
    if (previewMode) {
      onEntriesChange?.([]);
      setLoading(false);
      return;
    }
    let cancelled = false;
    async function load() {
      setLoading(true);
      setError("");
      try {
        const response = await fetch("/api/student-timetable", { cache: "no-store" });
        const result = await response.json() as TimetableResponse;
        if (!response.ok) throw new Error(result.error || "Your timetable could not be loaded.");
        const entries = Array.isArray(result.entries) ? result.entries : [];
        if (!cancelled) {
          setPayload({ ...result, entries });
          setSelectedDepartment(result.departments?.[0]?.id ?? "");
          onEntriesChange?.(entries);
        }
      } catch (cause) {
        if (!cancelled) {
          setError(cause instanceof Error ? cause.message : "Your timetable could not be loaded.");
          onEntriesChange?.([]);
        }
      } finally {
        if (!cancelled) setLoading(false);
      }
    }
    void load();
    return () => { cancelled = true; };
  }, [onEntriesChange, previewMode]);

  async function saveDepartment() {
    if (!selectedDepartment) {
      setError("Choose your department first.");
      return;
    }
    setSubmittingDepartment(true);
    setError("");
    try {
      const response = await fetch("/api/student-timetable", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ departmentId: selectedDepartment }),
      });
      const result = await response.json() as { error?: string };
      if (!response.ok) throw new Error(result.error || "Department selection could not be saved.");
      const refreshed = await fetch("/api/student-timetable", { cache: "no-store" });
      const nextPayload = await refreshed.json() as TimetableResponse;
      if (!refreshed.ok) throw new Error(nextPayload.error || "Academic profile could not be refreshed.");
      setPayload(nextPayload);
      setSelectedDepartment(nextPayload.departments?.[0]?.id ?? "");
      onEntriesChange?.(Array.isArray(nextPayload.entries) ? nextPayload.entries : []);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Department selection could not be saved.");
    } finally {
      setSubmittingDepartment(false);
    }
  }

  const grouped = useMemo(() => {
    const entries = payload?.entries ?? [];
    return DAYS.map((day) => ({
      ...day,
      entries: entries.filter((entry) => entry.dayOfWeek === day.value)
        .sort((a, b) => a.startsAt.localeCompare(b.startsAt)),
    })).filter((day) => day.entries.length > 0);
  }, [payload]);

  return (
    <section className="published-timetable" style={{ display: active ? undefined : "none" }}>
      <div className="section-heading">
        <div>
          <p className="eyebrow">OFFICIAL CLASS SCHEDULE</p>
          <h1>Your timetable<span>.</span></h1>
          <p className="heading-subtitle">Published by your department. Your level is kept separate from other cohorts.</p>
        </div>
        {payload?.academicLevel ? <span className="timetable-level">{payload.academicLevel} LEVEL</span> : null}
      </div>

      {error ? <div className="timetable-state timetable-state-error" role="alert"><strong>Action not completed</strong><p>{error}</p></div> : null}
      {previewMode ? (
        <div className="timetable-state"><strong>Official timetable preview</strong><p>Published class schedules appear here after student authentication and academic profile setup are connected.</p></div>
      ) : loading ? (
        <div className="timetable-state" role="status">Loading your published timetable…</div>
      ) : error ? (
        <div className="timetable-state timetable-state-error" role="alert"><strong>Could not load timetable</strong><p>{error}</p></div>
      ) : payload?.setup === "membership_required" ? (
        <div className="timetable-state"><strong>Institution membership required</strong><p>Complete student onboarding before your department timetable can be assigned.</p></div>
      ) : payload?.setup === "department_selection_required" ? (
        <div className="timetable-state">
          <strong>Choose your department</strong>
          <p>Select your department once. Your academic level is assigned by an Admin during matric verification, so students cannot select another cohort to view its timetable.</p>
          <div className="department-choice">
            <label htmlFor="student-department">Department</label>
            <select id="student-department" value={selectedDepartment} onChange={(event) => setSelectedDepartment(event.target.value)}>
              <option value="">Choose department</option>
              {(payload.departments ?? []).map((department) => <option key={department.id} value={department.id}>{department.name}</option>)}
            </select>
            <button type="button" onClick={() => void saveDepartment()} disabled={submittingDepartment || !selectedDepartment}>
              {submittingDepartment ? "Saving…" : "Save department"}
            </button>
          </div>
        </div>
      ) : payload?.setup === "matric_verification_required" ? (
        <div className="timetable-state"><strong>Student verification pending</strong><p>Your matric identity must be verified by your institution before academic access is enabled.</p></div>
      ) : payload?.setup === "academic_level_pending" ? (
        <div className="timetable-state"><strong>Academic level assignment pending</strong><p>Your department is saved. An Admin must confirm your level during matric verification before the system can display the correct timetable.</p></div>
      ) : !grouped.length ? (
        <div className="timetable-state"><strong>No published timetable yet</strong><p>Your department has not published a timetable for your current academic session.</p></div>
      ) : (
        <>
          {payload?.conflicts?.length ? (
            <div className="timetable-state timetable-state-warning" role="status">
              <strong>Schedule overlaps need confirmation</strong>
              <p>Some classes are printed in overlapping time slots. The timetable keeps the official entries visible rather than silently removing a course. Confirm which group applies to you with your department.</p>
              <ul>
                {payload.conflicts.map((conflict, index) => (
                  <li key={index}>
                    {DAYS.find((day) => day.value === conflict.dayOfWeek)?.label}: {conflict.firstCourseCode} / {conflict.secondCourseCode}, {displayTime(conflict.startsAt)}–{displayTime(conflict.endsAt)}
                  </li>
                ))}
              </ul>
            </div>
          ) : null}
          <div className="published-days">
          {grouped.map((day) => (
            <section className="published-day" key={day.value}>
              <h2>{day.label}</h2>
              <div className="published-classes">
                {day.entries.map((entry) => (
                  <article className="published-class" key={entry.id}>
                    <div className="published-class-time">
                      <strong>{displayTime(entry.startsAt)}</strong>
                      <span>{displayTime(entry.endsAt)}</span>
                    </div>
                    <div className="published-class-main">
                      <strong>{entry.courseCode}</strong>
                      <span>{entry.courseTitle}</span>
                      <small>{entry.venue || "Venue to be confirmed"}{entry.lecturerName ? ` · ${entry.lecturerName}` : ""}</small>
                    </div>
                  </article>
                ))}
              </div>
            </section>
          ))}
          </div>
        </>
      )}
    </section>
  );
}
