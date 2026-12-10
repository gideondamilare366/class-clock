import { AdminLoginForm } from "@/components/admin-login-form";

export default function LoginPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock Administration</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Admin and Super Admin sign-in</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Sign in with your provisioned Admin or Super Admin account. Your assigned role opens the correct administration console.
        Each account uses its own Supabase Auth password, and privileged access requires an enrolled and verified authenticator factor.
      </p>
      <AdminLoginForm />
      <p className="mt-3 text-sm leading-6 text-neutral-500">
        Do not use a student account to access administrative tools. Password recovery is handled by the project owner.
      </p>
    </main>
  );
}
