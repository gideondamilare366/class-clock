import Link from "next/link";
import { ForgotPasswordForm } from "@/features/auth/components/forgot-password-form";

export const metadata = { title: "Recover your Class Clock account" };

export default function ForgotPasswordPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Recover your account</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">Enter your account email. If an account exists, Supabase will send a recovery link.</p>
      <div className="mt-8"><ForgotPasswordForm /></div>
      <p className="mt-5 text-sm text-neutral-600"><Link className="font-semibold text-emerald-800 underline" href="/login">Back to sign in</Link></p>
    </main>
  );
}
