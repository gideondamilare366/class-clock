import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { UpdatePasswordForm } from "@/features/auth/components/update-password-form";

export const metadata = { title: "Update your Class Clock password" };
export const dynamic = "force-dynamic";

export default async function UpdatePasswordPage() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) redirect("/forgot-password");

  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Choose a new password</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">Use a new password of at least 12 characters.</p>
      <div className="mt-8"><UpdatePasswordForm /></div>
    </main>
  );
}
