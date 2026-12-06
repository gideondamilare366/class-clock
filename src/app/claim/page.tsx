import Link from "next/link";
import { StudentClaimForm } from "@/features/auth/components/student-claim-form";

export default function ClaimAccountPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Activate your student account</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        You must already exist in the institution-approved roster and have a one-time claim code issued by an administrator.
      </p>
      <StudentClaimForm />
      <p className="mt-3 text-sm leading-6 text-neutral-500">
        Claim codes are single-use. Never share them with anyone. If you do not have a code, contact your institution administrator.
      </p>
      <Link className="mt-4 text-sm text-emerald-800 underline" href="/login">Back to sign-in</Link>
    </main>
  );
}
