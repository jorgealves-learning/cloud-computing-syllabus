# App brief: Kaneo

## Goal

Kaneo is a self-hosted project management tool: users sign up, create workspaces and projects, add tasks, and move them across kanban columns. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/usekaneo/kaneo |
| Version | tag `v2.53.0`, commit `784f16fa3cf7535efecbfe4ed31d44e2f1a327f3` |
| Licence | MIT (keep `LICENSE` in `src/`) |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). Do not use the upstream images, compose files, charts or manifests. Upstream keeps its own Helm chart at `charts/kaneo`; it is forbidden, same as its Dockerfiles and compose files.

## Components

```
browser ──> frontend ──(/api)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `apps/api/` (pnpm workspace, needs several `packages/*`) | Hono on Node | REST API under `/api`. Creates and migrates its tables on start. |
| frontend | `apps/web/` | React, Vite, pnpm | Single-page app, served by a web server, calls the API from the browser. |
| db | none | official `postgres` image | Stores users, workspaces, projects, tasks and more. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 1337 | `DATABASE_URL` (or `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`), `AUTH_SECRET`, `KANEO_CLIENT_URL`, `KANEO_API_URL`, `CORS_ORIGINS` |
| frontend | 5173 | the API URL, from `KANEO_API_URL` read at container start by `env.sh`, which rewrites it into the built static files. At build time it falls back to `VITE_API_URL` |
| db | 5432 | the standard variables of the official `postgres` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- Upstream is a pnpm workspace: `apps/api` and `apps/web` both depend on packages under `packages/*` (`email`, `permissions`, `importers`, `mcp`, `editor`, `typescript-config`). Each image build needs to see the packages its app imports.
- Upstream also ships `Dockerfile.kaneo`, an all-in-one image that bundles both parts, and a `compose.yml` that uses it.
- The api needs `AUTH_SECRET` to start: without it, or with fewer than 32 characters, it refuses to start.
- `KANEO_API_URL` and `KANEO_CLIENT_URL` have defaults (`http://localhost:1337` and `http://localhost:5173`): if left unset, the api logs its address as localhost and the OpenAPI document advertises `https://cloud.kaneo.app` as its server.
- Set `KANEO_CLIENT_URL` to the exact browser origin in both workspaces, and use `CORS_ORIGINS` if you need an explicit allow-list. With neither set, the API refuses cross-origin requests only when `NODE_ENV=production`; otherwise it reflects the request origin with credentials.
- The frontend's env substitution runs over every built `.js` file at container start, scanning for placeholders: a read-only filesystem on that layer breaks it.
- The frontend's nginx config writes to `/var/lib/kaneo` (assets, nginx temp dirs) rather than the default nginx paths.
- The database connection falls back to `POSTGRES_HOST=postgres`, `POSTGRES_DB=kaneo`, `POSTGRES_USER=kaneo` and port 5432 if `DATABASE_URL` is not set, but `POSTGRES_PASSWORD` is still required to build it.
- The api image's healthcheck targets `http://127.0.0.1:1337/api/health` with `wget`; your readiness and liveness probes do not have to use the same mechanism.
- Several optional features exist in the api source: GitHub, GitLab, Gitea, Slack, Discord, Mattermost and Telegram integrations, webhooks, a calendar feed, billing and an MCP server. None of them are required for the app to run.

## Endpoints

Base path `/api`. The api serves its OpenAPI document at `/api/openapi`.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/api/health` | Returns `{"status":"ok"}`. Good first check that the api is up. | no |
| POST | `/api/auth/sign-up/email` | Create a user. | no |
| POST | `/api/auth/sign-in/email` | Log in, returns a session. | no |
| GET | `/api/workspace` | Workspaces of the user. | session |
| GET | `/api/project?workspaceId={id}` | Projects of a workspace. | session |
| POST | `/api/project` | Create a project in a workspace. | session |
| POST | `/api/task/{projectId}` | Create a task in a project. | session |
| GET | `/api/task/tasks/{projectId}` | Tasks of a project. | session |

## Data schema

Main tables (the api creates them on start; you never run SQL by hand):

```
user ──< workspace_user >── workspace ──< project ──< task >──< label      (via label-task tables)
                                              │            └──< comment
                                              └──< column                   (kanban columns)
                                                            └──< time_entry
```

| Table | Holds |
|-------|-------|
| `user` | Accounts. |
| `workspace`, `workspace_user` | Workspaces and their members. |
| `project` | Projects, scoped to a workspace. |
| `column` | Kanban columns of a project. |
| `task` | Tasks of a project: title, status, column, assignee. |
| `label` | Labels attached to tasks. |
| `comment` | Comments on tasks. |
| `time_entry` | Time logged against a task. |

## It works when

Through the Gateway, in a browser:

1. Sign up a user and log in.
2. Create a workspace, a project in it, and a task in that project.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the workspace, the project and the task are still there.

Paste the matching evidence in your README (Verify section): `curl` of `/api/health` through the Gateway, a screenshot of step 2, and the `kubectl` commands of step 3 with their output.
