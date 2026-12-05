# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

This is the first backend foundation. It currently exposes a health endpoint only. It does not yet authenticate users, read or write student data, or connect to a live database. Those capabilities will be added only with tested authorization and migration boundaries.

## Runtime and data platform

- Cloudflare Workers
- TypeScript and Hono
- Cloudflare Hyperdrive for managed PostgreSQL connection pooling
- Neon PostgreSQL for relational application data
- node-postgres (`pg`) with parameterized SQL and reviewed SQL migrations
- PostgreSQL Row-Level Security (RLS) for defense in depth

## Local quality checks

From this directory:

```sh
npm install
npm test
npm run typecheck
```

## Security boundary

All requests are untrusted. The API will enforce identity, role and institution/resource scope on the server. Protected database work will use transaction-local tenant context and RLS. All queries that depend on that context must use a cache-disabled Hyperdrive binding. Frontend navigation and hidden controls are never authorization. Do not add real student records or credentials to this repository.

## Deployment status

No database, Hyperdrive configuration, Worker deployment, custom domain, or production secret has been created. Provision these only after the schema, authentication model, and environment separation have been reviewed.
