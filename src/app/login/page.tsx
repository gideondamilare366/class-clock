import Link from "next/link";
import { StudentLoginForm } from "@/features/auth/components/student-login-form";

export default function LoginPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Sign in to Class Clock</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Use your email and password, or continue with Google. Matric verification happens separately during institution onboarding.
      </p>
      <div className="mt-8"><StudentLoginForm /></div>
      <p className="mt-4 text-sm text-neutral-600"><Link className="font-semibold text-emerald-800 underline" href="/forgot-password">Forgot password?</Link></p>
      <p className="mt-5 text-sm text-neutral-600">New to Class Clock? <Link className="font-semibold text-emerald-800 underline" href="/signup">Create an account</Link>.</p>
    </main>
  );
}
