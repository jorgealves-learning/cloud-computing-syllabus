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