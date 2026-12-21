# App brief: Mealie

## Goal

Mealie is a self-hosted recipe manager: users sign up, create a recipe with its ingredients and steps, and organize recipes with tags and categories. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/mealie-recipes/mealie |
| Version | tag `v3.33.0`, commit `43922816a2b8a06c232a7c290e3f9bf58caa831b` |
| Licence | AGPL-3.0 (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests. There is no Helm chart in this repository.

## Components

```
browser ──> frontend ──(/api)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `mealie/` (repository root, `pyproject.toml`) | Python, FastAPI | REST API under `/api`. Creates and migrates its tables on start. |
| frontend | `frontend/` | Nuxt (Vue), pnpm | Single-page app, generated as static files, calls the API from the browser. |
| db | none | official `postgres` image | Stores users, households, recipes and shopping lists. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 9000 (`API_PORT`) | `DB_ENGINE`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_SERVER`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_URL_OVERRIDE`, `BASE_URL`, `ALLOW_SIGNUP`, `SECRET`, `SESSION_SECRET`, `TOKEN_TIME` |
| frontend | the port of the web server you choose | no env var for the API URL: the built app calls relative `/api/...` paths from the browser, so frontend and api must answer on the same origin the browser sees |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream builds a **single** image: the frontend is generated as static files and copied into the Python package (`docker/Dockerfile`, stage `frontend-builder` then `COPY --from=frontend-builder … ./mealie/frontend`). You need two images.
- In that single image the frontend calls relative `/api/...` paths from the browser (`frontend/app/plugins/axios.ts`, `baseURL: "/"`). There is no build-time or runtime API URL variable to set for the generated frontend: same-origin is assumed.
- The database engine defaults to **sqlite** (`DB_ENGINE`). If you do not change it, the app runs and nothing reaches PostgreSQL.
- `SECRET` and `SESSION_SECRET` have no default value in the settings model; if unset, the application derives and persists one into a file under the data directory on first start, which is a different value per Pod unless that directory is shared.
- Signup is closed by default (`ALLOW_SIGNUP` defaults to `false`).
- `BASE_URL` defaults to `http://localhost:8080`, and some behaviour checks whether it is still at that default.
- CORS middleware is only added to the API when `PRODUCTION` is not set (`mealie/app.py`). The upstream Docker image sets `PRODUCTION=true`, so the shipped API runs with no CORS middleware at all, whatever origin calls it.
- `/app/data` holds recipe images and other uploaded files, and needs its own volume; it also doubles as where the auto-generated secret file is written.
- The FastAPI lifespan invokes `mealie.db.init_db` on startup, but the same initializer can run separately as `python -m mealie.db.init_db`. Run it once before starting multiple API replicas; the startup hooks then see the migrated schema and skip the Alembic upgrade.
- The official `postgres` image needs `pg_trgm`, which `init_db.py` creates itself on a Postgres connection, so it must be allowed to run `CREATE EXTENSION`.
- The production Dockerfile builds the frontend with Node/pnpm and the backend with `uv`/pip in separate stages, and installs OS packages for `ffmpeg`, LDAP and other optional features; a minimal backend build looks different from upstream's.
- The container listens on a dual-stack socket by default (`mealie/main.py`); `API_HOST` binds a single address if you need one.
- Upstream's `docker/docker-compose.yml` ships a dev `DB_ENGINE: sqlite` example with a plain volume, not a pattern to copy directly for your Compose file.

## Endpoints

Base path `/api`. There is no separate OpenAPI/Swagger route prefix: the interactive docs are served at `/docs` (`API_DOCS`, `DOCS_URL`).

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/api/app/about` | Version and app info. Good first check that the api is up. | no |
| POST | `/api/users/register` | Create a user. | no |
| POST | `/api/auth/token` | Returns a token. | no |
| GET | `/api/recipes` | Recipes of the user's household. | token |
| POST | `/api/recipes` | Create a recipe (by name). | token |
| GET | `/api/recipes/{slug}` | Get one recipe. | token |
| GET | `/api/households/self` | The logged-in user's household. | token |
| GET | `/api/users/self` | The logged-in user. | token |

## Data schema

Main tables (the api creates and migrates them on start; you never run SQL by hand):

```
users ──< groups ──< households ──< recipes ──< recipes_ingredients
                                        │             │
                                        ├──< recipe_instructions
                                        ├──< categories, tags (via join tables)
                                        └──< recipe_comments
households ──< shopping_lists ──< shopping_list_items
```

| Table | Holds |
|-------|-------|
| `users` | Accounts. |
| `groups` | A group of households that can share data. |
| `households` | A household inside a group, owns recipes and shopping lists. |
| `recipes` | Recipes: name, slug, description. |
| `recipes_ingredients` | Ingredients of a recipe. |
| `recipe_instructions` | Steps of a recipe. |
| `categories`, `tags` | Labels attached to recipes. |
| `shopping_lists`, `shopping_list_items` | Shopping lists and their items. |

## It works when

Through the Gateway, in a browser:

1. Register a user and log in.
2. Create two recipes, each with at least one ingredient and one instruction step.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and both recipes are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/api/app/about` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
