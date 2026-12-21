# App brief: Unleash

## Goal

Unleash is a self-hosted feature flag management platform: an admin logs in, creates feature flags in a project, and turns them on or off per environment, so other applications can read their state through an SDK. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so an admin can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/Unleash/unleash |
| Version | tag `v8.4.0`, commit `57bd8f062cb0848efcf550ae84deacba3dd5a1cd` |
| Licence | AGPL-3.0 (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests. Upstream also publishes a Helm chart in a separate repository, `Unleash/helm-charts`: it is forbidden too.

## Components

```
browser (same origin) ── /api, /auth, /logout, /health ──> api ──> db
                     └── all other UI paths ────────────> frontend
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | repository root (`src/`, `Dockerfile`) | Express (Node.js, TypeScript), pnpm | REST API under `/api/admin`, `/api/client` and `/api/frontend`. Creates and migrates its tables on start. |
| frontend | `frontend/` | React, Vite, pnpm | Single-page app: static files served by any web server, calls the API from the browser. |
| db | none | official `postgres` image | Stores projects, feature flags, environments, strategies and events. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 4242 | `DATABASE_URL` (or `DATABASE_HOST`, `DATABASE_NAME`, `DATABASE_USERNAME`, `DATABASE_PASSWORD`), `DATABASE_SSL`, `DATABASE_DISABLE_MIGRATION`, `UNLEASH_DEFAULT_ADMIN_USERNAME`, `UNLEASH_DEFAULT_ADMIN_PASSWORD`, `INIT_FRONTEND_API_TOKENS`, `INIT_BACKEND_API_TOKENS`, `UNLEASH_FRONTEND_API_ORIGINS` |
| frontend | the port of the web server you choose | no API URL at all: the upstream build reads a `baseUriPath` HTML meta tag at runtime and calls the api with relative, same-origin paths (`frontend/src/utils/formatPath.ts`) |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream's `Dockerfile` builds a **single** image and copies `frontend/build` into the server's build output. Even with a separate frontend image, the unmodified API reads `index.html` and loads `favicon.ico` from its public folder at startup (`src/lib/app.ts`), before it can serve API requests. Keep those files in the API image or explicitly disable the API's frontend startup code.
- The frontend has no build-time or runtime API URL setting: relative paths only work when frontend and api share an origin. A separate frontend container needs its own way to reach the api.
- `UNLEASH_FRONTEND_API_ORIGINS` defaults to `*`, open to every origin.
- `DATABASE_URL` and the separate `DATABASE_HOST`/`DATABASE_NAME`/`DATABASE_USERNAME`/`DATABASE_PASSWORD` variables are both read; with none of them set, the api has no database to connect to and fails to start.
- `DATABASE_SSL` has no default shown in the compose file; upstream's own compose sets it to `false` for a plain PostgreSQL container.
- Migrations run inside the api process on every start, through 420+ migration files, unless `DATABASE_DISABLE_MIGRATION` is set. This happens on every replica that starts.
- There is no self-registration endpoint. The only built-in account is the one created from `UNLEASH_DEFAULT_ADMIN_USERNAME` and `UNLEASH_DEFAULT_ADMIN_PASSWORD` on first start; other users are invited by an admin or added through a public sign-up link (table `public_signup_tokens`).
- `INIT_FRONTEND_API_TOKENS` and `INIT_BACKEND_API_TOKENS` seed the API tokens that SDKs use; without them no token exists until one is created through the UI.
- The api image in the upstream `Dockerfile` is built in two stages: a full install with `pnpm install` and `pnpm prepare:backend`, then `pnpm prune --prod`. The final stage still needs `node_modules`.
- The default project (`id: default`) is created by a migration the first time the database is set up; creating additional projects is not available in this edition.
- The api process runs as the `node` user in the upstream image, not as a numeric UID.

## Endpoints

Base path `/api`. The api serves its OpenAPI document at `/docs/openapi`.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/health` | Returns `{"health":"GOOD"}` when the HTTP process responds; it does not test readiness. | no |
| GET | `/ready` | Returns 503 while the frontend API cache is not ready or when the optional database readiness check fails. | no |
| POST | `/auth/simple/login` | Log in with username and password, returns a session cookie. | no |
| GET | `/api/admin/user` | Details of the current logged-in user. | session |
| GET | `/api/admin/projects` | Projects visible to the user (at least `default`). | session |
| GET | `/api/admin/projects/{projectId}/features` | Feature flags of a project. | session |
| POST | `/api/admin/projects/{projectId}/features` | Create a feature flag in a project. | session |
| POST | `/api/admin/projects/{projectId}/features/{featureName}/environments/{environment}/on` | Enable a feature flag in an environment. | session |
| GET | `/api/client/features` | Feature flags and their strategies, for SDKs. | token |

## Data schema

Main tables (the api creates and migrates them on start; you never run SQL by hand):

```
projects ──< features ──< feature_environments >── environments
                 │               │
                 │               └──< feature_strategies
                 └──< events
users ──< api_tokens
client_applications      (populated by SDKs that call in)
```

| Table | Holds |
|-------|-------|
| `projects` | Projects; the migration seeds one, `default`. |
| `features` | Feature flags, each owned by a project. |
| `environments` | Environments a flag can be enabled or disabled in (e.g. `development`, `production`). |
| `feature_environments` | Whether a flag is enabled in a given environment. |
| `feature_strategies` | Activation strategies attached to a flag in an environment (e.g. gradual rollout). |
| `events` | Audit log of every change made in the instance. |
| `users` | Accounts, including the default admin. |
| `api_tokens` | Tokens SDKs and the frontend use to read flags. |
| `client_applications` | SDK instances that have registered by calling the client API. |

## It works when

Through the Gateway, in a browser:

1. Log in as the default admin.
2. In the `default` project, create a feature flag and enable it in an environment.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the feature flag is still there, still enabled.

Paste the matching evidence in your README (Verify section): `curl` of `/health` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
