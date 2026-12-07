import Link from "next/link";
import { StudentLoginForm } from "@/features/auth/components/student-login-form";

export default function LoginPage() {
  return (
    <main className="flex min-h-dvh w-full items-center justify-center overflow-x-hidden px-4 py-8 [padding-bottom:calc(2rem+env(safe-area-inset-bottom))] sm:px-6 sm:py-12">
      <section className="w-full max-w-md min-w-0 rounded-2xl border border-[#293653] bg-[#111b30]/95 p-5 shadow-[0_24px_80px_rgba(0,0,0,.32)] sm:p-8">
        <div className="mb-7">
          <p className="text-xs font-bold uppercase tracking-[0.2em] text-[#a99cff]">Class Clock</p>
          <h1 className="mt-3 text-2xl font-semibold tracking-tight text-[#eef2ff] sm:text-3xl">Sign in to Class Clock</h1>
          <p className="mt-3 text-sm leading-6 text-[#a8b6d0] sm:text-base">
            Use your email and password, or continue with Google. Matric verification happens separately during institution onboarding.
          </p>
        </div>
        <StudentLoginForm />
        <div className="mt-6 flex flex-col gap-3 border-t border-[#293653] pt-5 text-sm leading-6 text-[#9aa8c2]">
          <p><Link className="font-semibold text-[#b8adff] underline decoration-[#6f64bb] underline-offset-4" href="/forgot-password">Forgot password?</Link></p>
          <p>New to Class Clock? <Link className="font-semibold text-[#b8adff] underline decoration-[#6f64bb] underline-offset-4" href="/signup">Create an account</Link>.</p>
        </div>
      </section>
    </main>
  );
}
