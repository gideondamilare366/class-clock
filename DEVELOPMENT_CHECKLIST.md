# Class Clock Development Checklist

This file records planned product requirements that must not be lost during implementation. Developers and coding agents (including Codex) must read this checklist before making changes and update it as work progresses.

## Release validation — 11 December 2026

**Active release candidate:** PR #42, commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd` (the latest branch commit after that code commit contains documentation-only updates).

### Completed in isolated CI
- [x] Student application lint, TypeScript, unit tests, production build, dependency audit and frontend secret scan.
- [x] Admin application lint, TypeScript, unit tests, focused authentication/security tests, production build and dependency audit.
- [x] Supabase reminder Edge Function Deno type-check.
- [x] Apply all repository migrations to a fresh isolated Supabase database.
- [x] Pass 297 pgTAP assertions across 8 SQL test files.
- [x] Verify local migration history and owner-level ACL refusal for a non-member role.
- [x] Run database security/performance advisors with no ERROR-level findings; CI now fails on future ERROR-level findings.
- [x] Preserve invalid cloud workspace snapshots rather than silently replacing them with empty data.

### Production and end-to-end blockers
- [ ] Connect the correct Supabase project `mcpaofxjxtardiqiajvr` and verify its remote migration history. The connected integration did not expose this project on 11 December.
- [ ] Owner-review and approve the two candidate migrations: `20261211173636_secure_reminder_dispatch_and_subscriptions.sql` and `20261211175148_scope_super_admin_governance_only.sql`.
- [ ] Reconcile Vercel project ownership and configure the required Supabase URL/publishable key and institution IDs. The connected Vercel team returned no project environment variables and did not show a separate Admin-panel project.
- [ ] Provision the approved FUADSI institution and Computer Science department after official naming, slug and matric-verification evidence are approved.
- [ ] Verify production email confirmation, Google OAuth, redirects, SMTP/recovery and privileged MFA.
- [ ] Configure VAPID secrets in Supabase Vault, the approved Edge Function deployment, and the pg_cron/pg_net reminder schedule.
- [ ] Complete browser-level accessibility/end-to-end tests and real Android/iOS notification checks against a configured staging environment.
- [ ] Obtain owner approval for the exact production target, migration history, backup/restore path and release commit before merging or promoting.

**Release decision:** the repository candidate is technically validated, but it is not production-ready. No production migration, seed, secret, Auth setting, merge to `main`, or production deployment was performed in this session.

The Personalized Behaviour Learning System below remains a long-term, consent-based mobile feature, not a blocker for this web-backend release. It requires separate product design, explicit consent, privacy/retention rules and supported Android APIs before implementation.

## Future feature: Personalized Behaviour Learning System

- [ ] **Plan and implement the student-facing Personalized Behaviour Learning System.**

**Product area:** Normal Class Clock website/application used by students.  
**Not part of:** Admin Panel or Super Admin Panel.  
**Status:** Planned future feature. Do not implement in the current development phase unless the product owner explicitly authorizes it.  
**Priority:** First major differentiating feature in the future-feature roadmap.

### Purpose

Make Class Clock an adaptive academic companion. With clear, informed permission from the student, it should learn limited patterns from the student's phone and app usage, understand study routines and distractions, and use those patterns to recommend a timetable that fits the student's real habits and academic goals.

### Required capabilities

- [ ] **Consent-based activity collection:** On supported Android devices, collect only the minimum usage information needed, such as app usage duration, app identity where permitted, and broad time-of-day patterns. Explain permissions before requesting them.
- [ ] **Behaviour analysis:** Identify recurring patterns that may affect study sessions, including frequent use of selected distracting apps during planned study periods.
- [ ] **Personalized timetable:** Consider registered courses, academic goals, deadlines, available hours, study history, productivity patterns and student preferences when recommending a timetable.
- [ ] **Adaptive recommendations:** Improve recommendations as new permitted usage and study-completion information becomes available. Explain why important recommendations are made.
- [ ] **Student-controlled focus mode:** Let students choose apps they want restricted during selected study sessions. Use only supported Android APIs and user-authorized mechanisms. Do not claim that an ordinary app can freely force-stop other apps.
- [ ] **Learning transparency and controls:** Let students see the information and patterns used, correct inaccurate conclusions, pause or disable learning, and delete collected activity data.
- [ ] **Privacy and security:** Minimize collection, secure data in transit and at rest, define retention limits, restrict access, and document data handling in the privacy policy. Obtain explicit, informed consent separately from merely displaying a privacy policy.

### Strict privacy boundaries

The feature must not collect message contents, passwords, keystrokes, screen contents, or unrelated personal information. It must not secretly monitor students, silently change their schedules, or restrict apps without the student's knowledge and authorization. Do not collect or upload raw usage data to a server unless the architecture, purpose, consent, security controls and retention policy have been reviewed and approved. Prefer on-device processing where practical.

### Implementation instructions for developers and coding agents

1. Treat this checklist item as a product requirement for the **student-facing Class Clock application**, not an admin-dashboard module.
2. Before implementation, inspect the existing application architecture, supported platforms and Android versions, authentication flow, Supabase schema, data-access rules and privacy controls.
3. Produce a technical design first. Identify which signals can actually be obtained on each supported platform, which Android permissions or special app access are required, and what cannot be done reliably.
4. Define the data model, consent flow, on-device versus server-side processing, security rules, retention and deletion behaviour before collecting real user data.
5. Implement behind an explicit feature flag or staged rollout. Do not disrupt existing timetable, authentication or other application functionality.
6. Add tests for permission denial, revoked permissions, missing or incomplete usage data, inaccurate recommendations, pause/disable, deletion, and unauthorized access.
7. Verify that focus restrictions work only through supported, user-authorized Android mechanisms. Provide a useful fallback when the device does not support a requested restriction.
8. Update this checklist as design, implementation, testing and release milestones are completed.

### Acceptance criteria

The feature is not complete until a student can knowingly opt in, understand and control what is collected, receive a timetable recommendation based on their courses and permitted usage patterns, inspect and correct the system's assumptions, pause or disable learning, and delete the associated data. Focus restrictions must be optional, explicitly selected by the student and verified on supported devices.

Class Clock must not promise a guaranteed GPA or examination result. The feature should help students build better routines and work toward their academic goals, not make academic guarantees.

---

## General coding-agent instruction

Before changing code, inspect the existing project and preserve its current architecture and working functionality. Do not implement unchecked future features merely because they appear in this checklist. Do not overwrite unrelated files or make changes outside the requested scope. Explain the proposed approach and verify changes with appropriate tests.


---

## Product-wide quality and experience standard

**Applies to:** The complete Class Clock product, including the student-facing application, Admin Panel and Super Admin Panel. Each area must still respect its assigned ownership and access boundaries.

**Status:** Required engineering and product standard for future development. This is not permission to start or expand implementation immediately. Agree scope, dependencies and priorities first.

### Product principle

Class Clock must be a genuinely useful, distinctive and dependable academic product. It must not rely on an expensive-looking template, decorative animation or visual polish to create the impression of quality. The quality must come from the usefulness of its features, the clarity of its experience, the reliability of its engineering and the care taken with details.

A feature should be compelling because it solves a real student or administrator problem, is easy to understand, and works reliably. Visual design should make that value clear and enjoyable to use, not disguise missing functionality.

### Product discovery and requirements analysis

- [ ] Identify the intended users, their real problems, usage contexts and accessibility needs before designing a feature.
- [ ] Document the problem statement, goals, non-goals, user stories, functional requirements and non-functional requirements.
- [ ] Define measurable success criteria and acceptance criteria before implementation. Avoid vague requirements such as "make it modern" or "make it intelligent".
- [ ] Map important user journeys, edge cases, permissions, failure states and dependencies.
- [ ] Record assumptions, constraints, risks and unresolved questions. Validate important assumptions with users or stakeholders where appropriate.
- [ ] Prioritize features by user value, feasibility, risk and maintenance cost. Do not add complexity only to make a feature look impressive.

### UI and UX design standard

- [ ] Establish a coherent Class Clock design system: typography, spacing, layout rules, color tokens, component states, icon style, elevation and interaction patterns.
- [ ] Create interfaces around the actual product workflows. Avoid generic dashboard layouts and template-like visual decisions.
- [ ] Make the product's distinctive features easy to discover and understand. Use clear onboarding, contextual explanations, useful empty states and meaningful feedback.
- [ ] Use original interface design, real product imagery where needed, and carefully crafted CSS or SVG graphics. **Do not use AI-generated pictures, illustrations, videos or other AI-generated visual assets as a shortcut for product design.**
- [ ] Use motion purposefully: transitions, hover feedback, responsive cards, subtle depth, touch feedback and other interactions must clarify state or improve usability.
- [ ] Desktop may offer richer pointer interactions, keyboard shortcuts, expanded data views and more information density where these genuinely help.
- [ ] Mobile must be designed as a first-class experience, not a compressed desktop layout. Use touch-appropriate controls and never make hover essential to completing a task.
- [ ] Adapt layouts and interactions for desktop, tablet, Android and iPhone-sized screens. Do not assume every device has the same input method or performance capability.
- [ ] Respect accessibility: semantic structure, keyboard navigation, visible focus, sufficient contrast, readable type, screen-reader labels and reduced-motion preferences.
- [ ] Every interaction must have clear hover, focus, pressed, loading, success, empty, disabled and error states as applicable.
- [ ] Avoid motion overload, unnecessary visual effects, misleading controls and decorative charts that do not communicate real data.

### Performance and responsive engineering

- [ ] Treat performance as a design requirement from the beginning, not a cleanup task at the end.
- [ ] Test on real lower-end Android devices as well as modern phones, tablets and desktop browsers. Include constrained network and low-memory conditions where practical.
- [ ] Measure page load, interaction responsiveness, rendering performance, memory use and bundle size. Set project-specific performance budgets before release.
- [ ] Avoid unnecessary JavaScript, oversized dependencies, excessive re-renders, unbounded background work and large assets.
- [ ] Lazy-load non-critical resources and defer expensive work until it is needed. Keep the initial experience useful and fast.
- [ ] Use efficient animation techniques and provide reduced-motion alternatives. Remove or simplify effects that cause dropped frames, excess battery use or input delay.
- [ ] Verify responsive layouts at representative viewport sizes and test both touch and pointer interactions.
- [ ] Ensure slow or failed network requests, offline conditions where relevant, and interrupted sessions produce understandable recovery paths.

### System analysis and architecture

- [ ] Inspect the existing repository, application structure, dependencies, data flows and deployment setup before proposing changes.
- [ ] Write a technical design for significant features. Explain component boundaries, data ownership, API contracts, state management, database changes, integrations and failure handling.
- [ ] Preserve existing working behaviour and follow established project conventions unless a documented design decision justifies changing them.
- [ ] Define authorization and data ownership at the backend boundary. Never rely on hiding a button in the frontend as the only security control.
- [ ] Review privacy, security, accessibility, scalability, maintainability and operational risks during design.
- [ ] Keep secrets and privileged credentials on trusted server-side infrastructure. Never expose them in browser code or public repositories.
- [ ] Document consequential architecture decisions, alternatives considered and reasons for the selected approach.
- [ ] Prefer modular, testable components and clear interfaces over premature complexity or unnecessary abstraction.

### Testing and quality assurance

- [ ] Create a test plan from requirements and acceptance criteria before implementation is considered complete.
- [ ] Add unit tests for important logic and validation rules.
- [ ] Add integration tests for APIs, database operations, authentication, authorization and external services.
- [ ] Add end-to-end tests for critical student and administrator journeys.
- [ ] Test role boundaries explicitly, including attempts by ordinary Admin users to perform Super Admin-only actions.
- [ ] Test invalid input, empty data, duplicate actions, timeouts, network failures, permission denial, revoked permissions and recovery paths.
- [ ] Test responsive behaviour, keyboard accessibility, screen-reader essentials and reduced-motion settings.
- [ ] Run regression tests to ensure new work has not broken existing features.
- [ ] Run security checks and dependency reviews appropriate to the technology stack. Fix or formally assess high-risk findings before release.
- [ ] Record test results and unresolved defects. Do not mark a feature complete merely because it works on one developer's device.

### Security, privacy and governance

- [ ] Apply least-privilege access and role-based authorization across Admin and Super Admin capabilities.
- [ ] Log sensitive administrative actions with actor, action, target and timestamp. Protect audit records from unauthorized alteration.
- [ ] Require deliberate confirmation for destructive or high-impact operations; use additional approval for especially sensitive actions where justified.
- [ ] Validate and authorize sensitive operations on the server. Protect against common web application vulnerabilities.
- [ ] Collect only data needed for a clearly stated purpose. Document consent, retention, deletion and access rules for personal data.
- [ ] Do not use real student data in development or testing unless access is authorized and the data is appropriately protected. Prefer synthetic or anonymized test data.
- [ ] Review access policies, database rules, backups, logging and incident-response procedures before production release.

### Release and operational readiness

- [ ] Use version control with clear commits and reviewable changes. Keep feature work isolated where appropriate.
- [ ] Run automated checks and tests before merging or deployment.
- [ ] Use development, test/staging and production environments appropriately; do not experiment directly on production data.
- [ ] Define deployment steps, environment configuration, database migration and rollback procedures.
- [ ] Monitor errors, availability and important service behaviour after release without collecting unnecessary personal information.
- [ ] Document known limitations, support procedures and ownership for maintaining each feature.
- [ ] Roll out significant or risky features gradually where possible, with a way to disable or roll back a faulty release.
- [ ] Verify the deployed version, not only the local development build.

### Definition of done

A feature is not complete until:

1. Its user problem and requirements are documented and its acceptance criteria are met.
2. Its interface is coherent, responsive, accessible and usable on the devices it claims to support.
3. Its implementation follows the agreed architecture and does not break existing functionality.
4. Appropriate unit, integration, end-to-end, regression and security checks have passed.
5. Performance has been measured on representative devices and meets agreed budgets.
6. Privacy, authorization, failure states and recovery paths have been reviewed.
7. Deployment, monitoring, documentation and rollback needs have been addressed.
8. Remaining limitations and known defects are recorded honestly.

**Quality bar:** Class Clock should feel distinctive because its real capabilities and thoughtful interactions work together. It must be visually memorable without sacrificing speed, accessibility, privacy, reliability or maintainability.


---

## Brand, domain, installation and first-launch experience

**Status:** Planned product and release requirements. Do not purchase domains, register trademarks, publish app-store listings or change production hosting without the product owner's approval and a budget decision.

### Brand identity and official domain

- [ ] Treat Class Clock as a named product with a consistent identity across the website, installed experience, documentation, support channels and future app-store listings.
- [ ] Prefer a short, memorable official domain such as `classclock.com` or `classclock.net`, subject to availability, total cost, renewal terms and a basic trademark/name-conflict review.
- [ ] Check domain availability and ownership through a reputable registrar before making claims or announcing a chosen domain. Do not assume either suggested domain is available.
- [ ] The product owner must approve the domain, registrar, account ownership, renewal responsibility and payment before purchase.
- [ ] Configure the chosen domain with HTTPS, secure DNS settings, appropriate redirects and a clear canonical URL. Redirect alternate approved domains to one canonical domain if more than one is acquired.
- [ ] Avoid exposing temporary hosting-provider URLs as the public product identity. Keep preview and staging addresses separate from the production domain.
- [ ] Plan professional support/contact channels and consistent brand assets when operationally justified. Do not publish personal contact details or invent official support addresses.

### Installable and app-like experience

- [ ] Decide deliberately whether the first release is a responsive website, an installable Progressive Web App (PWA), a native mobile app, or a staged combination. Document the trade-offs, platform support and maintenance cost.
- [ ] If delivered as a PWA, implement and validate the web app manifest, product name, icons, theme colors, start URL, display mode, service-worker strategy and installation flow.
- [ ] Where supported, launch an installed PWA in standalone display mode so ordinary browser address bars and tabs do not dominate the app experience.
- [ ] Be accurate about platform limitations: standalone PWA mode can hide browser chrome during normal use, but it does not erase the underlying domain, guarantee identical behaviour on every browser, or replace a native application.
- [ ] If a native application is later justified, use the platform's proper launch and navigation conventions. Do not build a superficial wrapper merely to claim native-app quality.
- [ ] Design appropriate app icons, splash/launch screens and loading states. Keep launch screens brief and never use them to conceal slow startup.
- [ ] Make authentication, deep links, session restoration, updates, offline behaviour where supported, and error recovery work consistently across installed and browser use.
- [ ] Test installation, launch, updates, notifications (if included), offline/poor-network behaviour and removal on supported Android, iOS and desktop environments. Clearly document platform differences.

### First impression and onboarding

- [ ] Design the first visit and first launch as a core product journey, not an afterthought.
- [ ] Create a distinctive introduction that communicates what Class Clock does, who it helps and what makes its real capabilities different.
- [ ] Use a short, purposeful opening experience with polished typography, intentional motion and original interface elements. Do not rely on AI-generated imagery, generic stock art or a long promotional slideshow.
- [ ] Let visitors understand the product quickly and reach a meaningful action without unnecessary registration barriers.
- [ ] Make the first signed-in session useful: guide a student through the minimum setup needed to create or personalize a timetable and see an immediate, understandable result.
- [ ] Ask only for information and permissions needed at that point. Explain why each permission is requested and allow users to continue when optional permissions are declined.
- [ ] Provide a clear path to explore, skip or revisit onboarding. Do not trap users in an animation or tutorial.
- [ ] Ensure the introduction is fast, accessible, responsive and respectful of reduced-motion preferences, low-end devices and limited network connections.
- [ ] Measure onboarding completion and time-to-first-value using privacy-conscious analytics. Do not equate more screens, longer sessions or more collected data with a better experience.

### Feature value, breadth and depth

- [ ] Build a product with meaningful breadth and depth: enough useful capabilities to serve real academic workflows, with each capability reliable and well-integrated.
- [ ] Prioritize features by demonstrated user value and quality. Do not inflate feature counts with duplicate, decorative, unfinished or unreliable functions.
- [ ] For each major feature, document the user problem, intended outcome, workflow, dependencies, risks, acceptance criteria and maintenance owner.
- [ ] Ensure the product's distinctive features are demonstrable and useful, not just marketing claims.
- [ ] Validate the most important journeys with representative students and administrators before broad release. Use feedback to improve the product rather than adding features indiscriminately.
- [ ] Maintain a roadmap that separates launch-critical scope, post-launch improvements and long-term ideas. Protect reliability and maintainability from uncontrolled scope growth.

### Domain and launch acceptance criteria

The public release is not ready until the selected official domain is approved and correctly configured; HTTPS and redirects are verified; temporary preview URLs are not presented as the product's public identity; the intended browser/install experience has been tested on supported platforms; and first-time users can understand the product and reach a useful first outcome without avoidable friction.

The release plan must state exactly which platforms and installation modes are supported. Do not claim native-app behaviour, universal standalone support, offline functionality or device compatibility unless it has been implemented and tested.


---

## Student application progress log

### 2026-12-03 — Foundation started
- [x] Confirmed the student-facing application is the scope of this branch.
- [x] Excluded Admin Panel and Super Admin Panel work; those remain with the co-developer.
- [x] Created isolated branch `feat/student-app-foundation` from `main`.
- [x] Added the initial Next.js App Router, React, TypeScript, and Tailwind CSS foundation.
- [x] Added student product scope and architecture documentation.
- [x] Added CI checks for lint, TypeScript, and production build.
- [ ] Run and verify CI checks; no local development device or runner is connected in this session.
- [ ] Confirm backend project ownership, schema, and authentication configuration before integration.

This progress log applies only to the student application. It does not report the Admin Panel or Super Admin Panel as implemented or tested.


## Student application implementation progress

### 2026-12-03 — First functional student workspace
- [x] Replaced the introductory placeholder page with the student workspace.
- [x] Added Overview, Timetable, My Courses, and Study Planner sections.
- [x] Added local-browser persistence with a versioned storage key and defensive parsing.
- [x] Added course creation with duplicate course-code validation.
- [x] Added weekly class creation, removal, and same-day overlap prevention.
- [x] Added study-task creation and completion toggles.
- [x] Added responsive layouts, semantic controls, keyboard focus indicators, and reduced-motion handling.
- [x] Added unit tests for schedule conflict detection, sorting, and weekday conversion.
- [ ] Run lint, TypeScript, unit tests, and production build in a connected development environment or GitHub Actions runner.
- [ ] Add browser-level accessibility and end-to-end tests.
- [ ] Confirm backend project ownership, schema, and authentication configuration before cloud persistence.

**Important:** All current workspace records are saved only in the browser that created them. This is not account-based or synchronized storage. No student records are preloaded. Admin Panel and Super Admin Panel remain outside this branch.


### 2026-12-03 — Student PWA foundation
- [x] Chose an installable Progressive Web App as the student application's delivery model; the product remains a web application, not a native wrapper.
- [x] Added the Next.js web app manifest with the Class Clock identity, standalone display mode, launch URL, and existing forest-green/lime theme.
- [x] Added original, programmatically drawn 192px and 512px Class Clock icons. No AI-generated pictures, illustrations, or videos were used.
- [x] Added service-worker registration, a versioned same-origin asset/navigation cache, and an offline recovery route.
- [x] Added an installation control with browser-prompt support and manual instructions for platforms without that API.
- [ ] Verify install, update, standalone launch, and offline recovery on supported Android, iOS, and desktop browsers.
- [ ] Revisit service-worker navigation caching before adding authentication or private server-rendered student data.
- [ ] Select and approve the official domain, hosting, HTTPS configuration, and production budget before launch.


### 2026-12-03 — PWA verification coverage
- [x] Added automated manifest tests for product identity, standalone display mode, brand colours, and required PNG icon sizes.
- [x] Added service-worker tests for app-shell precaching, offline home-page return visits, and exclusion of API, authentication, and cross-origin requests.
- [ ] Run the full CI quality gate after these changes; address any reported lint, type, test, or production-build failures before requesting merge approval.


### 2026-12-03 — Local workspace persistence resilience
- [x] Make browser storage writes return an explicit success/failure result instead of throwing into UI event handlers.
- [x] Guard access to the browser storage property itself, including restricted browser contexts.
- [x] Keep changes usable in the current tab when persistence fails, while visibly identifying the workspace as unsaved.
- [x] Document the local-only persistence boundary and failure behaviour.
- [x] Add unit coverage for storage write success and quota/access failure.
- [ ] Verify lint, TypeScript, unit tests, and production build in CI after this change.
- [ ] Add browser-level tests for storage denial and cross-tab updates.


---

## Department- and level-based automatic timetable

**Status:** Feature-branch implementation in progress; isolated migration and application verification pending.  
**Initial department:** Computer Science.  
**Reference:** `docs/DEPARTMENT_LEVEL_TIMETABLE_DESIGN.md`.

- [x] Reuse the existing institution, department, academic-session, course, class and timetable schema.
- [x] Add a department selection workflow for students without allowing students to self-assign their academic level.
- [x] Assign the academic level through the AAL2 Admin matric-verification workflow and record the change in the audit log.
- [x] Add level-scoped class/course/timetable RLS policies so 100 Level and 200 Level data remain isolated.
- [x] Add transactional Admin timetable draft creation, cohort/venue overlap checks and an explicit publish action.
- [x] Replace the student Timetable section's manual official-class entry with the published departmental schedule view.
- [x] Add pgTAP coverage for level isolation, unverified students, draft visibility, department selection, Admin cohort assignment and overlap rejection.
- [ ] Run the migration and pgTAP tests on a fresh isolated database; do not apply to production without separate approval.
- [ ] Run lint, typecheck and production builds for the student and Admin applications.
- [ ] Complete the Computer Science course-code mapping and verify every entry against the approved timetable.
- [ ] Confirm the institution's 2026/2027 session and department records exist before publishing.
- [ ] Review the timetable preview with the product owner before publication.

**Current limitation:** The Admin interface creates a structured draft from course rows entered by an authorized Admin. It does not yet parse PDF uploads or seed official Computer Science courses. The student application remains in its existing preview mode until the separate authentication integration is completed.
