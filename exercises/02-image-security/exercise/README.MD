# Exercise 01: images and the Dockerfile

## Files

| File | Purpose |
|------|---------|
| `vote/Dockerfile`, `vote/.dockerignore` | vote image (single stage, dependencies before code) |
| `vote/Dockerfile.wrong-order` | used only to measure the rebuild time |
| `result/Dockerfile`, `result/.dockerignore` | result image (multi-stage, Next.js standalone) |
| `worker/Dockerfile`, `worker/.dockerignore` | worker image (multi-stage, final stage `scratch`) |

The rest of `vote/`, `result/` and `worker/` is a copy of `app/`.

## Build commands

From the repository root:

```bash
docker build -t vote:1.0 --build-arg APP_VERSION=1.0 exercises/01-dockerfile/exercise/vote
docker build -t result:1.0 exercises/01-dockerfile/exercise/result
docker build -t worker:1.0 exercises/01-dockerfile/exercise/worker
docker build -t worker:single --target build exercises/01-dockerfile/exercise/worker
```

## Measurements

| Measure | Value |
|---------|-------|
| worker image size, single stage (build with the build stage only) | 1.69GB |
| worker image size, multi-stage | 15.7MB |
| vote rebuild time after changing `vote/main.py`, code copied before the install | 8.4 s |
| vote rebuild time after changing `vote/main.py`, code copied after the install | 1.1 s |

Sizes are the `DISK USAGE` column of `docker image ls worker`. Times are the `real` value of `time docker build`.

The final worker image has no Go toolchain: it contains only the static binary. The rebuild is faster with the right order because the `pip install` layer stays in the cache when only the code changes.

## Request (task 6)

```bash
docker run --rm -d --name vote -p 5000:8080 vote:1.0
sleep 3
docker exec vote python -c "import urllib.request as u; print(u.urlopen('http://localhost:8080').read().decode())" | grep Version
docker stop vote
```

Output:

```
        <div id="hostname">Version 1.0, processed by container ID 91b7ee683bf2</div>
```

## AI usage

Used for: writing the three Dockerfiles (vote, result, worker), the `.dockerignore` files, and the commands to measure the table (image sizes and rebuild times)

# Exercise 02: image security

## Task 1: non-root user

```
$ docker run --rm vote:2.0 id
uid=1000(app) gid=1000(app) groups=1000(app)

$ docker run --rm result:2.0 id
uid=1000(node) gid=1000(node) groups=1000(node)

$ docker image inspect --format '{{.Config.User}}' worker:2.0
65532
```

## Task 2: `.env` is not in the image

`.dockerignore` of each service leaves out `.env`, `.git`, `*.pem` and `*.key`.
I created `result/.env` with a fake value and built the image.

```
<cola aqui a listagem do build-check (--target build): sem .env>
<cola aqui a listagem da imagem final: sem .env>
```

## Task 3: result, before and after

- `trivy-before.txt`: `FROM node:20` (full image).
- `trivy-after.txt`: `FROM node:22-slim`. It still had one CRITICAL (`cross-spawn` 7.0.6, inside the `npm` that ships with the base image). The final image only needs `node`, so I removed npm from it (`RUN rm -rf ... npm`). The report has no CRITICAL.

## Task 4: vote and worker

`trivy-vote.txt` and `trivy-worker.txt` have no CRITICAL.
worker uses `gcr.io/distroless/static-debian12:nonroot`.

## Task 5: scan versions

- Trivy version: <resultado de `trivy --version`>
- Date of the scans: 2026-12-18