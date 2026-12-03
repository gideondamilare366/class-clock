import Link from "next/link";

export default function OfflinePage() {
  return (
    <main className="offline-page">
      <section className="offline-card">
        <span className="brand-symbol" aria-hidden="true">cc</span>
        <h1>You&apos;re offline.</h1>
        <p>
          Class Clock needs an internet connection to load this page.
          Check your connection and try again. Your saved workspace remains on this device.
        </p>
        <Link href="/">Try again</Link>
      </section>
    </main>
  );
}
