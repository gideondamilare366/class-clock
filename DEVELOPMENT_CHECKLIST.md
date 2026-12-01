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
