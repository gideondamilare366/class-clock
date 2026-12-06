export default function AccessDeniedPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <h1 className="text-2xl font-semibold tracking-tight">Administrative access denied</h1>
      <p className="mt-3 text-neutral-600">
        This account has no active institution administrator or Super Admin
        permission. Administrative permissions must be granted through the
        approved institution process.
      </p>
    </main>
  );
}
