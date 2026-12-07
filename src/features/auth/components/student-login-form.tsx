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
    <div className="w-full min-w-0 space-y-5">
      <button type="button" onClick={() => void continueWithGoogle()} disabled={busy}
        className="min-h-12 w-full rounded-xl border border-[#3a4968] bg-[#182541] px-4 py-3 text-sm font-semibold text-[#edf2ff] transition-colors hover:border-[#8f83f5] hover:bg-[#222b4a] disabled:cursor-not-allowed disabled:opacity-60">
        {busy ? "Connecting…" : "Continue with Google"}
      </button>
      <div className="flex min-w-0 items-center gap-3 text-[11px] uppercase tracking-[0.14em] text-[#8190ad]">
        <span className="h-px min-w-0 flex-1 bg-[#293653]" /><span className="shrink-0">or use email</span><span className="h-px min-w-0 flex-1 bg-[#293653]" />
      </div>
      <form className="w-full min-w-0 space-y-4" onSubmit={submit}>
        <div className="grid min-w-0 gap-2">
          <label className="text-sm font-medium text-[#cbd5eb]" htmlFor="student-email">Email address</label>
          <input id="student-email" type="email" autoComplete="email" inputMode="email" autoCapitalize="none" spellCheck={false} required maxLength={254}
            value={email} onChange={(event) => setEmail(event.target.value)} disabled={busy}
            className="min-h-12 w-full min-w-0 rounded-xl border border-[#354361] bg-[#0b1426] px-4 py-3 text-base text-[#eef2ff] outline-none placeholder:text-[#71809d] focus:border-[#9c91ff] focus:ring-2 focus:ring-[#8276e8]/25 disabled:opacity-60" />
        </div>
        <div className="grid min-w-0 gap-2">
          <label className="text-sm font-medium text-[#cbd5eb]" htmlFor="student-password">Password</label>
          <input id="student-password" type="password" autoComplete="current-password" required maxLength={256}
            value={password} onChange={(event) => setPassword(event.target.value)} disabled={busy}
            className="min-h-12 w-full min-w-0 rounded-xl border border-[#354361] bg-[#0b1426] px-4 py-3 text-base text-[#eef2ff] outline-none placeholder:text-[#71809d] focus:border-[#9c91ff] focus:ring-2 focus:ring-[#8276e8]/25 disabled:opacity-60" />
        </div>
        <button type="submit" disabled={busy || !email.trim() || !password}
          className="min-h-12 w-full rounded-xl bg-gradient-to-r from-[#7568e8] to-[#4c8fe1] px-4 py-3 text-sm font-bold text-white shadow-[0_8px_24px_rgba(94,104,224,.2)] transition-transform hover:-translate-y-0.5 disabled:cursor-not-allowed disabled:opacity-60">
          {busy ? "Signing in…" : "Sign in"}
        </button>
      </form>
      {error && <p role="alert" aria-live="polite" className="break-words rounded-lg border border-[#663b53] bg-[#321d32] px-3 py-2 text-sm leading-5 text-[#ffabb8]">{error}</p>}
      <p className="text-xs leading-5 text-[#8190ad]">Matric number is not used as a password or initial login credential.</p>
    </div>
  );
}
