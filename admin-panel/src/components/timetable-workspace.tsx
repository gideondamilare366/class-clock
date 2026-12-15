"use client";

import { useCallback, useEffect, useMemo, useState, type ChangeEvent, type FormEvent } from "react";
import { parseTimetableCsv, parseCourseCatalogueCsv, parseMasterScheduleCsv, matchCourseCatalogueToSchedule, type CourseCatalogueEntry, type MasterScheduleEntry } from "../lib/timetable-csv.mjs";

type Institution = { id: string; name: string };
type Department = { id: string; institution_id: string; name: string };
type AcademicSession = { id: string; institution_id: string; name: string; is_current: boolean; starts_on: string | null; ends_on: string | null };
type Timetable = { id: string; institution_id: string; title: string; status: string; department_id: string | null; academic_session_id: string | null; created_at: string; published_at: string | null; conflict_reviewed_at?: string | null; conflict_review_note?: string | null };
type EntryDraft = {
  course_code: string;
  course_title: string;
  academic_level: string;
  day_of_week: number;
  starts_at: string;
  ends_at: string;
  venue: string;
  lecturer_name: string;
};
type WorkspaceData = {
  institutions: Institution[];
  departments: Department[];
  sessions: AcademicSession[];
  timetables: Timetable[];
};
type TimetablePreview = {
  timetable: Timetable;
  entries: Array<{
    id: string;
    courseCode: string;
    courseTitle: string;
    academicLevel: string;
    dayOfWeek: number;
    startsAt: string;
    endsAt: string;
    venue: string | null;
    lecturerName: string | null;
  }>;
};
type ConflictCandidate = {
  courseCode: string;
  academicLevel: string;
  dayOfWeek: number;
  startsAt: string;
  endsAt: string;
};
type CohortConflict = {
  dayOfWeek: number;
  academicLevel: string;
  firstCourseCode: string;
  secondCourseCode: string;
  startsAt: string;
  endsAt: string;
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

const CSV_TEMPLATE = "data:text/csv;charset=utf-8,course_code%2Ccourse_title%2Cacademic_level%2Cday_of_week%2Cstarts_at%2Cends_at%2Cvenue%2Clecturer_name%0ACSC201%2CExample%20Course%2C200%2CMonday%2C08%3A00%2C09%3A00%2CHall%201%2C";
const COURSE_CATALOGUE_TEMPLATE = "data:text/csv;charset=utf-8,course_code%2Ccourse_title%2Cacademic_level%2Cschedule_code%0ACSC201%2CExample%20Course%2C200%2CCSC201";
const MASTER_SCHEDULE_TEMPLATE = "data:text/csv;charset=utf-8,course_code%2Cday_of_week%2Cstarts_at%2Cends_at%2Cvenue%2Clecturer_name%0ACSC201%2CMonday%2C08%3A00%2C09%3A00%2CHall%201%2C";
function findCohortConflicts(entries: ConflictCandidate[]): CohortConflict[] {
  const conflicts: CohortConflict[] = [];
  for (let first = 0; first < entries.length; first += 1) {
    for (let second = first + 1; second < entries.length; second += 1) {
      const a = entries[first];
      const b = entries[second];
      if (a.academicLevel !== b.academicLevel || a.dayOfWeek !== b.dayOfWeek) continue;
      if (a.startsAt < b.endsAt && b.startsAt < a.endsAt) {
        conflicts.push({
          dayOfWeek: a.dayOfWeek,
          academicLevel: a.academicLevel,
          firstCourseCode: a.courseCode,
          secondCourseCode: b.courseCode,
          startsAt: a.startsAt > b.startsAt ? a.startsAt : b.startsAt,
          endsAt: a.endsAt < b.endsAt ? a.endsAt : b.endsAt,
        });
      }
    }
  }
  return conflicts;
}

const emptyEntry = (): EntryDraft => ({
  course_code: "",
  course_title: "",
  academic_level: "100",
  day_of_week: 1,
  starts_at: "08:00",
  ends_at: "09:00",
  venue: "",
  lecturer_name: "",
});

export function TimetableWorkspace() {
  const [data, setData] = useState<WorkspaceData>({ institutions: [], departments: [], sessions: [], timetables: [] });
  const [institutionId, setInstitutionId] = useState("");
  const [departmentId, setDepartmentId] = useState("");
  const [sessionId, setSessionId] = useState("");
  const [title, setTitle] = useState("First Semester 2026/2027");
  const [entries, setEntries] = useState<EntryDraft[]>([emptyEntry()]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [preview, setPreview] = useState<TimetablePreview | null>(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [conflictReviewNote, setConflictReviewNote] = useState("");
  const [courseCatalogue, setCourseCatalogue] = useState<CourseCatalogueEntry[]>([]);
  const [catalogueDepartmentId, setCatalogueDepartmentId] = useState("");
  const [masterSchedule, setMasterSchedule] = useState<MasterScheduleEntry[]>([]);
  const [masterScheduleInstitutionId, setMasterScheduleInstitutionId] = useState("");
  const [mappingSummary, setMappingSummary] = useState<string[]>([]);

  const departments = useMemo(
    () => data.departments.filter((item) => item.institution_id === institutionId),
    [data.departments, institutionId],
  );
  const sessions = useMemo(
    () => data.sessions.filter((item) => item.institution_id === institutionId),
    [data.sessions, institutionId],
  );

  const loadWorkspace = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await fetch("/api/timetables", { cache: "no-store" });
      const payload = await response.json() as WorkspaceData & { error?: string };
      if (!response.ok) throw new Error(payload.error || "Unable to load timetable workspace.");
      setData(payload);
      setInstitutionId((current) => current || payload.institutions[0]?.id || "");
      setDepartmentId((current) => current || payload.departments[0]?.id || "");
      const currentSession = payload.sessions.find((item) => item.is_current);
      setSessionId((current) => current || currentSession?.id || "");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to load timetable workspace.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    let active = true;
    fetch("/api/timetables", { cache: "no-store" })
      .then(async (response) => {
        const payload = await response.json() as WorkspaceData & { error?: string };
        if (!response.ok) throw new Error(payload.error || "Unable to load timetable workspace.");
        if (!active) return;
        setData(payload);
        setInstitutionId((current) => current || payload.institutions[0]?.id || "");
        setDepartmentId((current) => current || payload.departments[0]?.id || "");
        const currentSession = payload.sessions.find((item) => item.is_current);
        setSessionId((current) => current || currentSession?.id || "");
      })
      .catch((cause: unknown) => {
        if (active) setError(cause instanceof Error ? cause.message : "Unable to load timetable workspace.");
      })
      .finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
  }, []);

  async function reviewTimetable(timetableId: string) {
    setPreviewLoading(true);
    setError("");
    try {
      const response = await fetch(`/api/timetables?timetableId=${encodeURIComponent(timetableId)}`, { cache: "no-store" });
      const payload = await response.json() as TimetablePreview & { error?: string };
      if (!response.ok) throw new Error(payload.error || "Timetable review could not be loaded.");
      setPreview(payload);
      setConflictReviewNote(payload.timetable.conflict_review_note ?? "");
    } catch (cause) {
      setPreview(null);
      setError(cause instanceof Error ? cause.message : "Timetable review could not be loaded.");
    } finally {
      setPreviewLoading(false);
    }
  }

  function updateEntry(index: number, patch: Partial<EntryDraft>) {
    setEntries((current) => current.map((entry, itemIndex) => itemIndex === index ? { ...entry, ...patch } : entry));
  }

  function validateEntries(candidate: EntryDraft[] = entries) {
    for (const entry of candidate) {
      if (!entry.course_code.trim() || !entry.course_title.trim()) return "Every timetable entry needs a course code and title.";
      if (entry.starts_at >= entry.ends_at) return "End time must be later than start time.";
    }
    for (let first = 0; first < candidate.length; first += 1) {
      for (let second = first + 1; second < candidate.length; second += 1) {
        const a = candidate[first];
        const b = candidate[second];
        const overlaps = a.day_of_week === b.day_of_week && a.starts_at < b.ends_at && b.starts_at < a.ends_at;
        const sameVenue = a.venue.trim() && b.venue.trim() && a.venue.trim().toLowerCase() === b.venue.trim().toLowerCase();
        if (overlaps && sameVenue) {
          return `Venue ${a.venue} is booked for overlapping classes.`;
        }
      }
    }
    return "";
  }

  async function importCourseCatalogue(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0];
    if (!file) return;
    setError("");
    setNotice("");
    setMappingSummary([]);
    try {
      if (!departmentId) throw new Error("Choose the department before importing its course catalogue.");
      if (file.size > 96 * 1024) throw new Error("The course catalogue exceeds the 96 KB limit.");
      const parsed = parseCourseCatalogueCsv(await file.text());
      if (!parsed.ok) throw new Error(parsed.error);
      setCourseCatalogue(parsed.courses);
      setCatalogueDepartmentId(departmentId);
      setNotice(`Loaded ${parsed.courses.length} department course codes. Upload the master timetable to match them.`);
    } catch (cause) {
      setCourseCatalogue([]);
      setCatalogueDepartmentId("");
      setError(cause instanceof Error ? cause.message : "The course catalogue could not be imported.");
    } finally {
      input.value = "";
    }
  }

  async function importMasterSchedule(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0];
    if (!file) return;
    setError("");
    setNotice("");
    setMappingSummary([]);
    try {
      if (!institutionId) throw new Error("Choose an institution before importing its master timetable.");
      if (file.size > 96 * 1024) throw new Error("The master timetable exceeds the 96 KB limit.");
      const parsed = parseMasterScheduleCsv(await file.text());
      if (!parsed.ok) throw new Error(parsed.error);
      setMasterSchedule(parsed.schedule);
      setMasterScheduleInstitutionId(institutionId);
      setNotice(`Loaded ${parsed.schedule.length} university timetable rows. Match them against the selected department's course list.`);
    } catch (cause) {
      setMasterSchedule([]);
      setMasterScheduleInstitutionId("");
      setError(cause instanceof Error ? cause.message : "The master timetable could not be imported.");
    } finally {
      input.value = "";
    }
  }

  function matchCourseSchedule() {
    setError("");
    setNotice("");
    setMappingSummary([]);
    if (!institutionId || !departmentId || !sessionId) {
      setError("Select an institution, department and academic session before matching course codes.");
      return;
    }
    if (!courseCatalogue.length || !masterSchedule.length) {
      setError("Import both the department course catalogue and the university master timetable first.");
      return;
    }
    if (catalogueDepartmentId !== departmentId || masterScheduleInstitutionId !== institutionId) {
      setError("The imported course catalogue or master timetable belongs to a different department or institution. Re-import the matching source file.");
      return;
    }
    const matched = matchCourseCatalogueToSchedule(courseCatalogue, masterSchedule);
    if (!matched.entries.length) {
      setError("No course codes matched the master timetable. Check the codes and any explicit schedule_code aliases.");
      return;
    }
    const conflict = validateEntries(matched.entries);
    if (conflict) {
      setError(conflict);
      return;
    }
    setEntries(matched.entries);
    const summary = [
      ...matched.coursesWithoutSchedule.map((code) => `No timetable slot found for ${code}.`),
      ...matched.scheduleCodesNotInCatalogue.map((code) => `Ignored ${code}: it is not in the selected department's course catalogue.`),
    ];
    setMappingSummary(summary);
    setNotice(`Matched ${matched.entries.length} timetable entries from ${courseCatalogue.length} department course codes. Review the levels, times and venues before saving.`);
  }

  async function importCsv(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0];
    if (!file) return;
    setNotice("");
    setError("");
    try {
      if (file.size > 96 * 1024) throw new Error("The CSV file exceeds the 96 KB import limit.");
      const parsed = parseTimetableCsv(await file.text());
      if (!parsed.ok) throw new Error(parsed.error);
      const importedEntries = parsed.entries;
      const conflict = validateEntries(importedEntries);
      if (conflict) throw new Error(conflict);
      setEntries(importedEntries);
      setNotice(`${importedEntries.length} entries imported. Check the department and academic session, then review every row before saving the draft.`);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "The timetable CSV could not be imported.");
    } finally {
      input.value = "";
    }
  }

  async function createDraft(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setNotice("");
    setError("");
    const validationError = validateEntries();
    if (validationError) { setError(validationError); return; }
    if (!institutionId || !departmentId || !sessionId) {
      setError("Select an institution, department and current academic session.");
      return;
    }
    setSaving(true);
    try {
      const response = await fetch("/api/timetables", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          institutionId, departmentId, academicSessionId: sessionId, title,
          entries: entries.map((entry) => ({
            ...entry,
            course_code: entry.course_code.trim().toUpperCase(),
            course_title: entry.course_title.trim(),
            venue: entry.venue.trim(),
            lecturer_name: entry.lecturer_name.trim(),
          })),
        }),
      });
      const payload = await response.json() as { error?: string; timetableId?: string };
      if (!response.ok) throw new Error(payload.error || "Timetable draft could not be created.");
      setNotice("Draft saved. Review every course, level, time and venue before publishing it to students.");
      setEntries([emptyEntry()]);
      await loadWorkspace();
      if (payload.timetableId) await reviewTimetable(payload.timetableId);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Timetable draft could not be created.");
    } finally {
      setSaving(false);
    }
  }

  async function publish(timetableId: string) {
    if (!window.confirm("Publish this timetable? It will replace the currently published schedule for the same department and academic session.")) return;
    setSaving(true);
    setNotice("");
    setError("");
    try {
      const response = await fetch("/api/timetables", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "publish", timetableId }),
      });
      const payload = await response.json() as { error?: string };
      if (!response.ok) throw new Error(payload.error || "Timetable could not be published.");
      setNotice("Timetable published. Eligible students in the matching department and level can now see their classes.");
      await loadWorkspace();
      await reviewTimetable(timetableId);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Timetable could not be published.");
    } finally {
      setSaving(false);
    }
  }

  async function confirmConflicts(timetableId: string) {
    if (conflictReviewNote.trim().length < 10 || conflictReviewNote.trim().length > 500) {
      setError("Record the department's confirmation in a 10–500 character note.");
      return;
    }
    setSaving(true);
    setError("");
    setNotice("");
    try {
      const response = await fetch("/api/timetables", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "confirm_conflicts", timetableId, reviewNote: conflictReviewNote.trim() }),
      });
      const payload = await response.json() as { error?: string };
      if (!response.ok) throw new Error(payload.error || "Department confirmation could not be saved.");
      setNotice("Department confirmation recorded. The reviewed timetable can now be published.");
      await reviewTimetable(timetableId);
      await loadWorkspace();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Department confirmation could not be saved.");
    } finally {
      setSaving(false);
    }
  }

  const formConflicts = findCohortConflicts(entries.map((entry) => ({
    courseCode: entry.course_code,
    academicLevel: entry.academic_level,
    dayOfWeek: entry.day_of_week,
    startsAt: entry.starts_at,
    endsAt: entry.ends_at,
  })));
  const departmentName = (id: string | null) => data.departments.find((item) => item.id === id)?.name ?? "Department";
  const sessionName = (id: string | null) => data.sessions.find((item) => item.id === id)?.name ?? "Academic session";

  return (
    <div className="timetable-workspace">
      <div className="page-intro">
        <div>
          <p className="eyebrow">ACADEMIC OPERATIONS</p>
          <h1>Timetable control<span>.</span></h1>
          <p className="intro-copy">Create a department timetable, separate every level, review the draft and publish it to matching student accounts.</p>
        </div>
        <span className="environment-label"><span /> ADMIN WORKSPACE</span>
      </div>

      <section className="notice" aria-label="Timetable publishing rules">
        <span className="notice-mark">i</span>
        <p><strong>Students do not build their own timetable.</strong> Published entries are matched using institution, department, academic session and level. Drafts remain invisible to students.</p>
      </section>

      {notice ? <p className="form-success" role="status">{notice}</p> : null}
      {error ? <p className="form-error" role="alert">{error}</p> : null}

      <section className="surface-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">STEP 01</p><h2>Timetable details</h2></div>
          <span className="panel-code">DRAFT BUILDER</span>
        </div>
        {loading ? <p>Loading institution records…</p> : data.institutions.length === 0 ? (
          <div className="empty-state"><span className="empty-symbol">—</span><div><strong>No institution is available</strong><p>Institution provisioning must be completed by the Super Admin before an Admin can create a timetable.</p></div></div>
        ) : (
          <form onSubmit={createDraft} className="timetable-form">
            <div className="form-grid">
              <label>Institution
                <select value={institutionId} onChange={(event) => {
                  const next = event.target.value;
                  setInstitutionId(next);
                  setDepartmentId(data.departments.find((item) => item.institution_id === next)?.id ?? "");
                  setSessionId(data.sessions.find((item) => item.institution_id === next && item.is_current)?.id ?? "");
                }}>
                  {data.institutions.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
                </select>
              </label>
              <label>Department
                <select value={departmentId} onChange={(event) => setDepartmentId(event.target.value)} required>
                  <option value="">Choose department</option>
                  {departments.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
                </select>
              </label>
              <label>Academic session
                <select value={sessionId} onChange={(event) => setSessionId(event.target.value)} required>
                  <option value="">Choose session</option>
                  {sessions.map((item) => <option key={item.id} value={item.id}>{item.name}{item.is_current ? " · Current" : ""}</option>)}
                </select>
              </label>
              <label>Timetable title
                <input value={title} onChange={(event) => setTitle(event.target.value)} minLength={3} maxLength={120} required />
              </label>
            </div>

            <div className="panel-heading timetable-entry-heading">
              <div><p className="eyebrow">STEP 02</p><h2>Course and class entries</h2></div>
              <button type="button" className="secondary-button" onClick={() => setEntries((current) => [...current, emptyEntry()])}>+ Add course</button>
            </div>

            <div className="timetable-import-panel">
              <div>
                <strong>Automatic course-code matching</strong>
                <p>Upload the selected department&apos;s course-code list and the university master timetable separately. Class Clock matches exact course codes, then assigns each matched slot to the level in the department list.</p>
                <small>Course list: course_code, course_title, academic_level; optional schedule_code for an explicit alias. Master timetable: course_code, day_of_week, starts_at, ends_at, venue; optional lecturer_name. Each file: maximum 200 rows and 96 KB. No fuzzy matching.</small>
                <p>{courseCatalogue.length} course codes loaded · {masterSchedule.length} master schedule rows loaded</p>
                {mappingSummary.length ? <ul>{mappingSummary.map((item, index) => <li key={index}>{item}</li>)}</ul> : null}
              </div>
              <div className="timetable-import-actions">
                <label className="secondary-button">
                  Import course list
                  <input type="file" accept=".csv,text/csv" onChange={(event) => void importCourseCatalogue(event)} disabled={saving || loading} />
                </label>
                <a className="text-button" href={COURSE_CATALOGUE_TEMPLATE} download="class-clock-course-catalogue-template.csv">Course list template</a>
                <label className="secondary-button">
                  Import master timetable
                  <input type="file" accept=".csv,text/csv" onChange={(event) => void importMasterSchedule(event)} disabled={saving || loading} />
                </label>
                <a className="text-button" href={MASTER_SCHEDULE_TEMPLATE} download="class-clock-master-timetable-template.csv">Master timetable template</a>
                <button type="button" className="primary-button" onClick={matchCourseSchedule} disabled={saving || !courseCatalogue.length || !masterSchedule.length}>Match and fill timetable</button>
              </div>
            </div>

            <div className="timetable-import-panel">
              <div>
                <strong>Bulk import complete timetable rows</strong>
                <p>Upload a CSV prepared from the approved departmental course list and university timetable. Import fills the draft form only; it never publishes a schedule.</p>
                <small>Required columns: course_code, course_title, academic_level, day_of_week, starts_at, ends_at, venue. Optional: lecturer_name. Maximum 200 rows and 96 KB.</small>
              </div>
              <div className="timetable-import-actions">
                <label className="secondary-button">
                  Import CSV
                  <input type="file" accept=".csv,text/csv" onChange={(event) => void importCsv(event)} disabled={saving || loading} />
                </label>
                <a className="text-button" href={CSV_TEMPLATE} download="class-clock-timetable-template.csv">Download template</a>
              </div>
            </div>

            {formConflicts.length ? (
              <div className="form-warning" role="status">
                <strong>{formConflicts.length} same-level schedule overlap{formConflicts.length === 1 ? "" : "s"} detected</strong>
                <p>These may represent different course groups. The draft can be saved, but an Admin must confirm the applicable groups with the department before publication.</p>
                <ul>{formConflicts.map((conflict, index) => (
                  <li key={index}>{DAYS.find((day) => day.value === conflict.dayOfWeek)?.label}: {conflict.firstCourseCode} / {conflict.secondCourseCode}, {conflict.startsAt}–{conflict.endsAt}, {conflict.academicLevel} Level</li>
                ))}</ul>
              </div>
            ) : null}

            {entries.map((entry, index) => (
              <fieldset className="timetable-entry" key={index}>
                <legend>Class entry {String(index + 1).padStart(2, "0")}</legend>
                <div className="form-grid">
                  <label>Course code
                    <input value={entry.course_code} onChange={(event) => updateEntry(index, { course_code: event.target.value })} placeholder="e.g. COS 201" maxLength={24} required />
                  </label>
                  <label>Course title
                    <input value={entry.course_title} onChange={(event) => updateEntry(index, { course_title: event.target.value })} placeholder="Course name" maxLength={160} required />
                  </label>
                  <label>Academic level
                    <select value={entry.academic_level} onChange={(event) => updateEntry(index, { academic_level: event.target.value })}>
                      {["100", "200", "300", "400", "500", "600"].map((level) => <option key={level} value={level}>{level} Level</option>)}
                    </select>
                  </label>
                  <label>Day
                    <select value={entry.day_of_week} onChange={(event) => updateEntry(index, { day_of_week: Number(event.target.value) })}>
                      {DAYS.map((day) => <option key={day.value} value={day.value}>{day.label}</option>)}
                    </select>
                  </label>
                  <label>Starts
                    <input type="time" value={entry.starts_at} onChange={(event) => updateEntry(index, { starts_at: event.target.value })} required />
                  </label>
                  <label>Ends
                    <input type="time" value={entry.ends_at} onChange={(event) => updateEntry(index, { ends_at: event.target.value })} required />
                  </label>
                  <label>Venue
                    <input value={entry.venue} onChange={(event) => updateEntry(index, { venue: event.target.value })} placeholder="Hall / laboratory" maxLength={120} />
                  </label>
                  <label>Lecturer (optional)
                    <input value={entry.lecturer_name} onChange={(event) => updateEntry(index, { lecturer_name: event.target.value })} placeholder="Lecturer name" maxLength={120} />
                  </label>
                </div>
                {entries.length > 1 ? <button type="button" className="text-button danger-text" onClick={() => setEntries((current) => current.filter((_, itemIndex) => itemIndex !== index))}>Remove entry</button> : null}
              </fieldset>
            ))}

            <div className="timetable-submit-row">
              <p>Overlap checks run before the database writes the draft. The database repeats the validation inside one transaction.</p>
              <button className="primary-button" type="submit" disabled={saving || loading}>{saving ? "Saving draft…" : "Save timetable draft"}</button>
            </div>
          </form>
        )}
      </section>

      <section className="surface-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">STEP 03</p><h2>Review and publication</h2></div>
          <span className="panel-code">LATEST 50</span>
        </div>
        {previewLoading ? <p role="status">Loading timetable review…</p> : null}
        {preview ? (
          <div className="surface-panel" aria-label="Timetable review">
            <div className="panel-heading">
              <div><p className="eyebrow">REVIEW BEFORE RELEASE</p><h2>{preview.timetable.title}</h2></div>
              <span className={preview.timetable.status === "published" ? "status-pill published" : "status-pill"}>{preview.timetable.status}</span>
            </div>
            <p className="intro-copy">{departmentName(preview.timetable.department_id)} · {sessionName(preview.timetable.academic_session_id)} · {preview.entries.length} class entries</p>
            {preview.entries.length ? (
              <div className="timetable-list">
                {preview.entries.map((entry) => (
                  <article className="timetable-list-item" key={entry.id}>
                    <div>
                      <strong>{DAYS.find((day) => day.value === entry.dayOfWeek)?.label} · {entry.courseCode}</strong>
                      <p>{entry.courseTitle} · {entry.academicLevel} Level</p>
                      <small>{entry.startsAt.slice(0, 5)}–{entry.endsAt.slice(0, 5)} · {entry.venue || "Venue to be confirmed"}{entry.lecturerName ? ` · ${entry.lecturerName}` : ""}</small>
                    </div>
                  </article>
                ))}
              </div>
            ) : <p>No class entries were found. This timetable cannot be published.</p>}
            {findCohortConflicts(preview.entries).length ? (
              <div className="form-warning" role="status">
                <strong>Department confirmation required</strong>
                <p>The following same-level classes overlap. Confirm with the department which student groups each entry applies to. This acknowledgement is recorded in the audit log and is cleared if draft entries change.</p>
                <ul>{findCohortConflicts(preview.entries).map((conflict, index) => (
                  <li key={index}>{DAYS.find((day) => day.value === conflict.dayOfWeek)?.label}: {conflict.firstCourseCode} / {conflict.secondCourseCode}, {conflict.startsAt}–{conflict.endsAt}, {conflict.academicLevel} Level</li>
                ))}</ul>
                {preview.timetable.conflict_reviewed_at ? (
                  <p><strong>Confirmed:</strong> {preview.timetable.conflict_review_note}</p>
                ) : (
                  <>
                    <label>Department confirmation note
                      <textarea value={conflictReviewNote} onChange={(event) => setConflictReviewNote(event.target.value)} minLength={10} maxLength={500} rows={3} placeholder="Record who confirmed the applicable groups and what the department advised." />
                    </label>
                    <button type="button" className="secondary-button" onClick={() => void confirmConflicts(preview.timetable.id)} disabled={saving || conflictReviewNote.trim().length < 10}>Record department confirmation</button>
                  </>
                )}
              </div>
            ) : null}
            <div className="timetable-submit-row">
              <p>Publication replaces the currently published timetable for this department and session. Students see only their verified level.</p>
              <div className="timetable-list-action">
                <button type="button" className="secondary-button" onClick={() => setPreview(null)}>Close review</button>
                {preview.timetable.status === "draft" ? <button type="button" className="primary-button" onClick={() => void publish(preview.timetable.id)} disabled={saving || previewLoading || preview.entries.length === 0 || (findCohortConflicts(preview.entries).length > 0 && !preview.timetable.conflict_reviewed_at)}>Publish reviewed timetable</button> : null}
              </div>
            </div>
          </div>
        ) : null}
        {data.timetables.length === 0 ? (
          <div className="empty-state"><span className="empty-symbol">—</span><div><strong>No timetable drafts yet</strong><p>Save a draft above. Students will not see it until an authorized Admin publishes it.</p></div></div>
        ) : (
          <div className="timetable-list">
            {data.timetables.map((item) => (
              <article className="timetable-list-item" key={item.id}>
                <div>
                  <strong>{item.title}</strong>
                  <p>{departmentName(item.department_id)} · {sessionName(item.academic_session_id)}</p>
                  <small>Created {new Date(item.created_at).toLocaleDateString()}</small>
                </div>
                <div className="timetable-list-action">
                  <span className={item.status === "published" ? "status-pill published" : "status-pill"}>{item.status}</span>
                  <button type="button" className="secondary-button" onClick={() => void reviewTimetable(item.id)} disabled={previewLoading}>Review</button>
                </div>
              </article>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
