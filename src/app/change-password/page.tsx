import { redirect } from "next/navigation";
import { StudentPasswordResetForm } from "@/features/auth/components/student-password-reset-form";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

export default async function ChangePasswordPage() {
  const supabase = await createClient();
  const { data: claims, error: claimsError } = await supabase.auth.getClaims();
  if (claimsError || typeof claims?.claims?.sub !== "string") redirect("/login");

  const { data: resetRequired, error } = await supabase.rpc("get_my_password_reset_status");
  if (error) redirect("/access-denied");
  if (!resetRequired) redirect("/");

  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock Account Security</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Set a new password</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        An administrator initiated an account recovery. Your Student data remains restricted until you choose a new password and this change is confirmed.
      </p>
      <StudentPasswordResetForm />
    </main>
  );
}
