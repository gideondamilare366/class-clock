# Class Clock Administration

A standalone Next.js application for the Admin and Super Admin workspaces.

## Scope and ownership

- This project is separate from the student-facing application.
- Admin owns operational academic records and publishing workflows.
- Super Admin owns platform-wide governance, institution provisioning, privileged identity management and access policy.
- Course Representatives are restricted to courses explicitly assigned to them.
- Students use the separate student application.

## Application entry point

The earlier static HTML proof-of-concept has been superseded by this standalone Next.js application and removed. Run and review this project through its own package scripts.

## Current status

This is a frontend and architecture foundation. It does not connect to Supabase, authenticate users, or perform live administrative mutations. The interface labels this limitation explicitly. No real student records or fabricated metrics are included.

## Run locally

From this directory:

```bash
npm install
npm run dev
```

The application runs at the local Next.js development URL. Routes:

- `/admin` and `/admin/*`
- `/super-admin` and `/super-admin/*`

## Required before backend integration

1. Verify the existing shared Supabase project, applied migrations and Auth configuration.
2. Review the current database schema and Row Level Security policies against the approved role matrix.
3. Confirm the identity mapping and institution scope shared with the student application.
4. Implement server-side authorization and RLS before exposing real records or enabling mutations.
5. Add audit event persistence, tests and staging verification.

Never place database credentials or authentication signing secrets in browser code.
