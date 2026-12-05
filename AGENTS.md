# Class Clock — Student Application Instructions

## Scope
This branch contains only the student-facing Class Clock application. The Admin Panel and Super Admin Panel are owned by a separate co-developer and must not be added, modified, or coupled to this application here.

## Required workflow
1. Read `DEVELOPMENT_CHECKLIST.md`, `docs/PRODUCT_SCOPE.md`, and `docs/ARCHITECTURE.md` before changing application code.
2. Inspect the relevant files, dependencies, data flow, and existing tests before editing.
3. Keep changes focused and preserve working behaviour.
4. Explain non-trivial architectural decisions in the relevant documentation.
5. Add or update tests for behaviour changes.
6. Run lint, typecheck, tests, and production build. Never report a check as passing unless it actually ran successfully.
7. Do not commit to or merge into `main). Work on a feature branch and request the product owner's permission before any merge to `main`.
8. Never commit secrets, credentials, real student data, or local environment files.

## Engineering principles
- Use TypeScript with strict checks.
- Prefer accessible semantic HTML and keyboard-operable controls.
- Keep the mobile experience first-class.
- Keep student data private and enforce authorization at trusted backend boundaries.
- Do not invent connected services, sample student records, or claim features are live when they are not.
- Do not implement the future Personalized Behaviour Learning System unless the product owner explicitly authorizes it.
