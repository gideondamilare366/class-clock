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

1. Obtain approval and access to the actual shared Supabase project.
2. Inspect existing migrations, tables, Auth configuration, RLS policies, Edge Functions and storage rules.
3. Agree the identity mapping and role/permission matrix with the student application.
4. Implement server-side authorization and RLS before exposing real records.
5. Add audit event persistence, tests and staging verification.

Never place a Supabase service-role key in browser code. Do not assume the project is owned by the Admin Panel developer.
