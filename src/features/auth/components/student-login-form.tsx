"use client";
import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export function StudentLoginForm() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setError("");
    try {
      const { error: signInError } = await createClient().auth.signInWithPassword({
        email: email.trim(),
        password,
      });
      if (signInError) throw new Error("Unable to sign in with those details.");
      setPassword("");
      router.replace("/onboarding");
      router.refresh();
    } catch (cause) {
      setPassword("");
      setError(cause instanceof Error ? cause.message : "Unable to sign in with those details.");
    } finally {
      setBusy(false);
    }
  }

  async function continueWithGoogle() {
    setBusy(true);
    setError("");
    try {
      const { error: oauthError } = await createClient().auth.signInWithOAuth({
        provider: "google",
        options: {
          redirectTo: window.location.origin + "/auth/callback?next=%2Fonboarding",
        },
      });
      if (oauthError) throw new Error("Google sign-in is currently unavailable.");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Google sign-in is currently unavailable.");
      setBusy(false);
    }
  }

  return (
    <div className="space-y-5">
      <button type="button" onClick={() => void continueWithGoogle()} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3 font-medium text-neutral-800 disabled:opacity-60">
        {busy ? "Connecting…" : "Continue with Google"}
      </button>
      <div className="flex items-center gap-3 text-xs uppercase tracking-wide text-neutral-400">
        <span className="h-px flex-1 bg-neutral-200" /><span>or use email</span><span className="h-px flex-1 bg-neutral-200" />
      </div>
      <form className="space-y-3" onSubmit={submit} aria-busy={busy}>
        <label className="block text-sm font-medium" htmlFor="student-email">Email address</label>
        <input id="student-email" type="email" autoComplete="email" required maxLength={254}
          value={email} onChange={(event) => setEmail(event.target.value)} disabled={busy}
          className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
        <label className="block text-sm font-medium" htmlFor="student-password">Password</label>
        <input id="student-password" type="password" autoComplete="current-password" required
          maxLength={256} value={password}
          onChange={(event) => setPassword(event.target.value)} disabled={busy}
          className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
        <button type="submit" disabled={busy || !email.trim() || !password}
          className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
          {busy ? "Signing in…" : "Sign in"}
        </button>
      </form>
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
      <p className="text-sm text-neutral-500">Matric number is not used as a password or initial login credential.</p>
    </div>
  );
}
