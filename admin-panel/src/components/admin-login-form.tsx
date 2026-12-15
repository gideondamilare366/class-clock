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

  return (
    <form className="admin-login-form" onSubmit={submit}>
      <label htmlFor="admin-email">Administrator email</label>
      <input
        id="admin-email"
        type="email"
        autoComplete="username"
        value={email}
        onChange={(event) => setEmail(event.target.value)}
        required
      />
      <label htmlFor="admin-password">Password</label>
      <input
        id="admin-password"
        type="password"
        autoComplete="current-password"
        value={password}
        onChange={(event) => setPassword(event.target.value)}
        required
      />
      <button type="submit" disabled={busy || !email.trim() || !password}>
        {busy ? "Verifying…" : "Sign in securely"}
      </button>
      {error && <p role="alert" aria-live="polite">{error}</p>}
    </form>
  );
}
