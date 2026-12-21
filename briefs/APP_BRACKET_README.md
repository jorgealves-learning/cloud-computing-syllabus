# App brief: Bracket

## Goal

Bracket is a self-hosted tournament manager: users sign up, create clubs and tournaments, add players and teams, and schedule matches. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/evroon/bracket |
| Version | tag `v3.0.0-rc1`, commit `1522734d2c71e1ed0f41c71c55b1d6b5a4a3662d` |
| Licence | AGPL-3.0 (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests.

## Components

```
browser ──> frontend ──(VITE_API_BASE_URL)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `backend/` | FastAPI (Python), served with gunicorn and a uvicorn worker | REST API. Creates and migrates its tables on start. |
| frontend | `frontend/` | React 19, Vite, pnpm | Single-page app: static files served by any web server, calls the API from the browser. |
| db | none | official `postgres` image | Stores clubs, tournaments, players, teams and matches. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 8400 | `PG_DSN`, `JWT_SECRET`, `CORS_ORIGINS`, `ALLOW_USER_REGISTRATION`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `API_PREFIX`, `SERVE_FRONTEND`, `ENVIRONMENT`, `SENTRY_DSN` |
| frontend | the port of the web server you choose | the API URL, from `VITE_API_BASE_URL`, read at build time by Vite and baked into the static bundle |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream's top-level `Dockerfile` builds a **single** image: it builds the frontend first and copies its static files into the Python image, enabled by `SERVE_FRONTEND`. You need two images, and you write both Dockerfiles yourself.
- When `SERVE_FRONTEND` is true, the api asserts that `API_PREFIX` starts with `/` at startup, and fails if it does not.
- `API_PREFIX` defaults to an empty string: every route, including the health check, sits at the root path with no prefix.
- The frontend reads the API URL from `VITE_API_BASE_URL` at build time: it is fixed in the JavaScript bundle and cannot be changed once the image is built.
- The API connects to PostgreSQL before it serves requests. Set `PG_DSN` to your PostgreSQL service's connection string; the default points at `localhost`.
- Set `ENVIRONMENT=PRODUCTION` and supply a private `JWT_SECRET` in both workspaces. The default `DEVELOPMENT` mode supplies a bundled signing secret and built-in admin credentials; do not use those defaults for the deployment.
- `CORS_ORIGINS` defaults to `*`, open to every origin. The api only logs a warning about it when `ENVIRONMENT` is `PRODUCTION`.
- Migrations run with Alembic inside the api process on every start, when `AUTO_RUN_MIGRATIONS` is true (the default), including on every replica that starts.
- If `ADMIN_EMAIL` and `ADMIN_PASSWORD` are both set, the api creates one admin account automatically the first time it finds an empty database. If either is unset, there is no built-in account.
- `/app/static`, inside the api container, holds uploaded tournament and team logos. It is optional state.
- The api image is `python:3.14-alpine3.22` with `uv sync --locked`: the install needs `uv.lock` to match `pyproject.toml` exactly.
- The frontend build uses `corepack` to get the exact `pnpm` version pinned in `package.json`.

## Endpoints

Base path is empty by default (`API_PREFIX`). The api serves its OpenAPI/Swagger document at `/docs`.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/ping` | Returns `"ping"`. Good first check that the api is up. | no |
| POST | `/users/register` | Create a user, returns a token. | no |
| POST | `/token` | Log in with email and password, returns a token. | no |
| GET | `/clubs` | Clubs of the user. | token |
| POST | `/clubs` | Create a club. | token |
| POST | `/tournaments` | Create a tournament in a club. | token |
| POST | `/tournaments/{tournament_id}/players` | Add a player to a tournament. | token |
| GET | `/tournaments/{tournament_id}/players` | Players of a tournament. | token |

## Data schema

Main tables (the api creates and migrates them on start; you never run SQL by hand):

```
users ──< users_x_clubs >── clubs ──< tournaments ──< stages ──< stage_items ──< rounds ──< matches
                                            ├──< teams >──< players    (via players_x_teams)
                                            ├──< courts
                                            └──< rankings
```

| Table | Holds |
|-------|-------|
| `users` | Accounts. |
| `clubs`, `users_x_clubs` | Clubs and the users who own or collaborate on them. |
| `tournaments` | Tournaments, each owned by a club. |
| `stages`, `stage_items` | Stages of a tournament and their items (single elimination, Swiss, round robin). |
| `stage_item_inputs` | Where each stage item's entrants come from. |
| `rounds`, `matches` | Rounds of a stage item and the matches they contain. |
| `teams`, `players`, `players_x_teams` | Teams and players of a tournament, and which players are on which team. |
| `courts` | Courts available for scheduling matches. |
| `rankings` | Rankings computed for a tournament. |

## It works when

Through the Gateway, in a browser:

1. Register a user and log in.
2. Create a club, a tournament in that club, and a player in the tournament.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the club, the tournament and the player are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/ping` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
