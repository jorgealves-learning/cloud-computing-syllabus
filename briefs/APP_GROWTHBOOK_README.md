# App brief: GrowthBook

## Goal

GrowthBook is a self-hosted feature flag and A/B testing platform: users sign up, create a project, add feature flags, and run experiments on them. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/growthbook/growthbook |
| Version | tag `v5.2.2`, commit `7dd6b4a823dd211aa4a95227e58c7d2234b5f908` |
| Licence | MIT, except `packages/back-end/src/enterprise`, `packages/front-end/enterprise` and `packages/shared/src/enterprise`, which are under the GrowthBook Enterprise Licence (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests. Upstream has a Helm chart in `charts/growthbook`: it is forbidden.

## Components

```
browser ──> frontend ──(API_HOST)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `packages/back-end` | Node/TypeScript (Express), plus a Python 3.11 `gbstats` statistics engine built into the image | REST API under `/api/v1` and `/api/v2`, plus app-level routes (login, register) at the root. Creates its MongoDB collections on first write. |
| frontend | `packages/front-end` | Next.js | Server-rendered app: calls the api from the browser, using an API URL it fetches from its own server at request time. |
| db | none | official `mongo` image | Stores organizations, users, features, experiments and everything else, in collections with no fixed schema. |

The `packages/stats` Python package (`gbstats`) is a fact of the upstream api build, not an optional extra: the api image installs it into a virtual environment and the Node process calls it for experiment statistics. Python is allowed for this.

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 3100 (`BACKEND_PORT`, falls back to `PORT`, defaults to 3100) | `MONGODB_URI`, `JWT_SECRET`, `ENCRYPTION_KEY`, `APP_ORIGIN`, `API_HOST`, `CORS_ORIGIN_REGEX`, `IS_CLOUD`, `ALLOW_SELF_ORG_CREATION`, `UPLOAD_METHOD` |
| frontend | 3000 (Next.js default) | the API URL, from its own `/api/init` route at runtime, which reads the `API_HOST` environment variable on the server side (not baked into the build, not read directly by the browser) |
| db | 27017 | the standard variables of the official `mongo` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream builds a **single** image that runs both the api and the frontend processes under a PM2-style supervisor (`ecosystem.config.js`). You need two images.
- The api build compiles the `gbstats` Python package into a virtual environment as part of the same image build; it is not a separate service.
- `JWT_SECRET` and `ENCRYPTION_KEY` both default to the string `"dev"`. The code refuses to start with that default when `NODE_ENV=production` (or outside localhost), but accepts it otherwise.
- `APP_ORIGIN` controls the CORS allow-list for the api's root-level routes (login, register). If it does not match the address the browser uses, those requests are blocked.
- The versioned REST API under `/api/v1` and `/api/v2` allows CORS from any origin and is authenticated with bearer API keys, which is a different mechanism from the browser login flow.
- The frontend's `/api/init` route reads `API_HOST` at runtime and returns a browser-reachable URL. Preserve `/auth` at that public URL (for example, on a dedicated API hostname): the refresh cookie is scoped to `/auth`, so adding a Gateway prefix before it breaks session refresh even if the Gateway strips the prefix upstream.
- `MONGODB_URI` has no default: if it is empty, the api falls back to building a URI from `MONGODB_USERNAME`, `MONGODB_PASSWORD`, `MONGODB_HOST`, `MONGODB_PORT` and `MONGODB_DBNAME`, and if none of those are set either, MongoDB cannot be reached.
- `UPLOAD_METHOD` defaults to `local`, which writes to a directory inside the api container (`packages/back-end/uploads`). That directory needs a volume, and the api's own code checks that it is writable at startup and only warns, it does not fail, if it is not.
- The final image runs as a non-root user; upstream's own code comments warn that a volume created by an older root-owned image silently breaks uploads for the non-root user.
- There is no migrations step: MongoDB is schemaless and the api creates its collections as it writes to them.
- The healthcheck route (`/healthcheck`) is mounted at the api root, not under `/api/v1`.

## Endpoints

Base path `/api/v1` for the versioned REST API (bearer token authenticated); the api also serves app-level routes at its root (cookie/session authenticated, used by the frontend itself). The OpenAPI spec is served at `/api/v1/openapi.yaml`.

| Method | Path | What it does | Auth |
|--------|------|---------------|------|
| GET | `/healthcheck` | Returns `{status: 200, healthy: true}`. Good first check that the api is up. | no |
| POST | `/auth/register` | Create a user (app-level route, used by the frontend). | no |
| POST | `/auth/login` | Log in, sets a session cookie. | no |
| GET | `/api/v1/projects` | List the organization's projects. | bearer API key |
| POST | `/api/v1/projects` | Create a project. | bearer API key |
| GET | `/api/v1/features` | List feature flags. | bearer API key |
| POST | `/api/v1/features` | Create a feature flag. | bearer API key |
| GET | `/api/v1/experiments` | List experiments. | bearer API key |

## Data schema

Main collections (the api creates them as it writes; you never run SQL by hand):

```
organizations ──< users (members)
organizations ──< projects ──< features
organizations ──< experiments
organizations ──< datasources, metrics, savedgroups
```

| Collection | Holds |
|------------|-------|
| `organizations` | Organizations and their members. |
| `projects` | Projects, scoped to an organization. |
| `features` | Feature flags and their rules. |
| `experiments` | A/B tests and their results. |
| `datasources` | Connections to the analytics warehouses an organization uses. |
| `metrics` | Metric definitions used by experiments. |
| `savedgroups` | Reusable user segments / targeting groups. |

## It works when

Through the Gateway, in a browser:

1. Sign up (create the first organization and user) and log in.
2. Create a project and a feature flag in it.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the project and the feature flag are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/healthcheck` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
