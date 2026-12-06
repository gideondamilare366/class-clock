export default function LoginPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock Administration</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Administrator sign-in</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Administrative sign-in is not open yet. Administrator identities and
        institution permissions must be verified before accounts are activated.
      </p>
      <p className="mt-3 text-sm leading-6 text-neutral-500">
        Do not use a student account to access administrative tools.
      </p>
    </main>
  );
}
