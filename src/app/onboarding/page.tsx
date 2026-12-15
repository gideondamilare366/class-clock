import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { StudentOnboardingForm } from "@/features/auth/components/student-onboarding-form";

export const metadata = { title: "Institution onboarding" };
export const dynamic = "force-dynamic";

export default async function OnboardingPage() {
  const supabase = await createClient();
  const { data: userData, error: userError } = await supabase.auth.getUser();
  if (userError || !userData.user) redirect("/login");

  const institutionId = process.env.NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID ?? "";
  const { data: memberships } = await supabase
    .from("institution_memberships")
    .select("role,status,matric_number,matric_verification_status")
    .eq("user_id", userData.user.id)
    .eq("status", "active")
    .eq("institution_id", institutionId);

  if (memberships?.some((membership) =>
    membership.role === "course_rep" ||
    (membership.role === "student" && membership.matric_verification_status === "verified")
  )) {
    redirect("/");
  }

  const studentMembership = memberships?.find((membership) => membership.role === "student");
  const savedMatricNumber = studentMembership?.matric_number ?? "";
  const untrustedPrefill = typeof userData.user.user_metadata?.matric_number === "string"
    ? userData.user.user_metadata.matric_number
    : "";

  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Institution onboarding</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Your account is authenticated. Add your matric number if you have it. It will remain pending until an authorized institution administrator verifies it.
      </p>
      <div className="mt-8">
        <StudentOnboardingForm
          initialMatricNumber={savedMatricNumber || untrustedPrefill}
          matricNumberLocked={Boolean(savedMatricNumber)}
          matricVerificationStatus={(studentMembership?.matric_verification_status ?? "not_provided") as "not_provided" | "pending_verification" | "verified" | "rejected"}
        />
      </div>
      <p className="mt-5 text-sm leading-6 text-neutral-500">Until verification is complete, academic classes, courses, attendance, timetables and other institution data remain unavailable. Your account itself stays active.</p>
    </main>
  );
}
