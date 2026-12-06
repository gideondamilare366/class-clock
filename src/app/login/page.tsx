import Link from "next/link";
import { StudentLoginForm } from "@/features/auth/components/student-login-form";

export default function LoginPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Student sign-in</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Sign in with the matric number and password you created after claiming your institution-verified roster entry.
      </p>
      <StudentLoginForm />
      <p className="mt-4 text-sm text-neutral-600">First time here? <Link className="font-semibold text-emerald-800 underline" href="/claim">Activate your roster-verified account</Link>.</p>
      <p className="mt-3 text-sm leading-6 text-neutral-500">
        A matric number is an identifier, not a password. If you have not received a claim code through the institution, contact your course representative or administrator. Never share your password or claim code.
      </p>
    </main>
  );
}
