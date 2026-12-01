# Class Clock Development Checklist

This file records planned product requirements that must not be lost during implementation. Developers and coding agents (including Codex) must read this checklist before making changes and update it as work progresses.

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
