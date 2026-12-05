# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

This is the first backend foundation. It does not yet authenticate users, read or write student data, or connect to a live D1 database. Those capabilities will be added only with tested authorization and migration boundaries.

## Runtime

- Cloudflare Workers
- TypeScript
- Hono HTTP router
- Cloudflare D1 for relational application data
- SQL migrations committed under `migrations/`

## Local quality checks

From this directory:

```sh
npm install
npm test
npm run typecheck
```

## Security boundary

All requests are untrusted. The API will enforce identity, role and institution/resource scope on the server. Frontend navigation and hidden controls are never authorization. Do not add real student records or credentials to this repository.
