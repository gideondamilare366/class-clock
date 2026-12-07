"use client";

import Image from "next/image";
import { useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

type Mode = "idle" | "enroll" | "verify";

export function AdminMfaSetup() {
  const router = useRouter();
  const [mode, setMode] = useState<Mode>("idle");
  const [factorId, setFactorId] = useState("");
  const [qrCode, setQrCode] = useState("");
  const [secret, setSecret] = useState("");
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  async function begin() {
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const supabase = createClient();
      const { data: factors, error: listError } = await supabase.auth.mfa.listFactors();
      if (listError) throw listError;

      const verified = factors.totp.find((factor) => factor.status === "verified");
      if (verified) {
        setFactorId(verified.id);
        setQrCode("");
        setSecret("");
        setMode("verify");
        setNotice("Enter the current code from your authenticator app.");
        return;
      }

      // Remove stale, unverified enrollment attempts so repeated page visits
      // do not accumulate unusable factors without exposing their old secrets.
      for (const factor of factors.all.filter((item) => item.factor_type === "totp" && item.status === "unverified")) {
        const { error: removeError } = await supabase.auth.mfa.unenroll({ factorId: factor.id });
        if (removeError) throw removeError;
      }

      const { data, error: enrollError } = await supabase.auth.mfa.enroll({
        factorType: "totp",
        friendlyName: "Class Clock Admin",
      });
      if (enrollError || !data?.id || !data.totp?.qr_code || !data.totp?.secret) {
        throw enrollError ?? new Error("MFA enrollment response was incomplete.");
      }

      setFactorId(data.id);
      setQrCode(data.totp.qr_code);
      setSecret(data.totp.secret);
      setMode("enroll");
      setNotice("Scan the QR code, then verify a current six-digit code.");
    } catch {
      setError("MFA setup could not be started. Refresh the page and try again.");
    } finally {
      setBusy(false);
    }
  }

  async function verify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!factorId || !/^\d{6}$/.test(code)) {
      setError("Enter the six-digit code from your authenticator app.");
      return;
    }

    setBusy(true);
    setError("");
    try {
      const supabase = createClient();
      const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({
        factorId,
      });
      if (challengeError || !challenge?.id) throw challengeError ?? new Error("Challenge failed.");

      const { error: verifyError } = await supabase.auth.mfa.verify({
        factorId,
        challengeId: challenge.id,
        code,
      });
      if (verifyError) throw verifyError;

      const { data: assurance, error: assuranceError } =
        await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
      if (assuranceError || assurance?.currentLevel !== "aal2") {
        throw assuranceError ?? new Error("The session did not reach AAL2.");
      }

      setNotice("MFA verified. Opening the administration workspace.");
      router.replace("/admin");
      router.refresh();
    } catch {
      setError("The authenticator code could not be verified. Check the time on your device and try again.");
      setCode("");
    } finally {
      setBusy(false);
    }
  }

  const qrImage = qrCode.startsWith("data:")
    ? qrCode
    : `data:image/svg+xml;utf8,${encodeURIComponent(qrCode)}`;

  return (
    <main className="mfa-page">
      <section className="mfa-card" aria-labelledby="mfa-title">
        <p className="mfa-eyebrow">CLASS CLOCK SECURITY</p>
        <h1 id="mfa-title">Administrator verification</h1>
        <p className="mfa-copy">
          The administration workspace requires a second factor. Set up an authenticator app
          or verify the factor already linked to this account.
        </p>

        {mode === "idle" && (
          <button className="mfa-primary" type="button" onClick={() => void begin()} disabled={busy}>
            {busy ? "Preparing…" : "Set up or verify authenticator"}
          </button>
        )}

        {mode === "enroll" && (
          <div className="mfa-enrollment">
            <p className="mfa-step">1. Scan this QR code in your authenticator app.</p>
            <Image className="mfa-qr" src={qrImage} alt="Authenticator enrollment QR code" width={220} height={220} unoptimized />
            <p className="mfa-step">If scanning is unavailable, enter this setup key manually.</p>
            <code className="mfa-secret">{secret}</code>
          </div>
        )}

        {mode === "verify" && (
          <p className="mfa-step">Open your authenticator app and enter the current code.</p>
        )}

        {(mode === "enroll" || mode === "verify") && (
          <form className="mfa-form" onSubmit={verify}>
            <label htmlFor="mfa-code">Six-digit verification code</label>
            <input
              id="mfa-code"
              autoComplete="one-time-code"
              inputMode="numeric"
              pattern="[0-9]{6}"
              maxLength={6}
              value={code}
              onChange={(event) => setCode(event.target.value.replace(/\D/g, "").slice(0, 6))}
              required
            />
            <button className="mfa-primary" type="submit" disabled={busy || code.length !== 6}>
              {busy ? "Verifying…" : "Verify and continue"}
            </button>
          </form>
        )}

        {notice && <p className="mfa-notice" role="status" aria-live="polite">{notice}</p>}
        {error && <p className="mfa-error" role="alert">{error}</p>}
        <p className="mfa-footnote">
          Keep the setup key private. Class Clock administrators cannot bypass MFA through the interface.
        </p>
      </section>
    </main>
  );
}
