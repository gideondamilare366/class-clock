"use client";
import { useState, type FormEvent } from "react";
import { createClient } from "@/lib/supabase/client";

export function StudentSignupForm() {
  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [matricNumber, setMatricNumber] = useState("");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");

  async function continueWithGoogle() {
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { error: oauthError } = await createClient().auth.signInWithOAuth({
        provider: "google",
        options: {
          redirectTo: window.location.origin + "/auth/callback?next=%2Fonboarding",
        },
      });
      if (oauthError) throw new Error("Google registration is currently unavailable.");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Google registration is currently unavailable.");
      setBusy(false);
    }
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (password !== confirmPassword) {
      setError("Your passwords do not match.");
      setNotice("");
      return;
    }
    setBusy(true);
    setNotice("");
    setError("");
    try {
      const { data, error: signUpError } = await createClient().auth.signUp({
        email: email.trim(),
        password,
        options: {
          emailRedirectTo: window.location.origin + "/auth/callback?next=%2Fonboarding",
          data: { full_name: fullName.trim(), matric_number: matricNumber.trim() || null },
        },
      });
      if (signUpError) throw new Error("Unable to start registration. Check the details or try signing in.");
      if (data.session && data.user?.email_confirmed_at) {
        window.location.assign("/onboarding");
        return;
      }
      if (data.session) {
        await createClient().auth.signOut({ scope: "local" });
        setNotice("Email confirmation is required before institution onboarding. Ask the project administrator to confirm that email verification is enabled.");
        setPassword("");
        setConfirmPassword("");
        return;
      }
      setPassword("");
      setConfirmPassword("");
      setNotice("If this address can be registered, a verification email has been sent. Verify the email before continuing to institution onboarding.");
    } catch (cause) {
      setPassword("");
      setConfirmPassword("");
      setError(cause instanceof Error ? cause.message : "Unable to start registration.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-4">
      <button type="button" onClick={() => void continueWithGoogle()} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3 font-medium text-neutral-800 disabled:opacity-60">
        {busy ? "Connecting…" : "Continue with Google"}
      </button>
      <div className="flex items-center gap-3 text-xs uppercase tracking-wide text-neutral-400">
        <span className="h-px flex-1 bg-neutral-200" /><span>or register with email</span><span className="h-px flex-1 bg-neutral-200" />
      </div>
      <form className="space-y-3" onSubmit={submit}>
      <label className="block text-sm font-medium" htmlFor="student-full-name">Full name</label>
      <input id="student-full-name" autoComplete="name" required minLength={2} maxLength={120}
        value={fullName} onChange={(event) => setFullName(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <label className="block text-sm font-medium" htmlFor="student-signup-email">Email address</label>
      <input id="student-signup-email" type="email" autoComplete="email" required maxLength={254}
        value={email} onChange={(event) => setEmail(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <label className="block text-sm font-medium" htmlFor="student-signup-matric">Matric number <span className="font-normal text-neutral-500">(optional)</span></label>
      <input id="student-signup-matric" autoComplete="off" maxLength={64}
        value={matricNumber} onChange={(event) => setMatricNumber(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <label className="block text-sm font-medium" htmlFor="student-signup-password">Password</label>
      <input id="student-signup-password" type="password" autoComplete="new-password" required
        minLength={12} maxLength={256} value={password}
        onChange={(event) => setPassword(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <label className="block text-sm font-medium" htmlFor="student-signup-confirm-password">Confirm password</label>
      <input id="student-signup-confirm-password" type="password" autoComplete="new-password" required
        minLength={12} maxLength={256} value={confirmPassword}
        onChange={(event) => setConfirmPassword(event.target.value)} disabled={busy}
        className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <p className="text-xs leading-5 text-neutral-500">Use at least 12 characters. You may provide your matric number now or leave it blank and add it after email verification. It is never used to sign in.</p>
      <button type="submit" disabled={busy || !fullName.trim() || !email.trim() || password.length < 12 || confirmPassword.length < 12}
        className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
        {busy ? "Creating account…" : "Create account"}
      </button>
      {notice && <p role="status" aria-live="polite" className="text-sm text-emerald-800">{notice}</p>}
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
      </form>
    </div>
  );
}
