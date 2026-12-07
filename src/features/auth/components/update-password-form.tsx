"use client";
import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export function UpdatePasswordForm() {
  const router = useRouter();
  const [password, setPassword] = useState("");
  const [confirmation, setConfirmation] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");
    if (password.length < 12) {
      setError("Use at least 12 characters for your new password.");
      return;
    }
    if (password !== confirmation) {
      setError("The password confirmation does not match.");
      return;
    }
    setBusy(true);
    try {
      const supabase = createClient();
      const { data, error: userError } = await supabase.auth.getUser();
      if (userError || !data.user) throw new Error("Your recovery session is missing or expired. Request a new link.");
      const { error: updateError } = await supabase.auth.updateUser({ password });
      if (updateError) throw new Error("The password could not be updated. Request a new recovery link.");
      setPassword("");
      setConfirmation("");
      router.replace("/onboarding");
      router.refresh();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "The password could not be updated.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="space-y-3" onSubmit={submit}>
      <label className="block text-sm font-medium" htmlFor="new-password">New password</label>
      <input id="new-password" type="password" autoComplete="new-password" required minLength={12} maxLength={256}
        value={password} onChange={(event) => setPassword(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <label className="block text-sm font-medium" htmlFor="confirm-password">Confirm new password</label>
      <input id="confirm-password" type="password" autoComplete="new-password" required minLength={12} maxLength={256}
        value={confirmation} onChange={(event) => setConfirmation(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <button type="submit" disabled={busy || password.length < 12 || !confirmation}
        className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
        {busy ? "Updating…" : "Update password"}
      </button>
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
    </form>
  );
}
