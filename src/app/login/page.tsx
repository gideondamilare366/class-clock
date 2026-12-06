export default function LoginPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-6 py-16">
      <p className="text-sm font-semibold uppercase tracking-[0.16em] text-emerald-700">Class Clock</p>
      <h1 className="mt-3 text-3xl font-semibold tracking-tight">Secure student sign-in</h1>
      <p className="mt-4 text-base leading-7 text-neutral-600">
        Student sign-in is not open yet. Class Clock is waiting for verified student
        identity records from the institution so matric-number accounts can be linked safely.
      </p>
      <p className="mt-3 text-sm leading-6 text-neutral-500">
        Do not enter a matric number or password on an unofficial page. Account
        activation will be announced when institution verification is complete.
      </p>
    </main>
  );
}
