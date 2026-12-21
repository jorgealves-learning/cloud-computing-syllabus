# App brief: OpenSign

## Goal

OpenSign is a self-hosted document e-signing app, like DocuSign. A user signs up, uploads a document, places signature fields on it, and sends it to be signed. Signed documents and their audit trail are kept in the database. Your job is to run it from source on Kubernetes, created and deployed with Terraform, so a user can do exactly that through the Gateway.

## Upstream

| | |
|---|---|
| Repository | https://github.com/OpenSignLabs/OpenSign |
| Version | tag `v3.3.2`, commit `dd4c8562cc6c3675e617f086b33d483fc6a379dc` |
| Licence | AGPL-3.0 (keep `LICENSE` in `src/`). The `LICENSE` file states that the `apps/OpenSignServer/cloud/customRoute` directory is licensed separately from the rest of the repository. |

Copy the repository at this commit into `src/` (see [PROJECT.md](../PROJECT.md)). There is a single repository: the api lives under `src/apps/OpenSignServer` and the frontend under `src/apps/OpenSign`. Do not use the upstream images, compose files, charts or manifests. There is no Helm chart in this repository.

## Components

```
browser ──> frontend ──(/app)──> api ──> db
```

| Component | Source in the repo | Built with | Role |
|-----------|--------------------|------------|------|
| api | `apps/OpenSignServer` | Node.js, Express, Parse Server | REST and cloud-function API under the mount path set by `PARSE_MOUNT`. Creates its collections and runs its migrations on start. |
| frontend | `apps/OpenSign` | React, Vite, served after build by a small Node static server (`server.cjs`) | Single-page app: lets a user sign up, upload documents, place fields and send them for signing. |
| db | none | official `mongo` image | Stores users, documents, templates and signatures. |

## Configuration

| Component | Listens on | Reads |
|-----------|-----------|-------|
| api | 8080 | `MONGODB_URI`, `MASTER_KEY`, `APP_ID`, `appName`, `PARSE_MOUNT`, `SERVER_URL`, `PUBLIC_URL`, `USE_LOCAL`, `DO_SPACE`, `DO_ENDPOINT`, `DO_BASEURL`, `DO_ACCESS_KEY_ID`, `DO_SECRET_ACCESS_KEY`, `DO_REGION`, `PFX_BASE64`, `PASS_PHRASE`, `SMTP_ENABLE`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASS`, `MAILGUN_API_KEY`, `MAILGUN_DOMAIN`, `MAILGUN_SENDER` |
| frontend | 3000 | `REACT_APP_APPID`, baked in at build time by Vite's `define`; `REACT_APP_SERVERURL`, written at runtime into `build/env.js` by `entrypoint.sh` and read by the browser from `window.RUNTIME_ENV` |
| db | 27017 | the standard variables of the official `mongo` image |

Which of these are secrets and which are configuration is for you to decide, and to justify in Design decisions.

## Watch out

Things you must deal with. How is up to you.

- `MONGODB_URI` defaults to `mongodb://localhost:27017/dev`. If you do not change it, the api starts and nothing reaches your MongoDB Pod.
- `USE_LOCAL` defaults to `false`, which makes the api build an S3 file adapter from the `DO_*` variables. Document files are stored through that adapter unless this is changed.
- `REACT_APP_APPID` is replaced in the frontend bundle at build time (`vite.config` turns `process.env.REACT_APP_APPID` into a literal). It cannot be changed after the image is built, and it must match the api's `APP_ID`.
- `REACT_APP_SERVERURL` works differently from `REACT_APP_APPID`: it is read from `window.RUNTIME_ENV`, filled in by `entrypoint.sh` from the environment each time the frontend container starts, not at build time.
- Keep the internal Parse mount at `/app` and the API listening on port `8080`: the pinned code uses `http://localhost:8080/app` for internal calls, including signing. Route `/app` to the API through the Gateway and set `SERVER_URL` to that browser-facing API URL, including `/app`.
- `MASTER_KEY` gives full read and write access to every collection through the Parse REST API and the Parse Dashboard. It is a plain environment variable with no default.
- Signing requires `PFX_BASE64` (a base64-encoded PFX/P12 file) and `PASS_PHRASE`. Omit the upstream development private key and signing bundles in `cert/` from the public source copy. Use your own disposable test signing certificate and supply its bundle and passphrase as uncommitted secrets.
- Without SMTP or Mailgun variables set, the api still starts, but it logs a warning and documents are not e-mailed to signers.
- Local file storage writes under `/usr/src/app/files`, the api's working directory. That path needs a volume to survive a Pod restart.
- LibreOffice is installed with `apt-get` in the upstream api build, for a docx-to-pdf cloud route. It is a large package and the feature is optional.
- The frontend build script (`npm run version`) calls the public GitHub API for the latest release tag at build time.
- The api answers plain text on `GET /`, outside the `PARSE_MOUNT` path; every other route, including `/login` and `/classes/...`, is mounted under `PARSE_MOUNT`.
- Upstream's own build files are named `Dockerhubfile`, not `Dockerfile`, one per app folder.

## Endpoints

Base path `/app` (the default of `PARSE_MOUNT`). There is no Swagger or OpenAPI document; the api is the Parse Server REST API plus cloud functions defined in `cloud/main.js`.

| Method | Path | What it does | Auth |
|--------|------|--------------|------|
| GET | `/` | Plain text confirming the api is running. Good first check. | no |
| POST | `/app/functions/usersignup` | Create a user account and its tenant. | no |
| POST | `/app/login` | Log in, returns a session token. | no |
| GET | `/app/users/me` | Current user's profile. | token |
| GET | `/app/classes/contracts_Document` | List the documents of the user. | token |
| POST | `/app/classes/contracts_Document` | Create a document record (after the file is uploaded). | token |
| POST | `/app/functions/signPdf` | Apply a signature to a document. | token |
| GET | `/app/classes/contracts_Template` | List the user's reusable templates. | token |

## Data schema

Parse Server is schemaless: the api creates its collections the first time it writes to them, on start or on first use. You never run Mongo commands by hand.

```
contracts_Users ──< contracts_Document >──< contracts_Signature
       │                   │
       ├──< contracts_Contactbook   contracts_Template
       └──< contracts_Teams ──< contracts_Organizations
```

| Collection | Holds |
|------------|-------|
| `_User`, `contracts_Users` | Accounts: Parse's own user object, and the app's profile for it. |
| `contracts_Document` | Documents sent for signature, their status and signers. |
| `contracts_Template` | Reusable document templates. |
| `contracts_Signature` | Signature images and signing metadata. |
| `contracts_Contactbook` | Contacts a user can send documents to. |
| `contracts_Teams`, `contracts_Organizations` | Teams and organisations that group users. |
| `partners_Tenant` | The tenant a user belongs to. |
| `_Session` | Parse session tokens. |

## It works when

Through the Gateway, in a browser:

1. Sign up for an account and log in.
2. Upload a document, add yourself as the signer and sign it in the browser. No e-mail needs to arrive: SMTP is optional.
3. Delete the database Pod (`kubectl delete pod -n <ns> <db-pod>`); when it is back, log in again and the document is still there.

Paste the matching evidence in your README (Verify section): a `curl` request through the Gateway that returns `opensign-server is running !!!` from the API, a screenshot of step 2, and the `kubectl` commands of step 3 with their output. If the frontend serves `/` on the same hostname, expose the API's `GET /` on a separate hostname or rewrite an exact health path to `/` on the API Service.
