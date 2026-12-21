# App brief: Endurain

## Goal

Endurain is a self-hosted fitness tracker: users sign up, log activities (runs, rides, workouts) from uploaded files, track gear and health metrics, and follow other users. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/endurain-project/endurain |
| Version | tag `v0.22.3`, commit `eb71406dd73ae55fa419cc1936ed7dc6299530ea` |
| Licence | AGPL-3.0 (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests.

## Components

```
browser ──> frontend ──(/api/v1)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `backend/app/` | FastAPI (Python), uv | REST API under `/api/v1`. Runs its Alembic migrations on start. |
| frontend | `frontend/` | Vue 3, Vite | Single-page app: static files served by any web server, calls the API from the browser. |
| db | none | official `postgres` image | Stores users, activities, gear, health metrics and more. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 8080 | `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_DATABASE`, `SECRET_KEY`, `FERNET_KEY`, `ENDURAIN_HOST`, `TZ` |
| frontend | the port of the web server you choose | the API URL, from `window.env.ENDURAIN_HOST`, written into a runtime `env.js` file (upstream's `docker/start.sh` does this; the mechanism, not the script, is what you reproduce) |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream builds a **single** image: the `frontend-build` stage output (`frontend/dist`) is copied into the backend image and served by it. You need two images.
- `DB_HOST` defaults to `postgres` and `DB_PORT` to `5432`. If you do not set them, the api runs and nothing reaches your database Service.
- `SECRET_KEY`, `FERNET_KEY`, `DB_PASSWORD` and `ENDURAIN_HOST` are required: the api refuses to start without them (`core/config.py: check_required_env_vars`).
- The frontend reads the API origin from `window.env.ENDURAIN_HOST`, set by a small script run at container start, not at build time, and not from a Vite env variable.
- In production, `ENDURAIN_HOST` is the only allowed browser origin. For the plain-HTTP lab, port-forward the Envoy Gateway Service as in session 06 and use `http://localhost:<port>` for both the browser and `ENDURAIN_HOST`. Endurain's `Secure` refresh cookie works on localhost, but not on non-localhost HTTP addresses.
- `/openapi.json` and the interactive docs only exist when `ENVIRONMENT` is `development` or `demo`; in `production` (the default) there is no OpenAPI endpoint at all.
- Creating the first user is not open self-registration: it needs a one-time setup token the api prints to its own log at first start.
- `/app/backend/data` holds uploaded activity files, user images and server images; it needs a volume, or everything is lost when the Pod restarts.
- `/app/backend/logs` is another writable directory the container expects.
- The api runs as a fixed non-root `appuser` (UID/GID 1000 by default in the upstream Dockerfile) and the data/logs directories must be writable by whatever UID your container runs as.
- The database needs PostgreSQL 17 or later with the ICU and lz4 extensions built in; the official `postgres` image has both, but not every tag or variant does.
- Startup runs Alembic and the data migrations under a PostgreSQL advisory lock. Replicas starting together wait for the lock and only apply pending migrations, so the built-in startup sequence satisfies the project's once-only migration requirement.
- A durable-job worker role exists in the same image (`APP_ROLE=worker`), gated by `JOBS_ENABLED`, which defaults to `false`. It is optional and stays off by default.
- Redis and S3 object storage are optional extras of the same codebase, selected by `STATE_URI`/`REDIS_URL`/`STORAGE_URI`; none are required for a single-node deployment.
- Upstream ships only a Dockerfile and a `docker-compose.yml.example`. There is no Helm chart.

## Endpoints

Base path `/api/v1`. OpenAPI/Swagger is only served when `ENVIRONMENT` is `development` or `demo`; otherwise there is none.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/about` | API name, version and licence. Good first check that the api is up. | no |
| GET | `/public/onboarding` | Whether the installation still needs its first administrator. | no |
| POST | `/public/onboarding` | Create the first administrator, with the setup token printed in the server log. | no |
| POST | `/auth/login` | Log in, returns an access token. | no |
| GET | `/gears` | List the user's gear (bikes, shoes, …). | token |
| POST | `/gears` | Create a gear item. | token |
| POST | `/activities/upload` | Upload an activity file (GPX, FIT, TCX, GZ) for import. | token |
| GET | `/activities` | List the user's activities. | token |

## Data schema

Main tables (the api creates and migrates them with Alembic on start; you never run SQL by hand):

```
users ──< activities ──< activity_laps
  │           └──< activities_streams
  ├──< gear
  ├──< health_weight, health_steps
  ├──< followers
  └──< notifications
```

| Table | Holds |
|-------|-------|
| `users` | Accounts. |
| `activities` | Logged activities: type, distance, duration, source file. |
| `activity_laps` | Laps of an activity. |
| `activities_streams` | Time-series data (heart rate, speed, …) of an activity. |
| `gear` | Bikes, shoes and other equipment, linked to activities. |
| `health_weight`, `health_steps` | Health metrics tracked per user. |
| `followers` | Who follows whom. |
| `notifications` | In-app notifications. |
| `server_settings` | Server-wide configuration, set by an administrator. |

## It works when

Through the Gateway, in a browser:

1. Complete onboarding with the setup token from the API log, then log in. With multiple API replicas, configure a shared state provider (for example via `REDIS_URL`) before onboarding, or use Terraform to start one API replica for onboarding and scale to the required replica count before proceeding.
2. Add a gear item (e.g. a bike), then upload an activity file for it.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the gear item and the activity are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/api/v1/about` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
