"use client";

import { useCallback, useEffect, useMemo, useState, type ChangeEvent } from "react";

type Institution = { id: string; name: string };
type Department = { id: string; institution_id: string; name: string; code: string | null };
type RosterRow = {
  id: string;
  institution_id: string;
  department_id: string;
  matric_number: string;
  display_name: string | null;
  status: "pending_claim" | "claimed" | "suspended" | "revoked";
  password_reset_required: boolean;
  imported_at: string;
  claim: { status: string; expiresAt: string | null };
};
type RosterResponse = {
  institutions: Institution[];
  departments: Department[];
  roster: RosterRow[];
};

type PreviewRow = { matricNumber: string; displayName: string | null };

function parseCsv(source: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = "";
  let quoted = false;

  for (let index = 0; index < source.length; index += 1) {
    const char = source[index];
    if (quoted) {
      if (char === '"' && source[index + 1] === '"') {
        field += '"';
        index += 1;
      } else if (char === '"') {
        quoted = false;
      } else {
        field += char;
      }
    } else if (char === '"') {
      if (field.length) throw new Error("CSV contains an invalid quote.");
      quoted = true;
    } else if (char === ",") {
      row.push(field);
      field = "";
    } else if (char === "\n" || char === "\r") {
      if (char === "\r" && source[index + 1] === "\n") index += 1;
      row.push(field);
      if (row.some((cell) => cell.trim())) rows.push(row);
      row = [];
      field = "";
    } else {
      field += char;
    }
  }

  if (quoted) throw new Error("CSV contains an unclosed quoted field.");
  row.push(field);
  if (row.some((cell) => cell.trim())) rows.push(row);
  return rows;
}

export function StudentRosterManagement() {
  const [data, setData] = useState<RosterResponse>({ institutions: [], departments: [], roster: [] });
  const [institutionId, setInstitutionId] = useState("");
  const [departmentId, setDepartmentId] = useState("");
  const [preview, setPreview] = useState<PreviewRow[]>([]);
  const [fileName, setFileName] = useState("");
  const [issuedCode, setIssuedCode] = useState<{ matric: string; code: string; expiresAt: string } | null>(null);
  const [temporaryPassword, setTemporaryPassword] = useState<{ matric: string; password: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const departments = useMemo(
    () => data.departments.filter((item) => item.institution_id === institutionId),
    [data.departments, institutionId],
  );
  const selectedDepartmentId = departments.some((item) => item.id === departmentId)
    ? departmentId
    : departments[0]?.id ?? "";

  const load = useCallback(async () => {
    try {
      const response = await fetch("/api/student-roster", { cache: "no-store" });
      const result = await response.json() as RosterResponse & { error?: string };
      if (!response.ok) throw new Error(result.error ?? "Could not load roster.");
      setData(result);
      setInstitutionId((current) => current || result.institutions[0]?.id || "");
      setDepartmentId((current) => current || result.departments[0]?.id || "");
      setError("");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not load roster.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    let active = true;
    fetch("/api/student-roster", { cache: "no-store" })
      .then(async (response) => {
        const result = await response.json() as RosterResponse & { error?: string };
        if (!response.ok) throw new Error(result.error ?? "Could not load roster.");
        return result;
      })
      .then((result) => {
        if (!active) return;
        setData(result);
        setInstitutionId((current) => current || result.institutions[0]?.id || "");
        setDepartmentId((current) => current || result.departments[0]?.id || "");
        setError("");
      })
      .catch((cause: unknown) => {
        if (active) setError(cause instanceof Error ? cause.message : "Could not load roster.");
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
    };
  }, []);

  async function readFile(event: ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0];
    setPreview([]);
    setFileName("");
    setError("");
    setNotice("");
    if (!file) return;
    if (file.size > 2 * 1024 * 1024) {
      setError("Choose a CSV file smaller than 2 MB.");
      event.target.value = "";
      return;
    }

    try {
      const matrix = parseCsv(await file.text());
      if (!matrix.length) throw new Error("The CSV file is empty.");
      const headers = matrix[0].map((value, index) =>
        (index === 0 ? value.replace(/^\uFEFF/, "") : value).trim().toLowerCase(),
      );
      const matricIndex = headers.indexOf("matric_number");
      const nameIndex = headers.indexOf("display_name");
      if (matricIndex < 0) throw new Error("CSV must include a matric_number column.");

      const seen = new Set<string>();
      const rows = matrix.slice(1).map((line) => {
        const matricNumber = (line[matricIndex] ?? "").trim();
        const displayName = nameIndex >= 0 ? (line[nameIndex] ?? "").trim() : "";
        if (matricNumber.length < 2 || matricNumber.length > 64 || displayName.length > 120) {
          throw new Error("A row has an empty or invalid matric number or an overlong display name.");
        }
        if (seen.has(matricNumber)) throw new Error("The CSV contains duplicate matric numbers.");
        seen.add(matricNumber);
        return { matricNumber, displayName: displayName || null };
      });

      if (!rows.length || rows.length > 500) throw new Error("The CSV must contain between 1 and 500 student rows.");
      setPreview(rows);
      setFileName(file.name);
      setNotice(`${rows.length} rows validated locally. Nothing has been imported yet.`);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not read this CSV file.");
      event.target.value = "";
    }
  }

  async function importRoster() {
    if (!institutionId || !selectedDepartmentId || !preview.length) return;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const response = await fetch("/api/student-roster", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        cache: "no-store",
        body: JSON.stringify({
          action: "import",
          rows: preview.map((row) => ({
            institutionId,
            departmentId: selectedDepartmentId,
            matricNumber: row.matricNumber,
            displayName: row.displayName,
          })),
        }),
      });
      const result = await response.json() as { importedCount?: number; error?: string };
      if (!response.ok) throw new Error(result.error ?? "Roster import failed.");
      setPreview([]);
      setFileName("");
      setNotice(`${result.importedCount ?? 0} roster rows imported successfully.`);
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Roster import failed.");
    } finally {
      setBusy(false);
    }
  }

  async function rosterAction(action: "issue-claim" | "revoke-claim" | "suspend" | "reactivate" | "reset-password", row: RosterRow) {
    if (action === "revoke-claim" && !window.confirm(`Revoke the pending claim for ${row.matric_number}? The existing code will stop working.`)) return;
    if (action === "suspend" && !window.confirm(`Suspend the account for ${row.matric_number}? Their active membership access will be blocked.`)) return;
    if (action === "reactivate" && !window.confirm(`Reactivate the account for ${row.matric_number}?`)) return;
    if (action === "reset-password" && !window.confirm(`Issue a temporary password for ${row.matric_number}? The student must set a new password before accessing Class Clock data.`)) return;

    setBusy(true);
    setError("");
    setNotice("");
    try {
      const method = action === "suspend" || action === "reactivate" ? "PATCH" : "POST";
      const response = await fetch("/api/student-roster", {
        method,
        headers: { "Content-Type": "application/json" },
        cache: "no-store",
        body: JSON.stringify({ action, rosterId: row.id }),
      });
      const result = await response.json() as { claimCode?: string; expiresAt?: string; temporaryPassword?: string; error?: string };
      if (!response.ok) throw new Error(result.error ?? "The requested action was not completed.");

      if (action === "issue-claim" && result.claimCode && result.expiresAt) {
        setIssuedCode({ matric: row.matric_number, code: result.claimCode, expiresAt: result.expiresAt });
        setNotice("The claim code is shown once. Deliver it out-of-band and do not paste it into chat or logs.");
      } else if (action === "reset-password" && result.temporaryPassword) {
        setTemporaryPassword({ matric: row.matric_number, password: result.temporaryPassword });
        setNotice("The temporary password is shown once. Deliver it out-of-band; the student must change it before using the workspace.");
      } else {
        setNotice("The roster action completed.");
      }
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "The requested action failed.");
    } finally {
      setBusy(false);
    }
  }

  async function copyCode() {
    if (!issuedCode) return;
    try {
      await navigator.clipboard.writeText(issuedCode.code);
      setNotice("Claim code copied. Deliver it through the approved out-of-band channel.");
    } catch {
      setError("Clipboard access was blocked. Select and copy the code manually.");
    }
  }

  return (
    <div className="roster-workspace">
      <header className="roster-header">
        <div>
          <p className="eyebrow">IDENTITY OPERATIONS</p>
          <h1>Student roster</h1>
          <p>Import approved student records, issue single-use claims and manage account status.</p>
        </div>
        <button type="button" className="secondary-button" disabled={loading || busy} onClick={() => { setLoading(true); void load(); }}>Refresh</button>
      </header>

      {notice && <p className="roster-notice" role="status" aria-live="polite">{notice}</p>}
      {error && <p className="roster-error" role="alert">{error}</p>}

      {issuedCode && (
        <section className="claim-code-panel" aria-labelledby="claim-code-title">
          <div>
            <p className="eyebrow">ONE-TIME SECRET</p>
            <h2 id="claim-code-title">Claim code for {issuedCode.matric}</h2>
            <p>This code is displayed only in this response. It cannot be retrieved later.</p>
          </div>
          <code>{issuedCode.code}</code>
          <p>Expires: {new Date(issuedCode.expiresAt).toLocaleString()}</p>
          <div className="roster-actions">
            <button type="button" onClick={() => void copyCode()}>Copy code</button>
            <button type="button" className="secondary-button" onClick={() => setIssuedCode(null)}>Close and clear</button>
          </div>
        </section>
      )}

      {temporaryPassword && (
        <section className="claim-code-panel" aria-labelledby="temporary-password-title">
          <div><p className="eyebrow">ONE-TIME CREDENTIAL</p><h2 id="temporary-password-title">Temporary password for {temporaryPassword.matric}</h2><p>The student is blocked from Student data until they set a new password.</p></div>
          <code>{temporaryPassword.password}</code>
          <div className="roster-actions">
            <button type="button" onClick={() => void navigator.clipboard.writeText(temporaryPassword.password)}>Copy temporary password</button>
            <button type="button" className="secondary-button" onClick={() => setTemporaryPassword(null)}>Close and clear</button>
          </div>
        </section>
      )}

      <section className="roster-panel" aria-labelledby="import-title">
        <div className="roster-panel-heading">
          <div><p className="eyebrow">ROSTER-FIRST ACTIVATION</p><h2 id="import-title">Import approved roster</h2></div>
          <span className="panel-code">CSV · MAX 500 ROWS</span>
        </div>
        <p className="roster-help">CSV columns: <code>matric_number</code> and optional <code>display_name</code>. Institution and department are selected here. Import only an institution-approved roster file.</p>
        <div className="roster-select-grid">
          <label>Institution
            <select value={institutionId} onChange={(event) => setInstitutionId(event.target.value)} disabled={busy || !data.institutions.length}>
              {data.institutions.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
            </select>
          </label>
          <label>Department
            <select value={selectedDepartmentId} onChange={(event) => setDepartmentId(event.target.value)} disabled={busy || !departments.length}>
              {departments.map((item) => <option key={item.id} value={item.id}>{item.name}{item.code ? ` · ${item.code}` : ""}</option>)}
            </select>
          </label>
        </div>
        <label className="roster-file-label" htmlFor="roster-csv">Choose CSV file</label>
        <input id="roster-csv" type="file" accept=".csv,text/csv" onChange={readFile} disabled={busy || !institutionId || !selectedDepartmentId} />
        {fileName && <p className="roster-help">Selected: {fileName}</p>}
        {preview.length > 0 && (
          <div className="roster-preview">
            <div className="roster-preview-heading"><strong>Import preview</strong><span>{preview.length} rows</span></div>
            <div className="roster-table-scroll">
              <table>
                <thead><tr><th>Matric number</th><th>Display name</th></tr></thead>
                <tbody>{preview.slice(0, 5).map((row, index) => <tr key={`${row.matricNumber}-${index}`}><td>{row.matricNumber}</td><td>{row.displayName || "Not supplied"}</td></tr>)}</tbody>
              </table>
            </div>
            {preview.length > 5 && <p className="roster-help">Showing the first five rows only.</p>}
            <button type="button" onClick={() => void importRoster()} disabled={busy || !institutionId || !selectedDepartmentId}>
              {busy ? "Importing…" : `Import ${preview.length} roster rows`}
            </button>
          </div>
        )}
      </section>

      <section className="roster-panel" aria-labelledby="records-title">
        <div className="roster-panel-heading">
          <div><p className="eyebrow">VERIFIED SOURCE RECORDS</p><h2 id="records-title">Roster records</h2></div>
          <span className="panel-code">{data.roster.length} RECORDS</span>
        </div>
        {loading ? <p className="roster-empty">Loading roster records…</p> :
          data.roster.length === 0 ? <p className="roster-empty">No roster records have been imported. No student accounts can be claimed until approved records exist.</p> : (
            <div className="roster-table-scroll">
              <table>
                <thead><tr><th>Matric number</th><th>Name</th><th>Account</th><th>Claim</th><th>Actions</th></tr></thead>
                <tbody>
                  {data.roster.map((row) => (
                    <tr key={row.id}>
                      <td>{row.matric_number}</td>
                      <td>{row.display_name || "Not supplied"}</td>
                      <td><span className={`roster-status roster-status-${row.status}`}>{row.status.replace("_", " ")}</span></td>
                      <td>{row.claim.status}{row.claim.expiresAt ? <small>Expires {new Date(row.claim.expiresAt).toLocaleDateString()}</small> : null}{row.password_reset_required ? <small>Password reset required</small> : null}</td>
                      <td>
                        <div className="roster-row-actions">
                          {row.status === "pending_claim" && row.claim.status !== "active" && (
                            <button type="button" onClick={() => void rosterAction("issue-claim", row)} disabled={busy}>Issue claim</button>
                          )}
                          {row.status === "pending_claim" && row.claim.status === "active" && (
                            <button type="button" className="secondary-button" onClick={() => void rosterAction("revoke-claim", row)} disabled={busy}>Revoke claim</button>
                          )}
                          {row.status === "claimed" && (
                            <>
                              <button type="button" className="secondary-button" onClick={() => void rosterAction("reset-password", row)} disabled={busy}>Reset password</button>
                              <button type="button" className="danger-button" onClick={() => void rosterAction("suspend", row)} disabled={busy}>Suspend</button>
                            </>
                          )}
                          {row.status === "suspended" && (
                            <button type="button" onClick={() => void rosterAction("reactivate", row)} disabled={busy}>Reactivate</button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
      </section>
    </div>
  );
}
