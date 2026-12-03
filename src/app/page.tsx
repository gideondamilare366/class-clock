const features = [
  {
    number: "01",
    title: "Your courses",
    description: "Keep course codes, units, and semester details together.",
  },
  {
    number: "02",
    title: "Class timetable",
    description: "See your week clearly and know where you need to be next.",
  },
  {
    number: "03",
    title: "Study planner",
    description: "Make room for focused study, assignments, and deadlines.",
  },
];

export default function HomePage() {
  return (
    <main className="page-shell">
      <header className="topbar">
        <a className="wordmark" href="/" aria-label="Class Clock home">
          <span className="wordmark-mark" aria-hidden="true">
            cc
          </span>
          <span>
            class<span className="wordmark-accent">clock</span>
          </span>
        </a>
        <span className="topbar-label">STUDENT WORKSPACE</span>
      </header>

      <section className="hero" aria-labelledby="hero-title">
        <div className="hero-copy">
          <p className="eyebrow">
            <span className="eyebrow-dot" aria-hidden="true" />
            YOUR ACADEMIC DAY, ORGANISED
          </p>
          <h1 id="hero-title">
            Make every
            <br />
            hour <span>count.</span>
          </h1>
          <p className="hero-description">
            Your courses, class timetable, and study plans belong in one
            clear space. Class Clock is being built to help you take charge
            of your academic routine.
          </p>
          <a className="primary-link" href="#your-workflow">
            Explore your workspace <span aria-hidden="true">↗</span>
          </a>
        </div>

        <div className="clock-card" aria-label="Class Clock product preview">
          <div className="clock-card-top">
            <span>YOUR TIME, WELL SPENT</span>
            <span className="live-indicator">
              <span aria-hidden="true" /> STUDENT EDITION
            </span>
          </div>
          <div className="clock-face" aria-hidden="true">
            <div className="clock-ring">
              <span className="clock-hand clock-hand-hour" />
              <span className="clock-hand clock-hand-minute" />
              <span className="clock-pin" />
            </div>
          </div>
          <div className="clock-card-bottom">
            <span>Plan with purpose.</span>
            <span className="clock-card-arrow" aria-hidden="true">↗</span>
          </div>
        </div>
      </section>

      <section className="workflow" id="your-workflow" aria-labelledby="workflow-title">
        <div className="section-heading">
          <div>
            <p className="eyebrow">BUILT AROUND STUDENT LIFE</p>
            <h2 id="workflow-title">A clearer way to stay on track.</h2>
          </div>
          <p className="section-note">
            One student workspace. The things you need, without the clutter.
          </p>
        </div>

        <div className="feature-grid">
          {features.map((feature) => (
            <article className="feature-card" key={feature.number}>
              <span className="feature-number">{feature.number}</span>
              <div>
                <h3>{feature.title}</h3>
                <p>{feature.description}</p>
              </div>
              <span className="feature-arrow" aria-hidden="true">↗</span>
            </article>
          ))}
        </div>
      </section>

      <footer className="footer">
        <span>CLASS CLOCK</span>
        <span>Built for the work behind your goals.</span>
      </footer>
    </main>
  );
}
