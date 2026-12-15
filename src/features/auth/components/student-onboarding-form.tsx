"use client";

import { useState, type FormEvent } from "react";
import { createClient } from "@/lib/supabase/client";

const institutionId = process.env.NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID ?? "";

type MatricVerificationStatus = "not_provided" | "pending_verification" | "verified" | "rejected";

export function StudentOnboardingForm({
  initialMatricNumber = "",
  matricNumberLocked = false,
  matricVerificationStatus = "not_provided",
}: {
  initialMatricNumber?: string;
  matricNumberLocked?: boolean;
  matricVerificationStatus?: MatricVerificationStatus;
}) {
  const [matricNumber, setMatricNumber] = useState(initialMatricNumber);
  const [locked, setLocked] = useState(matricNumberLocked);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setNotice("");
    setError("");
    try {
      if (!institutionId) throw new Error("Institution onboarding is not configured yet.");
      const submittedMatric = matricNumber.trim();
      const { error: rpcError } = await createClient().rpc("register_student_membership", {
        p_institution_id: institutionId,
        p_matric_number: submittedMatric || null,
      });
      if (rpcError) {
        if (rpcError.code === "23505") throw new Error("That matric number is already linked to an account in this institution. Contact the institution administrator.");
        if (rpcError.code === "42501") throw new Error("Your matric number may already be locked. Contact the institution administrator if you need a correction.");
        throw new Error("Onboarding could not be saved. Verify your email and check the details.");
      }

      if (submittedMatric) {
        setLocked(true);
        setNotice("Your matric number has been submitted and locked. It is pending institution verification. Contact an administrator if it needs correction.");
      } else {
        setNotice("Your account is ready, but no matric number has been added. You can add it later. Academic data remains locked until institutional verification.");
      }
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Onboarding could not be saved.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="space-y-4" onSubmit={submit}>
      <label className="block text-sm font-medium" htmlFor="student-matric-number">
        Matric number <span className="font-normal text-neutral-500">(optional)</span>
        {locked && <span className="ml-2 font-normal text-neutral-500">· locked</span>}
      </label>
      <input
        id="student-matric-number"
        value={matricNumber}
        maxLength={64}
        readOnly={locked}
        onChange={(event) => setMatricNumber(event.target.value)}
        disabled={busy || !institutionId}
        placeholder="Enter your matric number"
        aria-describedby="matric-number-help"
        className="w-full rounded-xl border border-neutral-300 px-4 py-3 read-only:bg-neutral-100 read-only:text-neutral-600"
      />
      <p id="matric-number-help" className="text-sm leading-6 text-neutral-500">
        {locked
          ? matricVerificationStatus === "rejected"
            ? "This submission was rejected and remains locked. Contact an institution administrator for a correction."
            : "Your submitted matric number cannot be edited here. An authorized institution administrator must handle any correction."
          : "You may leave this blank and add it later. Once submitted, your matric number is locked and can only be corrected by an authorized institution administrator."}
      </p>
      {!locked && (
        <button type="submit" disabled={busy || !institutionId}
          className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
          {busy ? "Saving…" : "Save onboarding details"}
        </button>
      )}
      {!institutionId && <p role="status" className="text-sm text-amber-800">The FUADSI institution identifier has not been configured yet.</p>}
      {notice && <p role="status" aria-live="polite" className="text-sm text-emerald-800">{notice}</p>}
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
    </form>
  );
}
