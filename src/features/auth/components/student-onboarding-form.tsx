"use client";
import { useState, type FormEvent } from "react";
import { createClient } from "@/lib/supabase/client";

const institutionId = process.env.NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID ?? "";

export function StudentOnboardingForm({ initialMatricNumber = "" }: { initialMatricNumber?: string }) {
  const [matricNumber, setMatricNumber] = useState(initialMatricNumber);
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
      const { error: rpcError } = await createClient().rpc("register_student_membership", {
        p_institution_id: institutionId,
        p_matric_number: matricNumber.trim() || null,
      });
      if (rpcError) {
        if (rpcError.code === "23505") throw new Error("That matric number is already linked to an account in this institution. Contact the institution administrator.");
        throw new Error("Onboarding could not be saved. Verify your email and check the details.");
      }
      setNotice(matricNumber.trim()
        ? "Your matric number has been submitted for institution verification. Academic data stays locked until an authorized administrator verifies it."
        : "Your account is ready, but no matric number has been added. You can add it later. Academic data remains locked until institutional verification.");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Onboarding could not be saved.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="space-y-4" onSubmit={submit}>
      <label className="block text-sm font-medium" htmlFor="student-matric-number">Matric number <span className="font-normal text-neutral-500">(optional)</span></label>
      <input id="student-matric-number" value={matricNumber} maxLength={64}
        onChange={(event) => setMatricNumber(event.target.value)} disabled={busy || !institutionId}
        placeholder="Enter your matric number" className="w-full rounded-xl border border-neutral-300 px-4 py-3" />
      <p className="text-sm leading-6 text-neutral-500">A submitted matric number is pending until an authorized institution administrator checks it. You cannot verify it yourself. Email or Google sign-in does not prove matric ownership.</p>
      <button type="submit" disabled={busy || !institutionId}
        className="w-full rounded-xl bg-emerald-800 px-4 py-3 font-semibold text-white disabled:opacity-60">
        {busy ? "Saving…" : "Save onboarding details"}
      </button>
      {!institutionId && <p role="status" className="text-sm text-amber-800">The FUADSI institution identifier has not been configured yet.</p>}
      {notice && <p role="status" aria-live="polite" className="text-sm text-emerald-800">{notice}</p>}
      {error && <p role="alert" aria-live="polite" className="text-sm text-red-700">{error}</p>}
    </form>
  );
}
