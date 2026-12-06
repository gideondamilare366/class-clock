"use client";

import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export function StudentPasswordResetForm() {
  const router = useRouter();
  const [password, setPassword] = useState("");
  const [confirmation, setConfirmation] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");
    if (password.length < 12 || password !== confirmation) {
      setError(password !== confirmation ? "The passwords do not match." : "Use at least 12 characters.");
      return;
    }

    setBusy(true);
    try {
      const supabase = createClient();
      const { error: updateError } = await supabase.auth.updateUser({ password });
      if (updateError) throw updateError;

      const { data: completed, error: completeError } =
        await supabase.rpc("complete_student_password_reset");
      if (completeError || completed !== true) {
        throw completeError ?? new Error("Password reset completion was not recorded.");
      }

      setPassword("");
      setConfirmation("");
      router.replace("/");
      router.refresh();
    } catch {
      setError("The password change could not be completed. Your account remains restricted until this step succeeds.");
      setPassword("");
      setConfirmation("");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="student-password-reset-form" onSubmit={submit}>
      <label htmlFor="new-student-password">New password</label>
      <input
        id="new-student-password"
        type="password"
        autoComplete="new-password"
        minLength={12}
        maxLength={256}
        value={password}
        onChange={(event) => setPassword(event.target.value)}
        required
      />
      <label htmlFor="confirm-student-password">Confirm new password</label>
      <input
        id="confirm-student-password"
        type="password"
        autoComplete="new-password"
        minLength={12}
        maxLength={256}
        value={confirmation}
        onChange={(event) => setConfirmation(event.target.value)}
        required
      />
      <button type="submit" disabled={busy || password.length < 12 || !confirmation}>
        {busy ? "Updating password…" : "Save new password"}
      </button>
      {error && <p role="alert" aria-live="polite">{error}</p>}
    </form>
  );
}
