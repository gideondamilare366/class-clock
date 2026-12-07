import Link from "next/link";
import { StudentSignupForm } from "@/features/auth/components/student-signup-form";

export const metadata = { title: "Create a Class Clock account" };

export default function SignupPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Create your account</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Register with your name, email and password. Verify your email before institution onboarding. A phone number or matric number is not required to create your account.
      </p>
      <div className="mt-8"><StudentSignupForm /></div>
      <p className="mt-5 text-sm text-neutral-600">Already registered? <Link className="font-semibold text-emerald-800 underline" href="/login">Sign in</Link>.</p>
    </main>
  );
}
