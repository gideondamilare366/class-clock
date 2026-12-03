# Student Application — Architecture Baseline

## Status
Initial technical baseline for the student-facing Class Clock application. This is not an assertion that backend services are already provisioned.

## Repository and framework
- Next.js App Router.
- React with TypeScript strict mode.
- Tailwind CSS for design tokens and responsive styling.
- Application code lives under `src/`.
- Student routes and components belong to this application only. Admin and Super Admin applications remain separate.

The App Router is selected because its file-system routing and Server/Client Component model support a modular student experience. See the official [Next.js App Router documentation](https://nextjs.org/docs/app) and [installation guide](https://nextjs.org/docs/app/getting-started/installation).

## Proposed application boundaries
- `src/app`: route segments, layouts, and page composition.
- `src/components`: reusable student-facing UI.
- `src/features`: feature-owned UI and business logic (courses, timetable, planner, profile).
- `src/lib`: shared utilities and service clients.
- `src/types`: shared domain types.

Create these directories when the first feature needs them; avoid empty abstractions.

## Data and authentication decision
The repository does not currently contain a student application, database schema, Supabase project configuration, or authentication implementation. Do not fabricate any of these.

Supabase is a candidate backend because the existing product checklist anticipates Supabase and its current Next.js guidance supports cookie-based authentication through `@supabase/ssr`. Before connecting it:
1. Confirm the actual project and environment ownership.
2. Inspect existing tables, migrations, Auth settings, and Row Level Security policies.
3. Define student-owned data models and access rules.
4. Keep service-role credentials server-only.
5. Test cross-user access denial and session refresh.

Reference: [Supabase Next.js quickstart](https://supabase.com/docs/guides/getting-started/quickstarts/nextjs) and [Supabase SSR client guidance](https://supabase.com/docs/guides/auth/server-side/creating-a-client).

## Security principles
- Enforce ownership and authorization on the server/database, never only by hiding UI.
- Use Row Level Security for student-owned records when Supabase is adopted.
- Validate all user input at trusted boundaries.
- Never expose service-role keys or other privileged secrets to browser code.
- Keep `.env* ` files out of version control, except documented example files containing placeholders only.
- Use synthetic test data only.

## Rendering and state
- Prefer Server Components for static composition and server-side reads.
- Use Client Components only for browser interaction, local state, and browser APIs.
- Keep feature state close to the feature that owns it.
- Avoid global state until a demonstrated cross-feature need exists.

## Quality gates
CI must install from the lockfile when one exists, run ESLint, TypeScript checks, and a production build. Feature work must add relevant unit/integration/end-to-end tests as the corresponding infrastructure is introduced. A green build alone does not prove functional correctness or security.

## Open decisions before backend integration
- Supabase project and environment ownership.
- Student profile and course schema.
- Authentication methods and email verification policy.
- Academic calendar and timezone model.
- Reminder delivery channel and consent model.
