# App brief: Flagsmith

## Goal

Flagsmith is a self-hosted feature flag and remote config service: users sign up, create an organisation and a project, add environments, and create feature flags they can turn on or off per environment. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/Flagsmith/flagsmith |
| Version | tag `v2.299.2`, commit `85afd07c23e6652042b7f508a0536c66284d1688` |
| Licence | BSD-3-Clause (keep `LICENSE.md` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests. Flagsmith also keeps a Helm chart in a separate repository, `Flagsmith/flagsmith-charts`; that chart is forbidden too.

The licence covers the open-source code. Enterprise-only code is pulled in only through the optional `private` extra of the Python package (`pyproject.toml`); the student build does not need it.

## Components

```
browser ──> frontend ──(FLAGSMITH_API_URL)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `api/` | Python, Django/DRF | REST API under `/api/v1`. Tables are created by its migrations, a command of their own (`migrate`), separate from `serve`. |
| frontend | `frontend/` | React, rspack, plus a small Express server (`frontend/api/index.js`) | Serves the built static app and hands the browser its runtime configuration, including the API URL. |
| db | none | official `postgres` image | Stores organisations, projects, environments, features and users. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 8000 | `DATABASE_URL`, `DJANGO_SECRET_KEY`, `DJANGO_ALLOWED_HOSTS`, `FLAGSMITH_DOMAIN`, `FLAGSMITH_FRONTEND_URL`, `CORS_ALLOWED_ORIGINS`, `ENVIRONMENT`, `USE_POSTGRES_FOR_ANALYTICS`, `TASK_RUN_METHOD` |
| frontend | 8080 | the API URL, from `FLAGSMITH_API_URL`, read at runtime by the Express server and handed to the browser through its `/config/project-overrides` endpoint |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- The root `Dockerfile` is a multi-stage, multi-target file with stages such as `oss-api`, `oss-frontend` and `oss-unified`; `oss-unified` bundles both parts into one image.
- The frontend has no standalone Dockerfile; only a Playwright end-to-end one exists (`frontend/Dockerfile.e2e`).
- `DATABASE_URL` is read only `if "DATABASE_URL" in os.environ` (`api/app/settings/common.py`). If it is absent and the older `DJANGO_DB_NAME` style variables are absent too, Django has no database configured at all.
- `DJANGO_SECRET_KEY` defaults to a value generated with `get_random_secret_key()` at process start if it is not set. A new random key on every restart invalidates every signed-in session's token.
- `DJANGO_ALLOWED_HOSTS` defaults to an empty list, which makes Django reject every request by its `Host` header.
- The container's default command is `migrate-and-serve` (`Dockerfile` `CMD`), which runs migrations and then serves in the same process. Upstream's own compose file instead runs a separate `migrate-db` service with `command: migrate` before the `serve` service starts.
- `FLAGSMITH_DOMAIN` and `FLAGSMITH_FRONTEND_URL` default to `localhost:8000` and `http://localhost:8080` in the example compose file, not to the addresses a browser will use through the Gateway.
- The frontend's Express server reads `FLAGSMITH_API_URL` at container start and serves it to the browser through `/config/project-overrides`; it is not baked in at build time.
- `CORS_ORIGIN_ALLOW_ALL` defaults to `not COOKIE_AUTH_ENABLED`, and `COOKIE_AUTH_ENABLED` defaults to `false`, so CORS is wide open unless cookie authentication is turned on. `CORS_ALLOWED_ORIGINS` is only consulted when `CORS_ORIGIN_ALLOW_ALL` is `false`.
- `TASK_RUN_METHOD` defaults to `SEPARATE_THREAD` unless `RUN_BY_PROCESSOR` is set; the separate `flagsmith-task-processor` service in upstream's compose file is only needed for the other mode.
- `USE_POSTGRES_FOR_ANALYTICS` defaults to `false`; the `INFLUXDB_*` variables default to empty strings, so usage analytics have nowhere to go unless one of the two is configured.
- Redis is read with `DJANGO_REDIS_IGNORE_EXCEPTIONS` defaulting to `true`, so a missing Redis does not raise an error; it is used only as an optional cache.
- The api image collects static files with `collectstatic` during the build, before a database is reachable.
- The api Dockerfile's final stages run as `USER nobody`.

## Endpoints

Base path `/api/v1`. Swagger UI is served at `/api/v1/docs/`, with the raw schema at `/api/v1/swagger.json`.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/health/liveness/` | Liveness check of the api process. Good first check that the api is up. | no |
| POST | `/api/v1/auth/users/` | Create a user (sign up). | no |
| POST | `/api/v1/auth/login/` | Log in, returns an auth token. | no |
| POST | `/api/v1/organisations/` | Create an organisation. | token |
| POST | `/api/v1/projects/` | Create a project in an organisation. | token |
| GET | `/api/v1/environments/` | Environments of a project. | token |
| POST | `/api/v1/projects/{project_pk}/features/` | Create a feature flag in a project. | token |
| PUT | `/api/v1/environments/{environment_api_key}/featurestates/{id}/` | Turn a feature flag on or off in an environment. | token |

## Data schema

Main tables (the migrations create them; you never run SQL by hand):

```
organisations ──< projects ──< environments ──< feature_states >── features
                                    │
                                    └──< identities
users ──< user_organisations >── organisations
```

| Table | Holds |
|-------|-------|
| `organisation` | The top-level account that owns projects. |
| `project` | A project inside an organisation; features belong to a project. |
| `environment` | A deployment target of a project (e.g. dev, prod), each with its own flag values. |
| `feature` | A feature flag or remote config value, defined at the project level. |
| `feature_state` | The on/off state and value of a feature in one environment. |
| `segment` | A rule-based group of users or identities used to target flags. |
| `identity` | An end user of the flagged application, tracked per environment. |
| `ffadmin_user` | Dashboard accounts (the Django user model). |
| `audit_log` | A record of changes to flags, environments and projects. |

## It works when

Through the Gateway, in a browser:

1. Sign up for a user account and log in.
2. Create an organisation, a project, an environment and a feature flag; turn the flag on for that environment.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the organisation, project, environment and flag are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/health/liveness/` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
