# Class Clock Website Engineering Standard

**Applies to:** Student application, Admin Panel and Super Admin Panel.
**Status:** Mandatory baseline for all future website and web-app work.

This standard consolidates the product owner's standing requirements. It supplements, and does not replace, the approved architecture, product scope, feature-specific design brief or repository ownership boundaries.

## 1. Work planning and scope control
- Inspect the repository, architecture, current branch, dependencies, data flow and existing tests before editing.
- Read the development checklist, product scope, architecture and relevant feature documentation.
- Research unfamiliar or security-sensitive implementation choices before selecting an approach.
- Define the problem, intended users, user journeys, functional and non-functional requirements, acceptance criteria, edge cases and risks before implementation.
- Work on a feature branch. Preserve existing work and avoid unrelated refactors.
- Do not begin a later feature until the current feature has passed its tests, security review, documentation and product-owner review.
- Do not invent users, matric numbers, institutional records, integrations or operational capabilities.
- Keep explicitly deferred features out of scope unless the product owner changes the scope.
- Do not merge to main without explicit product-owner approval.

## 2. Security and privacy
- Treat security as a design requirement, not a final checklist.
- Enforce authentication and authorization in trusted server code for every protected page, Route Handler, Server Action and mutation. Hiding a button is not access control.
- Enforce tenant, institution, class and record ownership boundaries in PostgreSQL Row Level Security. Use least-privilege grants and fail closed on missing claims, missing configuration or query errors.
- Validate and constrain every untrusted input at the server boundary. Enforce request-size limits, allowed actions, identifier formats and same-origin protections for cookie-authenticated writes.
- Never trust a client-supplied user ID, role, institution scope, actor identity or permission claim. Derive the actor from a verified server-side Supabase Auth token.
- Never expose Supabase service-role keys, database passwords, private API keys, signing secrets, OAuth client secrets or privileged credentials to browser code, HTML, source maps, logs or public build artifacts.
- NEXT_PUBLIC_ is only for values explicitly safe to disclose, such as a Supabase project URL and publishable/anon key. Never prefix a secret with NEXT_PUBLIC_.
- Keep .env* out of Git except .env.example containing clearly fake placeholders. Rotate any credential that is found in source history or a public artifact; deleting it from the latest commit is not enough.
- Use server-only modules for privileged integrations. Prefer user-scoped Supabase clients and RLS; do not introduce a service-role client when ordinary authenticated RLS can perform the task.
- Protect administrative actions against CSRF, replay, privilege escalation, cross-institution access and mass assignment.
- Preserve audit history for privileged changes. Prefer revocation/status transitions over destructive deletion when history matters.
- Minimize personal data, explain collection, define retention and deletion, and do not use real student data in development or tests.
- Do not log credentials, access tokens, passwords, private student data or full sensitive request bodies.

## 3. Database and backend discipline
- Review schema, constraints, indexes, grants, RLS policies, triggers, SECURITY DEFINER functions and search paths together.
- SECURITY DEFINER functions must use a fixed safe search path, explicit grants and the minimum required privileges.
- Test both allowed and denied behaviour: cross-user, cross-class, cross-course, cross-institution, suspended/revoked accounts, role escalation, self-privilege changes and destructive operations.
- Test migrations against a fresh isolated database and the real migration history. Do not repair migration history by guesswork.
- Do not apply production migrations or write production data without explicit approval naming the target project and operation.
- Do not claim a live integration is active until it has been verified against the intended environment.

## 4. Frontend, UX and visual quality
- Design around real user workflows, not generic dashboard templates or decorative effects.
- Use a coherent design system for typography, spacing, color, components, focus, error and loading states.
- Keep the interface clean, purposeful, distinctive and consistent with Class Clock's identity.
- Do not use AI-generated pictures, illustrations, videos or other visual assets in the product. Prefer original CSS/SVG graphics or appropriately licensed real assets.
- Motion must communicate state or improve usability. Avoid excessive animation, unnecessary JavaScript and effects that harm battery, memory or responsiveness.
- Desktop may use pointer and hover affordances, but no essential action may depend on hover.
- Mobile is a first-class experience, with touch-sized controls and layouts designed for small screens rather than merely compressed.
- Support keyboard navigation, semantic HTML, screen readers, visible focus, adequate contrast and reduced-motion preferences.
- Every interactive control must have meaningful loading, disabled, success and error behaviour. No decorative or fake controls.

## 5. Performance and reliability
- Consider low-end Android devices, limited memory, constrained networks and battery use.
- Avoid oversized dependencies, unnecessary client components, excessive re-renders, unbounded background work and large assets.
- Measure performance and bundle impact for significant changes. Establish feature-specific budgets before release.
- Handle empty, loading, offline, timeout, retry and partial-failure states without losing user data.
- Do not claim background notifications, offline persistence or device-level controls work unless verified on supported devices.

## 6. Testing, review and delivery
Before a feature is considered complete:
1. Run formatting/lint, TypeScript checks, unit tests, database/RLS tests and production builds for every affected application.
2. Add tests for every changed permission boundary and important failure path.
3. Inspect dependency audit results and scan source/build output for exposed secrets.
4. Review responsive behaviour, accessibility, reduced motion and lower-end device impact.
5. Review the diff for unrelated changes, unsafe defaults, debug output, secrets and misleading UI copy.
6. Update architecture/security documentation and the development checklist with actual verification evidence.
7. Report what changed, what passed, what remains incomplete and which production actions still need approval.

Never report a test, security scan, build, deployment or production change as successful unless it actually ran and its result was checked.

## 7. Deployment and infrastructure boundary
- GitHub is the source of truth for code review and feature branches.
- The selected backend is Gideon's existing Supabase project, not another personal Supabase project.
- Do not deploy, link, preview, promote or otherwise operate Vercel for this project unless the product owner explicitly changes this standing instruction.
- Do not introduce paid infrastructure or paid database branches without explicit approval.
- Production database changes require separate explicit approval even when CI is green.