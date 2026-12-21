# Module project

Individual project for sessions 11 to 13. It is 40% of the module mark and is graded from 0 to 20. There is no oral defence or presentation: what you submit is what is graded.

In the exercises you deployed an application you knew from the start. In the project you get an application you have never seen, and you find out what it needs to run: its components, how they talk to each other, how they are configured, and which Kubernetes objects make them work. Then you build it, run it, and deploy it to a cluster created with Terraform.

## Goal

Take an open-source application from its source code to a Kubernetes cluster:

- build its API and its frontend into images, following the practices of sessions 01 and 02;
- run the whole application on your machine with Docker Compose;
- create a minikube cluster with Terraform, and deploy the application to it with Terraform only, in two environments, `dev` and `prod`;
- document it so that someone else can bring it up from your repository with your commands alone.

## Your application

Each student deploys a different application. The trainer draws them in class, and the result is posted as a comment on the pull request that publishes this brief.

Every application has three tiers: an API, a frontend and a database with an official image. Its brief gives the upstream repository and the commit to use, the components, the ports and environment variables, everything you must watch out for, the main endpoints, the data schema, and how to check that it works.

| Application | Brief |
|-------------|-------|
| Bracket | [briefs/APP_BRACKET_README.md](briefs/APP_BRACKET_README.md) |
| Kaneo | [briefs/APP_KANEO_README.md](briefs/APP_KANEO_README.md) |
| Mealie | [briefs/APP_MEALIE_README.md](briefs/APP_MEALIE_README.md) |
| Flagsmith | [briefs/APP_FLAGSMITH_README.md](briefs/APP_FLAGSMITH_README.md) |
| OpenSign | [briefs/APP_OPENSIGN_README.md](briefs/APP_OPENSIGN_README.md) |
| Endurain | [briefs/APP_ENDURAIN_README.md](briefs/APP_ENDURAIN_README.md) |
| GrowthBook | [briefs/APP_GROWTHBOOK_README.md](briefs/APP_GROWTHBOOK_README.md) |
| Unleash | [briefs/APP_UNLEASH_README.md](briefs/APP_UNLEASH_README.md) |

There are no swaps between students after the draw. If the trainer finds that an application cannot run as described, it is replaced by a spare application; this is announced on the pull request or on Classroom, and the deadline does not change.

## Starting point

1. Create a new **public** repository on GitHub. Do not use your fork of this repository for project.
2. Copy the upstream repository of your application, at the commit given in its brief, into `src/`. Keep its licence file. Commit it on its own, with the upstream URL and commit in the message. The brief says where the api and the frontend live inside it.

You may change the upstream code only when it is strictly needed to run it in containers (for example, to read a setting from an environment variable). Each change goes in its own commit and is explained in the Design decisions section of your README.

You may read the upstream Dockerfiles and compose files to understand the application. You may not use the upstream images, compose files, Helm charts or Kubernetes manifests.

## Repository layout

```
README.md
.env.example
compose.yaml
trivy-api.txt
trivy-frontend.txt
src/                upstream code, copied at the pinned commit; build context for both images
                    with a shared .dockerignore at the context root
api/                Dockerfile
frontend/           Dockerfile
scripts/            load-image.sh, and any other script you need
infra/cluster/      Terraform: the minikube cluster
infra/platform/     Terraform: namespace, Gateway, images and the application,
                    with a committed .example of every .tfvars file that holds secrets
chart/              optional: your own Helm chart of the application
```

## Tasks

### 1. Images

Write `api/Dockerfile` and `frontend/Dockerfile`, with `src/` as the build context, and apply the practices of sessions 01 and 02:

- multi-stage build, with only what the application needs to run in the final stage;
- dependencies installed before the code is copied;
- a small base image with a fixed tag;
- a non-root user given by its numeric UID in `USER`;
- a `.dockerignore` that leaves out at least `.git`, `.env`, `*.pem`, `*.key` and the dependency and build folders; no secrets in any layer.

Scan both final images with `trivy image` and save the reports as `trivy-api.txt` and `trivy-frontend.txt`, with the Trivy version and the date in the README. The report is required; the number of vulnerabilities it shows is not graded.

### 2. Compose

Write `compose.yaml` that runs the three tiers on your machine: the API and the frontend built from your Dockerfiles, and the database from its official image with a volume. Use health checks and start dependencies only when they are healthy. Read credentials from `.env`; commit `.env.example` only.

This is your reference: it shows you understood the application before you move to Kubernetes.

### 3. The cluster

In `infra/cluster/`, create a `minikube_cluster` with the docker driver, the Calico CNI (so NetworkPolicies are enforced) and the addon `storage-provisioner-rancher`, with `default-storageclass` off, as in exercise 08. The cluster name uses `terraform.workspace`. Nodes, CPUs and memory are variables. Expose the connection details as outputs, the certificates and key marked `sensitive`.

The cluster may run inside or outside the module's dev container. Either way, it is created by Terraform.

### 4. The platform and the application

In `infra/platform/`, read the cluster with `terraform_remote_state` and `workspace = terraform.workspace`, as in session 10, and create:

- the application namespace;
- Envoy Gateway as a `helm_release` with a fixed chart version, in `envoy-gateway-system`;
- the images: built by Terraform with the `kreuzwerker/docker` provider (`docker_image` with a `build` block), and loaded into minikube by a `null_resource` that runs `scripts/load-image.sh <profile> <image>` (`minikube image load`), with `triggers` on the image ID. Use a new image tag when the build inputs change and reference that tag in the Pod template so Kubernetes rolls out the new image. The application resources depend on the image load;
- the application, either with `kubernetes_*` resources of the kubernetes provider, or with a `helm_release` of your own chart in `chart/`.

The application must have at least:

- Deployments for the API and the frontend;
- a **StatefulSet** for the database, with a headless Service and `volumeClaimTemplates`. StatefulSets were not covered in sessions 01 to 10: session 11 demonstrates them, and the official documentation is at https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/;
- Services;
- a ConfigMap for configuration and a Secret for credentials;
- readiness and liveness probes;
- requests and limits;
- a securityContext with `runAsNonRoot: true` and `allowPrivilegeEscalation: false` on the API and the frontend;
- a GatewayClass, a Gateway and HTTPRoutes that expose the application over plain HTTP (no TLS);
- NetworkPolicies that deny all incoming traffic in the namespace and allow only the paths the application needs.

The application is deployed with `terraform apply` only. Running `kubectl apply` (or `helm install`) by hand as a deploy step is penalised.

### 5. Two environments

Use two workspaces, `dev` and `prod`, with `dev.tfvars` and `prod.tfvars` for the non-secret values; these two files are committed. They run one at a time: two clusters do not fit on a laptop. In `prod`, the API and the frontend have at least 2 replicas and higher requests and limits than in `dev`. Any other difference is your choice, explained in Design decisions.

For each environment in turn: run `terraform apply` in `cluster/`, then deploy `platform/` with Terraform. If your platform uses resources that need the Gateway API definitions at plan time, use an initial Terraform apply to install Envoy Gateway and those definitions before planning and applying the remaining resources. Document the commands for both environments, check that the application works, then run `terraform destroy` in `platform/` before `cluster/`.

### Terraform rules

- Nothing is hard-coded: values that change between environments or installations are variables, with `description` and `type`.
- Every password or secret variable is `sensitive = true` and has no default. Its values go in separate, uncommitted `.tfvars` files (one per workspace); commit a `.example` of each.
- Fixed versions of Terraform, providers and charts. Commit `.terraform.lock.hcl`. Never commit state.
- `terraform fmt -check` and `terraform validate` pass in both configurations.

### Watch out

Things most applications meet. How you deal with them is up to you. Your application's brief lists its own.

- Gateway API objects (GatewayClass, Gateway, HTTPRoute) are custom resources: their definitions only exist after Envoy Gateway is installed, and Terraform plans before it applies.
- An image in your machine's Docker is not in the minikube nodes. The image name and tag in your Pods, and their `imagePullPolicy`, must match what was loaded.
- The PVCs of the database stay `Pending` if the cluster has no default StorageClass, or more than one.
- NetworkPolicies also apply to the traffic from Envoy Gateway, which lives in another namespace, and to DNS.
- The frontend runs in the browser: the address it uses to reach the API is the one the browser sees through the Gateway, not a cluster address.
- A Pod that is Ready before its dependency is ready, or a liveness probe that fails while the application is still starting, gives restarts that look like application bugs.
- Where the application has database migrations, they must have run before the API serves requests, once, even when the API has 2 replicas.
- Files the API writes to its own disk (uploads, generated secrets) are not shared between replicas, and a `ReadWriteOnce` volume is mounted by Pods on one node only. In `prod` the API has at least 2 replicas.
- `destroy` in the wrong order leaves the namespace in `Terminating` or a cluster Terraform no longer knows about.

## README

Your `README.md` is the entry point, and the trainer brings your project up with its commands alone. It has these sections:

1. **Application**: what it is, a diagram of its components with ports and dependencies, and the upstream URL and commit.
2. **Prerequisites**: the tools and their versions.
3. **Build**: the commands to build the images, and the Trivy version and date.
4. **Run locally**: the Compose commands.
5. **Deploy**: the exact commands, in order, for `dev` and for `prod`, including how to create the uncommitted `.env` and `.tfvars` files from their `.example`.
6. **Verify**: the "It works when" check of your application's brief, in each environment, with its evidence. The health path in the brief is the API's own path: if your HTTPRoute exposes the API under a prefix, use it.
7. **Clean up**: the commands, in order.
8. **Design decisions**: why each Kubernetes object and setting (probes, limits, NetworkPolicies, StatefulSet, what is a Secret and what is configuration), the differences between `dev` and `prod`, and every change to the upstream code.
9. **AI usage**: which tool you used, for what, and what you changed in what it gave you. AI is allowed; you are responsible for everything you submit.

Paste command output as text in fenced code blocks (`kubectl get all -n <namespace>`, requests through the Gateway, the database Pod deleted and the data still there). Use screenshots only for the application's pages.

## Commits

Commit as you go, at least once per stage: images, Compose, cluster, deployment. A history with a single "final" commit is penalised. Never commit `.env`, `.tfvars` files with secret values, Terraform state, private keys or kubeconfig files.

## Submission

By the deadline on Classroom, both:

1. create a tag (for example `v1.0`) in your repository, on a commit made before the deadline;
2. submit the repository URL and the tag name on Classroom.

If either is missing or late, the project is graded 0. The trainer grades the content of the tag.

## Marking

The trainer clones your tag and follows your README.

| Criterion | Points | What is checked |
|-----------|--------|-----------------|
| Images | 3 | Dockerfiles with the practices of task 1; Trivy reports of both images |
| Compose | 2 | The three tiers run locally, with health checks and dependencies |
| Kubernetes | 5 | Every object of task 4, correctly configured |
| Terraform | 5 | cluster and platform, remote state, `dev` and `prod`, images built and loaded, variables, Terraform rules |
| Works | 2 | The "It works when" check of your brief passes in `dev` and `prod` with your commands |
| Documentation | 3 | The nine README sections, the quality of Design decisions, the evidence |

**Bonus.** The application deployed with your own Helm chart through `helm_release`: +1, up to 20.

**Cap.** If the project does not come up with the commands in your README, the maximum is 10: the other criteria are graded by reading the code, and Works is 0.

**Penalties**, off the total:

| Situation | Penalty |
|-----------|---------|
| `kubectl apply` or `helm install` by hand as a deploy step | −2 |
| Real secrets committed | −2 |
| A single "final" commit | −2 |
| Upstream code changed without its own commit or explanation | −1 each, up to −2 |
| No AI usage section | −1 |
| Upstream images, compose files, charts or manifests used | the matching criterion is 0 |
