"use client";

import { useEffect, useMemo, useState } from "react";

type TimetableEntry = {
  id: string;
  courseCode: string;
  courseTitle: string;
  academicLevel: string;
  dayOfWeek: number;
  startsAt: string;
  endsAt: string;
  venue: string | null;
  lecturerName: string | null;
  timetableTitle: string;
  academicSession: string;
};
type TimetableResponse = {
  setup?: string;
  academicLevel?: string;
  entries?: TimetableEntry[];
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

export function PublishedTimetableSection({ previewMode = false }: { previewMode?: boolean }) {
  const [payload, setPayload] = useState<TimetableResponse | null>(null);
  const [loading, setLoading] = useState(!previewMode);
  const [error, setError] = useState("");

  useEffect(() => {
    if (previewMode) return;
    let cancelled = false;
    async function load() {
      setLoading(true);
      setError("");
      try {
        const response = await fetch("/api/student-timetable", { cache: "no-store" });
        const result = await response.json() as TimetableResponse;
        if (!response.ok) throw new Error(result.error || "Your timetable could not be loaded.");
        if (!cancelled) setPayload(result);
      } catch (cause) {
        if (!cancelled) setError(cause instanceof Error ? cause.message : "Your timetable could not be loaded.");
      } finally {
        if (!cancelled) setLoading(false);
      }
    }
    void load();
    return () => { cancelled = true; };
  }, [previewMode]);

  const grouped = useMemo(() => {
    const entries = payload?.entries ?? [];
    return DAYS.map((day) => ({
      ...day,
      entries: entries.filter((entry) => entry.dayOfWeek === day.value)
        .sort((a, b) => a.startsAt.localeCompare(b.startsAt)),
    })).filter((day) => day.entries.length > 0);
  }, [payload]);

  return (
    <section className="published-timetable">
      <div className="section-heading">
        <div>
          <p className="eyebrow">OFFICIAL CLASS SCHEDULE</p>
          <h1>Your timetable<span>.</span></h1>
          <p className="heading-subtitle">Published by your department. Your level is kept separate from other cohorts.</p>
        </div>
        {payload?.academicLevel ? <span className="timetable-level">{payload.academicLevel} LEVEL</span> : null}
      </div>

      {previewMode ? (
        <div className="timetable-state"><strong>Official timetable preview</strong><p>Published class schedules appear here after student authentication and academic profile setup are connected.</p></div>
      ) : loading ? (
        <div className="timetable-state" role="status">Loading your published timetable…</div>
      ) : error ? (
        <div className="timetable-state timetable-state-error" role="alert"><strong>Could not load timetable</strong><p>{error}</p></div>
      ) : payload?.setup === "membership_required" ? (
        <div className="timetable-state"><strong>Institution membership required</strong><p>Complete student onboarding before your department timetable can be assigned.</p></div>
      ) : payload?.setup === "matric_verification_required" ? (
        <div className="timetable-state"><strong>Student verification pending</strong><p>Your academic timetable becomes available after your matric identity is verified.</p></div>
      ) : payload?.setup === "academic_profile_incomplete" ? (
        <div className="timetable-state"><strong>Academic profile incomplete</strong><p>Your department and academic level must be recorded before the system can select the correct timetable.</p></div>
      ) : !grouped.length ? (
        <div className="timetable-state"><strong>No published timetable yet</strong><p>Your department has not published a timetable for your current academic session.</p></div>
      ) : (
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
      )}
    </section>
  );
}
