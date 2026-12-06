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
      const { data: sessionData, error: sessionError } = await supabase.auth.getSession();
      if (sessionError || !sessionData.session?.access_token) {
        throw sessionError ?? new Error("Your session has expired. Sign in again.");
      }

      const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
      const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
      if (!supabaseUrl || !publishableKey) throw new Error("Password recovery is not configured.");

      const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/complete-student-password-reset`, {
        method: "POST",
        headers: {
          apikey: publishableKey,
          Authorization: `Bearer ${sessionData.session.access_token}`,
          "Content-Type": "application/json",
        },
        cache: "no-store",
        body: JSON.stringify({ password }),
      });
      const result = await response.json() as { completed?: boolean; error?: string };
      if (!response.ok || result.completed !== true) {
        throw new Error(result.error ?? "Password reset could not be completed.");
      }

      setPassword("");
      setConfirmation("");
      await supabase.auth.signOut({ scope: "local" });
      router.replace("/login");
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
