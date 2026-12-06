"use client";

import { useState, type FormEvent } from "react";
import Link from "next/link";

const institutionId = process.env.NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID ?? "";
const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";

export function StudentClaimForm() {
  const [matricNumber, setMatricNumber] = useState("");
  const [claimCode, setClaimCode] = useState("");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [claimed, setClaimed] = useState(false);

  const ready = Boolean(institutionId && supabaseUrl && publishableKey);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");
    if (!ready) {
      setError("Account activation is not configured for this institution yet.");
      return;
    }
    if (password !== confirmPassword) {
      setError("The passwords do not match.");
      return;
    }
    if (password.length < 12) {
      setError("Use a password with at least 12 characters.");
      return;
    }

    setBusy(true);
    try {
      const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/claim-student-account`, {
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
          claimCode: claimCode.trim(),
          password,
        }),
      });

      const result = await response.json() as { claimed?: boolean; error?: string };
      if (!response.ok || result.claimed !== true) {
        if (response.status === 429) throw new Error("Too many attempts. Wait before trying again.");
        if (response.status === 503) throw new Error("Account activation is temporarily unavailable.");
        throw new Error("The details could not be verified. Contact your institution if the problem continues.");
      }

      setClaimed(true);
      setPassword("");
      setConfirmPassword("");
      setClaimCode("");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Account activation could not be completed.");
      setPassword("");
      setConfirmPassword("");
    } finally {
      setBusy(false);
    }
  }

  if (claimed) {
    return (
      <section className="student-claim-success" role="status" aria-live="polite">
        <h2>Account activated</h2>
        <p>Your roster entry has been linked. Sign in with your matric number and the password you just created.</p>
        <Link href="/login">Continue to student sign-in</Link>
      </section>
    );
  }

  return (
    <form className="student-claim-form" onSubmit={submit}>
      <label htmlFor="claim-matric">Matric number</label>
      <input
        id="claim-matric"
        autoComplete="username"
        value={matricNumber}
        onChange={(event) => setMatricNumber(event.target.value)}
        required
        maxLength={64}
        disabled={!ready || busy}
      />
      <label htmlFor="claim-code">One-time claim code</label>
      <input
        id="claim-code"
        autoComplete="one-time-code"
        value={claimCode}
        onChange={(event) => setClaimCode(event.target.value)}
        required
        minLength={32}
        maxLength={128}
        disabled={!ready || busy}
      />
      <label htmlFor="claim-password">Create password</label>
      <input
        id="claim-password"
        type="password"
        autoComplete="new-password"
        value={password}
        onChange={(event) => setPassword(event.target.value)}
        required
        minLength={12}
        maxLength={256}
        disabled={!ready || busy}
      />
      <label htmlFor="claim-confirm-password">Confirm password</label>
      <input
        id="claim-confirm-password"
        type="password"
        autoComplete="new-password"
        value={confirmPassword}
        onChange={(event) => setConfirmPassword(event.target.value)}
        required
        minLength={12}
        maxLength={256}
        disabled={!ready || busy}
      />
      <button type="submit" disabled={!ready || busy || !matricNumber.trim() || !claimCode.trim() || !password || !confirmPassword}>
        {busy ? "Verifying claim…" : "Activate account"}
      </button>
      {!ready && <p role="status">Activation is waiting for verified institution provisioning and approved environment configuration.</p>}
      {error && <p role="alert" aria-live="polite">{error}</p>}
    </form>
  );
}
