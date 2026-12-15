"use client";

import { type FormEvent, useCallback, useEffect, useMemo, useState } from "react";
import { MagneticButton } from "@/components/magnetic-button";

type Institution = { id: string; name: string };
type ClassOption = {
  id: string;
  institutionId: string;
  name: string;
  courseLabel: string;
};
type Representative = {
  userId: string;
  institutionId: string;
  name: string;
};
type Assignment = {
  id: string;
  institutionId: string;
  classId: string;
  className: string;
  representativeUserId: string;
  representativeName: string;
  assignedAt: string;
  revokedAt: string | null;
  revokedByName: string;
};
type Payload = {
  institutions: Institution[];
  classes: ClassOption[];
  representatives: Representative[];
  assignments: Assignment[];
};

export function CourseRepresentativeManagement() {
  const [data, setData] = useState<Payload>({
    institutions: [], classes: [], representatives: [], assignments: [],
  });
  const [institutionId, setInstitutionId] = useState("");
  const [classId, setClassId] = useState("");
  const [representativeUserId, setRepresentativeUserId] = useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await fetch("/api/course-rep-assignments", {
        method: "GET",
        credentials: "same-origin",
        cache: "no-store",
        headers: { Accept: "application/json" },
      });
      const result = await response.json() as Payload & { error?: string };
      if (!response.ok) throw new Error(result.error || "Could not load assignments.");
      setData(result);
      setInstitutionId((current) => current || result.institutions[0]?.id || "");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Connection failed.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    let active = true;
    fetch("/api/course-rep-assignments", {
      method: "GET",
      credentials: "same-origin",
      cache: "no-store",
      headers: { Accept: "application/json" },
    }).then(async (response) => {
      const result = await response.json() as Payload & { error?: string };
      if (!response.ok) throw new Error(result.error || "Could not load assignments.");
      if (active) {
        setData(result);
        setInstitutionId((current) => current || result.institutions[0]?.id || "");
      }
    }).catch((cause: unknown) => {
      if (active) setError(cause instanceof Error ? cause.message : "Connection failed.");
    }).finally(() => {
      if (active) setLoading(false);
    });
    return () => { active = false; };
  }, []);

  const availableClasses = useMemo(
    () => data.classes.filter((item) => item.institutionId === institutionId),
    [data.classes, institutionId],
  );
  const availableRepresentatives = useMemo(
    () => data.representatives.filter((item) => item.institutionId === institutionId),
    [data.representatives, institutionId],
  );
  const institutionName = data.institutions.find((item) => item.id === institutionId)?.name ?? "institution";

  async function assignRepresentative(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setSaving(true);
    setError("");
    setNotice("");
    try {
      const response = await fetch("/api/course-rep-assignments", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({ institutionId, classId, representativeUserId }),
      });
      const result = await response.json() as { error?: string };
      if (!response.ok) throw new Error(result.error || "Assignment failed.");
      setNotice("Course Representative assigned successfully.");
      setClassId("");
      setRepresentativeUserId("");
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Assignment failed.");
    } finally {
      setSaving(false);
    }
  }

  async function revokeAssignment(assignmentId: string) {
    if (!window.confirm("Revoke this Course Representative assignment? Their access to this class will end immediately.")) return;
    setSaving(true);
    setError("");
    setNotice("");
    try {
      const response = await fetch("/api/course-rep-assignments", {
        method: "PATCH",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({ assignmentId, action: "revoke" }),
      });
      const result = await response.json() as { error?: string };
      if (!response.ok) throw new Error(result.error || "Revocation failed.");
      setNotice("Assignment revoked. The history has been retained.");
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Revocation failed.");
    } finally {
      setSaving(false);
    }
  }

  const activeAssignments = data.assignments.filter((item) => !item.revokedAt);
  const revokedAssignments = data.assignments.filter((item) => item.revokedAt);

  return (
    <div className="rep-management">
      <section className="surface-panel rep-form-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">CLASS ACCESS</p><h2>Assign a representative</h2></div>
          <span className="panel-code">ADMIN ACTION</span>
        </div>
        <p className="rep-helper">Assignments grant access only to the selected class. The database checks the institution, representative role and active membership again when saving.</p>
        {data.institutions.length > 1 && (
          <label className="rep-field">
            <span>Institution</span>
            <select value={institutionId} onChange={(event) => { setInstitutionId(event.target.value); setClassId(""); setRepresentativeUserId(""); }}>
              {data.institutions.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
            </select>
          </label>
        )}
        <form className="rep-assignment-form" onSubmit={assignRepresentative}>
          <label className="rep-field">
            <span>Class</span>
            <select required value={classId} onChange={(event) => setClassId(event.target.value)} disabled={loading || availableClasses.length === 0}>
              <option value="">Select a class</option>
              {availableClasses.map((item) => <option key={item.id} value={item.id}>{item.courseLabel} · {item.name}</option>)}
            </select>
          </label>
          <label className="rep-field">
            <span>Active Course Representative</span>
            <select required value={representativeUserId} onChange={(event) => setRepresentativeUserId(event.target.value)} disabled={loading || availableRepresentatives.length === 0}>
              <option value="">Select a representative</option>
              {availableRepresentatives.map((item) => <option key={item.userId} value={item.userId}>{item.name}</option>)}
            </select>
          </label>
          <MagneticButton className="rep-primary-button" type="submit" disabled={saving || loading || !classId || !representativeUserId}>
            {saving ? "Saving…" : "Assign to class"}
          </MagneticButton>
        </form>
        {availableClasses.length === 0 && !loading && <p className="rep-empty-hint">No active classes are available for {institutionName}.</p>}
        {availableRepresentatives.length === 0 && !loading && <p className="rep-empty-hint">No active Course Representative memberships are available for this institution.</p>}
      </section>

      {error && <div className="rep-feedback error" role="alert">{error}<button type="button" onClick={() => void load()}>Retry</button></div>}
      {notice && <div className="rep-feedback success" role="status">{notice}</div>}

      <section className="surface-panel rep-list-panel">
        <div className="panel-heading"><div><p className="eyebrow">CURRENT ACCESS</p><h2>Active assignments</h2></div><span className="panel-code">{activeAssignments.length} ACTIVE</span></div>
        {loading ? <p className="rep-empty-hint">Loading assignments…</p> : activeAssignments.length === 0 ? (
          <div className="empty-state"><span className="empty-symbol">—</span><div><strong>No active assignments</strong><p>Assignments created by an administrator will appear here.</p></div></div>
        ) : (
          <div className="rep-assignment-list">
            {activeAssignments.map((item) => (
              <article className="rep-assignment-row" key={item.id}>
                <div><strong>{item.representativeName}</strong><p>{item.className}</p><small>Assigned {new Date(item.assignedAt).toLocaleDateString()}</small></div>
                <button className="rep-revoke-button" type="button" disabled={saving} onClick={() => void revokeAssignment(item.id)}>Revoke</button>
              </article>
            ))}
          </div>
        )}
      </section>

      <section className="surface-panel rep-list-panel">
        <div className="panel-heading"><div><p className="eyebrow">AUDIT TRAIL</p><h2>Revoked assignments</h2></div><span className="panel-code">{revokedAssignments.length} RETAINED</span></div>
        {revokedAssignments.length === 0 ? <p className="rep-empty-hint">Revoked assignments will remain visible here for accountability.</p> : (
          <div className="rep-assignment-list">
            {revokedAssignments.map((item) => (
              <article className="rep-assignment-row revoked" key={item.id}>
                <div><strong>{item.representativeName}</strong><p>{item.className}</p><small>Revoked {item.revokedAt ? new Date(item.revokedAt).toLocaleString() : ""} by {item.revokedByName}</small></div>
                <span className="rep-revoked-label">Revoked</span>
              </article>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
