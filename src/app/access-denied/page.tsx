export default function AccessDeniedPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <h1 className="text-2xl font-semibold tracking-tight">Access not available</h1>
      <p className="mt-3 text-neutral-600">
        This account does not have an active student or course representative
        membership for Class Clock. Contact your institution administrator if
        you believe this is incorrect.
      </p>
    </main>
  );
}
