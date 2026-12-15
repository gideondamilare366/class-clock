"use client";

import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export function AdminLoginForm() {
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
      const supabase = createClient();
      const { data: signedIn, error: signInError } = await supabase.auth.signInWithPassword({
        email: email.trim(),
        password,
      });
      if (signInError || !signedIn.user) throw signInError ?? new Error("Authentication did not return a user.");

      const { data: platformRole, error: roleError } = await supabase
        .from("platform_roles")
        .select("role")
        .eq("user_id", signedIn.user.id)
        .eq("role", "super_admin")
        .is("revoked_at", null)
        .maybeSingle();
      if (roleError) throw roleError;

      let hasInstitutionAdminRole = false;
      if (!platformRole) {
        const { data: adminMembership, error: membershipError } = await supabase
          .from("institution_memberships")
          .select("id")
          .eq("user_id", signedIn.user.id)
          .eq("role", "admin")
          .eq("status", "active")
          .limit(1)
          .maybeSingle();
        if (membershipError) throw membershipError;
        hasInstitutionAdminRole = Boolean(adminMembership);
      }

      if (!platformRole && !hasInstitutionAdminRole) {
        await supabase.auth.signOut({ scope: "local" });
        throw new Error("This account has no administrative role.");
      }

      const { data: assurance, error: assuranceError } =
        await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
      if (assuranceError) throw assuranceError;

      router.replace(
        assurance.currentLevel === "aal2"
          ? platformRole?.role === "super_admin" ? "/super-admin" : "/admin"
          : "/mfa-required",
      );
      router.refresh();
    } catch {
      setError("Unable to sign in with those details. Check your credentials or contact the project owner.");
      setPassword("");
    } finally {
      setBusy(false);
    }
  }

  async function continueWithGoogle() {
    setBusy(true);
    setError("");
    try {
      const supabase = createClient();
      const { error: oauthError } = await supabase.auth.signInWithOAuth({
        provider: "google",
        options: {
          redirectTo: `${window.location.origin}/auth/callback?next=%2Fadmin`,
        },
      });
      if (oauthError) throw oauthError;
    } catch {
      setError("Google sign-in could not start. Check that Google is enabled in the Class Clock Supabase Auth settings.");
      setBusy(false);
    }
  }

  return (
    <div className="admin-login-form-wrap">
      <button type="button" onClick={() => void continueWithGoogle()} disabled={busy}
        className="mb-5 w-full rounded-xl border border-neutral-300 px-4 py-3 font-medium text-neutral-800 disabled:opacity-60">
        {busy ? "Connecting…" : "Continue with Google"}
      </button>
      <div className="mb-5 flex items-center gap-3 text-xs uppercase tracking-wide text-neutral-400">
        <span className="h-px flex-1 bg-neutral-200" /><span>or use email</span><span className="h-px flex-1 bg-neutral-200" />
      </div>
      <form className="admin-login-form" onSubmit={submit} aria-busy={busy}>
        <label htmlFor="admin-email">Administrator email</label>
        <input
          id="admin-email"
          type="email"
          autoComplete="username"
          value={email}
          onChange={(event) => setEmail(event.target.value)}
          required
          disabled={busy}
        />
        <label htmlFor="admin-password">Password</label>
        <input
          id="admin-password"
          type="password"
          autoComplete="current-password"
          value={password}
          onChange={(event) => setPassword(event.target.value)}
          required
          disabled={busy}
        />
        <button type="submit" disabled={busy || !email.trim() || !password}>
          {busy ? "Verifying…" : "Sign in securely"}
        </button>
        {error && <p role="alert" aria-live="polite">{error}</p>}
      </form>
    </div>
  );
}
