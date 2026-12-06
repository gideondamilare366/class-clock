# Class Clock — Student Application Instructions

## Scope
This branch normally contains the student-facing Class Clock application. Keep the Student app and the separately owned Admin/Super Admin app architecturally separate. The product owner may explicitly authorize coordinated work in the Admin/Super Admin app; when they do, limit changes to the requested admin feature and preserve the separate app boundary.

## Required workflow
1. Read `DEVELOPMENT_CHECKLIST.md`, `docs/PRODUCT_SCOPE.md`, `docs/ARCHITECTURE.md`, and `docs/WEBSITE_ENGINEERING_STANDARD.md` before changing application code.
2. Inspect the relevant files, dependencies, data flow, and existing tests before editing.
3. Keep changes focused and preserve working behaviour.
4. Explain non-trivial architectural decisions in the relevant documentation.
5. Add or update tests for behaviour changes.
6. Run lint, typecheck, tests, and production build. Never report a check as passing unless it actually ran successfully.
7. Work on a feature branch. Never commit directly to `main`; request the product owner's explicit permission before merging.
8. Never commit secrets, credentials, real student data, or local environment files.

## Engineering principles
- Use TypeScript with strict checks.
- Prefer accessible semantic HTML and keyboard-operable controls.
- Keep the mobile experience first-class.
- Keep student data private and enforce authorization at trusted backend boundaries.
- Do not invent connected services, sample student records, or claim features are live when they are not.
- Do not implement the future Personalized Behaviour Learning System unless the product owner explicitly authorizes it.
