"use client";
import { useState, type FormEvent } from "react";
import { createClient } from "@/lib/supabase/client";

export function ForgotPasswordForm() {
  const [email, setEmail] = useState("");
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setNotice("");
    setError("");
    try {
      const { error: resetError } = await createClient().auth.resetPasswordForEmail(email.trim(), {
        redirectTo: window.location.origin + "/auth/callback?next=%2Fupdate-password",
      });
      if (resetError) throw new Error("Password recovery is temporarily unavailable. Try again later.");
      setNotice("If an account exists for this email, a recovery link has been sent. Check your inbox.");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Password recovery is temporarily unavailable.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="space-y-4" onSubmit={submit}>
      <label className="block text-sm font-medium" htmlFor="recovery-email">Email address</label>
      <input id="recovery-email" type="email" autoComplete="email" required maxLength={254}
        value={email} onChange={(event) => setEmail(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <button type="submit" disabled={busy || !email.trim()}
        className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
        {busy ? "Sending…" : "Send recovery link"}
      </button>
      {notice && <p role="status" aria-live="polite" className="text-sm text-emerald-800">{notice}</p>}
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
    </form>
  );
}
