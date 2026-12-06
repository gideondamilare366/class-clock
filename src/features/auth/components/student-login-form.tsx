"use client";

import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

const institutionId = process.env.NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID ?? "";
const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";

export function StudentLoginForm() {
  const router = useRouter();
  const [matricNumber, setMatricNumber] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const ready = Boolean(institutionId && supabaseUrl && publishableKey);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!ready) {
      setError("Student sign-in is not configured for this institution yet.");
      return;
    }

    setBusy(true);
    setError("");
    try {
      const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/student-matric-login`, {
        method: "POST",
        headers: {
          apikey: publishableKey,
          "Content-Type": "application/json",
          Accept: "application/json",
        },
        cache: "no-store",
        body: JSON.stringify({
          institutionId,
          matricNumberNormalized: matricNumber.trim(),
          password,
        }),
      });

      const result = await response.json() as {
        access_token?: string;
        refresh_token?: string;
        error?: string;
        password_reset_required?: boolean;
      };

      if (!response.ok || !result.access_token || !result.refresh_token) {
        if (response.status === 429) {
          throw new Error("Too many attempts. Wait before trying again.");
        }
        if (response.status === 503) {
          throw new Error("Sign-in is temporarily unavailable. Try again later.");
        }
        throw new Error("Unable to sign in with those details.");
      }

      const supabase = createClient();
      const { error: sessionError } = await supabase.auth.setSession({
        access_token: result.access_token,
        refresh_token: result.refresh_token,
      });
      if (sessionError) throw sessionError;

      setPassword("");
      router.replace(result.password_reset_required ? "/change-password" : "/");
      router.refresh();
    } catch (cause) {
      setPassword("");
      setError(cause instanceof Error ? cause.message : "Unable to sign in with those details.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="student-login-form" onSubmit={submit}>
      <label htmlFor="student-matric">Matric number</label>
      <input
        id="student-matric"
        autoComplete="username"
        value={matricNumber}
        onChange={(event) => setMatricNumber(event.target.value)}
        required
        maxLength={64}
        disabled={!ready || busy}
      />
      <label htmlFor="student-password">Password</label>
      <input
        id="student-password"
        type="password"
        autoComplete="current-password"
        value={password}
        onChange={(event) => setPassword(event.target.value)}
        required
        minLength={12}
        maxLength={256}
        disabled={!ready || busy}
      />
      <button type="submit" disabled={!ready || busy || !matricNumber.trim() || !password}>
        {busy ? "Signing in…" : "Sign in"}
      </button>
      {!ready && (
        <p role="status">
          Student sign-in is waiting for verified FUADSI institution provisioning and approved environment configuration.
        </p>
      )}
      {error && <p role="alert" aria-live="polite">{error}</p>}
    </form>
  );
}
