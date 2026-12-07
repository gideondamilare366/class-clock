"use client";
import { useCallback, useEffect, useState } from "react";

type PendingRequest = {
  id: string; institutionId: string; institutionName: string; userId: string;
  fullName: string; departmentId: string | null; departmentName: string; matricNumber: string; submittedAt: string;
};
type Payload = {
  institutions: { id: string; name: string }[];
  departments: { id: string; institution_id: string; name: string }[];
  pending: PendingRequest[];
};

export function StudentMatricVerification() {
  const [pending, setPending] = useState<PendingRequest[]>([]);
  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState("");
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [evidenceById, setEvidenceById] = useState<Record<string, string>>({});
  const [cohortById, setCohortById] = useState<Record<string, { departmentId: string; academicLevel: string }>>({});
  const [departments, setDepartments] = useState<Payload["departments"]>([]);

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const response = await fetch("/api/matric-verification", {
        method: "GET", credentials: "same-origin", cache: "no-store",
        headers: { Accept: "application/json" },
      });
      const result = await response.json() as Payload & { error?: string };
      if (!response.ok) throw new Error(result.error ?? "Could not load verification requests.");
      setPending(result.pending);
      setDepartments(result.departments ?? []);
      setCohortById((current) => Object.fromEntries(result.pending.map((item) => [
        item.id,
        current[item.id] ?? {
          departmentId: item.departmentId ?? result.departments.find((department) => department.institution_id === item.institutionId)?.id ?? "",
          academicLevel: "",
        },
      ])));
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not load verification requests.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    let active = true;
    fetch("/api/matric-verification", { credentials: "same-origin", cache: "no-store" })
      .then(async (response) => {
        const result = await response.json() as Payload & { error?: string };
        if (!response.ok) throw new Error(result.error ?? "Could not load verification requests.");
        if (active) {
          setPending(result.pending);
          setDepartments(result.departments ?? []);
          setCohortById((current) => Object.fromEntries(result.pending.map((item) => [
            item.id,
            current[item.id] ?? {
              departmentId: item.departmentId ?? result.departments.find((department) => department.institution_id === item.institutionId)?.id ?? "",
              academicLevel: "",
            },
          ])));
        }
      })
      .catch((cause: unknown) => {
        if (active) setError(cause instanceof Error ? cause.message : "Could not load verification requests.");
      })
      .finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
  }, []);

  async function decide(item: PendingRequest, verified: boolean) {
    const action = verified ? "Verify" : "Reject";
    const evidenceReference = (evidenceById[item.id] ?? "").trim();
    if (evidenceReference.length < 8 || evidenceReference.length > 500) {
      setError("Enter an evidence reference between 8 and 500 characters before deciding.");
      return;
    }
    const cohort = cohortById[item.id];
    if (verified && (!cohort?.departmentId || !cohort.academicLevel)) {
      setError("Choose the confirmed department and academic level before verifying this student.");
      return;
    }
    if (!window.confirm(action + " " + item.matricNumber + " for " + item.fullName + "? The evidence reference will be audit logged.")) return;
    setBusyId(item.id);
    setError("");
    setNotice("");
    try {
      const response = await fetch("/api/matric-verification", {
        method: "POST", credentials: "same-origin", cache: "no-store",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({
          membershipId: item.id,
          verified,
          method: "admin_roster_review",
          evidenceReference,
          departmentId: verified ? cohort.departmentId : null,
          academicLevel: verified ? cohort.academicLevel : null,
        }),
      });
      const result = await response.json() as { error?: string };
      if (!response.ok) throw new Error(result.error ?? "Verification decision failed.");
      setPending((current) => current.filter((row) => row.id !== item.id));
      setEvidenceById((current) => { const next = { ...current }; delete next[item.id]; return next; });
      setNotice(verified
        ? "Matric number verified for " + item.fullName + ". Academic access is now eligible under normal enrollment and RLS rules."
        : "Matric number rejected for " + item.fullName + ". Academic access remains locked.");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Verification decision failed.");
    } finally {
      setBusyId("");
    }
  }

  return (
    <div className="space-y-6">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-xs font-semibold uppercase tracking-[0.16em] text-emerald-700">IDENTITY CONTROL</p>
          <h1 className="mt-2 text-3xl font-semibold tracking-tight text-neutral-950">Matric verification</h1>
          <p className="mt-2 max-w-2xl text-sm leading-6 text-neutral-600">
            Compare student-submitted matric numbers against an institution-approved source before deciding. Record the source and reference ID, not sensitive personal details. Email or Google verification does not prove institutional identity. Every decision is checked by the database and audit logged.
          </p>
        </div>
        <button type="button" onClick={() => void load()} disabled={loading || Boolean(busyId)}
          className="rounded-xl border border-neutral-300 px-4 py-2.5 text-sm font-semibold text-neutral-800 disabled:opacity-60">Refresh queue</button>
      </header>

      {notice && <p role="status" aria-live="polite" className="rounded-xl bg-emerald-50 px-4 py-3 text-sm text-emerald-900">{notice}</p>}
      {error && <p role="alert" aria-live="polite" className="rounded-xl bg-red-50 px-4 py-3 text-sm text-red-800">{error}</p>}

      <section className="rounded-2xl border border-neutral-200 bg-white p-5 shadow-sm">
        <div className="flex items-center justify-between gap-3 border-b border-neutral-100 pb-4">
          <div><h2 className="font-semibold text-neutral-950">Pending requests</h2><p className="mt-1 text-sm text-neutral-500">Only active Student memberships in institutions you administer.</p></div>
          <span className="rounded-full bg-amber-50 px-3 py-1 text-xs font-semibold text-amber-900">{pending.length} pending</span>
        </div>
        {loading ? <p className="py-8 text-sm text-neutral-500">Loading verification queue…</p> :
          pending.length === 0 ? (
            <div className="py-10 text-center"><p className="font-medium text-neutral-900">No pending matric requests</p><p className="mt-1 text-sm text-neutral-500">New student submissions will appear here.</p></div>
          ) : (
            <div className="divide-y divide-neutral-100">
              {pending.map((item) => (
                <article key={item.id} className="grid gap-4 py-5 md:grid-cols-[1fr_auto] md:items-center">
                  <div className="min-w-0">
                    <p className="font-semibold text-neutral-950">{item.fullName}</p>
                    <p className="mt-1 break-all font-mono text-sm text-neutral-800">{item.matricNumber}</p>
                    <p className="mt-1 text-xs text-neutral-500">{item.institutionName} · {item.departmentName}</p>
                    <div className="mt-3 grid max-w-xl gap-3 sm:grid-cols-2">
                      <label className="grid gap-1 text-xs font-semibold text-neutral-700">
                        Confirm department
                        <select
                          value={cohortById[item.id]?.departmentId ?? ""}
                          onChange={(event) => setCohortById((current) => ({ ...current, [item.id]: { departmentId: event.target.value, academicLevel: current[item.id]?.academicLevel ?? "" } }))}
                          className="rounded-lg border border-neutral-300 bg-white px-3 py-2 text-sm text-neutral-900"
                        >
                          <option value="">Choose department</option>
                          {departments.filter((department) => department.institution_id === item.institutionId).map((department) => (
                            <option key={department.id} value={department.id}>{department.name}</option>
                          ))}
                        </select>
                      </label>
                      <label className="grid gap-1 text-xs font-semibold text-neutral-700">
                        Verified academic level
                        <select
                          value={cohortById[item.id]?.academicLevel ?? ""}
                          onChange={(event) => setCohortById((current) => ({ ...current, [item.id]: { departmentId: current[item.id]?.departmentId ?? item.departmentId ?? "", academicLevel: event.target.value } }))}
                          className="rounded-lg border border-neutral-300 bg-white px-3 py-2 text-sm text-neutral-900"
                        >
                          <option value="">Choose level</option>
                          {["100", "200", "300", "400", "500", "600"].map((level) => <option key={level} value={level}>{level} Level</option>)}
                        </select>
                      </label>
                    </div>
                    <p className="mt-1 text-xs text-neutral-400">Submitted {new Date(item.submittedAt).toLocaleString()}</p>
                    <label htmlFor={"evidence-" + item.id} className="mt-3 block text-xs font-semibold text-neutral-700">Evidence reference (required)</label>
                    <input
                      id={"evidence-" + item.id}
                      value={evidenceById[item.id] ?? ""}
                      onChange={(event) => setEvidenceById((current) => ({ ...current, [item.id]: event.target.value }))}
                      maxLength={500}
                      placeholder="Approved source name and record/reference ID"
                      className="mt-1 w-full max-w-xl rounded-lg border border-neutral-300 px-3 py-2 text-sm text-neutral-900 outline-none focus:border-emerald-700 focus:ring-2 focus:ring-emerald-700/15"
                    />
                  </div>
                  <div className="flex flex-wrap gap-2">
                    <button type="button" disabled={Boolean(busyId)} onClick={() => void decide(item, true)}
                      className="rounded-xl bg-emerald-800 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50">
                      {busyId === item.id ? "Saving…" : "Verify"}
                    </button>
                    <button type="button" disabled={Boolean(busyId)} onClick={() => void decide(item, false)}
                      className="rounded-xl border border-red-200 px-4 py-2.5 text-sm font-semibold text-red-800 disabled:opacity-50">Reject</button>
                  </div>
                </article>
              ))}
            </div>
          )}
      </section>
      <p className="text-xs leading-5 text-neutral-500">
        Verification requires AAL2, is institution-scoped, prevents self-verification and is audit logged. If a matric number is already linked to another account, do not transfer it automatically. Escalate the identity conflict for institution review.
      </p>
    </div>
  );
}
