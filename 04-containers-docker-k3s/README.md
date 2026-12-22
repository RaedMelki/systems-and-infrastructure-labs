# Containers: Docker and K3s

Docker basics with Tomcat, a three-tier user-registration app (nginx web tier, Python
API, PostgreSQL) built from source and run with Docker Compose, and a 3-node K3s cluster
running an nginx Deployment behind a NodePort Service.

| | |
|---|---|
| **Source labs** | "Mise en place de Docker et Tomcat" report; Docker presentation (Dockerfiles, Docker Compose, Docker Hub push, disk-full incident); "Fonctionnement du cluster K3s" report (K3s v1.34.4+k3s1, Ubuntu 24.04.3, 1 server + 2 agents) |
| **What is original** | `docker/original/tomcat-lab-commands.sh` (**transcribed** from the report) |
| **What was replaced** | In the lab, the Compose stack ran an Angular frontend and a Spring Boot backend that I had built and pushed to Docker Hub (Feb 2026). The backend image had a database password built into it, so both images were **retired** from this project in Dec 2026 (see [Security notes](#security-notes)). The demo now builds its own images from `app/`, with no credential inside and nothing pushed to a registry |
| **What is reconstructed** | `docker/tomcat-lab.sh`, the K3s manifests and scripts: the files used in the lab are not in the evidence, so these were rewritten in Dec 2026 to match the names, ports and versions in the screenshots |
| **What is new** | `app/` (registration API and web tier) and `docker/compose/docker-compose.yml`, written in Dec 2026 to replace the retired images while keeping the lab's three-tier design |
| **Tested** | Yes: K3s live tests on 21 Dec 2026 on a 3-node K3s v1.34.4+k3s1 cluster; Docker and Compose live tests on 22 Dec 2026, also run in CI on every push (see [Test results](#test-results)) |

## Architecture

```mermaid
flowchart LR
    subgraph k3s["K3s cluster v1.34.4+k3s1"]
        srv["k3s-server<br/>control plane"]
        a1["k3s-agent-1"]
        a2["k3s-agent-2"]
        svc{{"nginx-service<br/>NodePort 30080"}}
        p1(["nginx pod"])
        p2(["nginx pod"])
        svc --> p1
        svc --> p2
    end
    user(("Browser")) -- "http://any-node:30080" --> svc
    srv -. "schedules" .-> a1
    srv -. "schedules" .-> a2

    subgraph compose["Docker Compose: user-registration (images built from app/)"]
        web["web: nginx<br/>static page + /api/ proxy<br/>127.0.0.1:8080"]
        api["api: Python<br/>:8080, not published<br/>read-only, non-root"]
        db[("postgres 16<br/>volume pgdata")]
        web -- "/api/" --> api
        api -- "SQL" --> db
    end
    user -- "http://127.0.0.1:8080" --> web
```

## What the lab showed (evidence)

| Step in the report | Screenshot |
|---|---|
| `kubectl get nodes -o wide`: 3 nodes Ready, v1.34.4+k3s1, Ubuntu 24.04.3 | [01](evidence/01-k3s-nodes.png) |
| `kubectl get pods -A` and `get svc -A`: 2 nginx pods Running, `nginx-service` NodePort 80:30080 | [02](evidence/02-k3s-pods-services.png) |
| `get componentstatuses` Healthy; `get deployments -A` | [03](evidence/03-k3s-components-deployments.png) |
| The lab's registration app open in a browser (retired version) | [04](evidence/04-app-in-browser.png) |
| Docker Hub: the two images pushed in the lab (retired, not used here) | [05](evidence/05-docker-hub-repositories.png) |

Screenshots are sanitized copies: IP addresses outside 192.168.56.0/24 and host names are masked.

**Note on screenshot 03:** it shows `nginx-deployment` at **0/2 ready**, while screenshot
02, taken in the same session, shows both nginx pods `1/1 Running` and system pods that
had restarted 60 seconds earlier. The cluster had probably just restarted and the pods
were not ready yet when the deployment was listed. The lab does not show a later 2/2
reading, so the README does not claim one for the lab; 2/2 is shown below for the
reconstructed manifest on the test cluster.

## Files

| File | Status | Purpose |
|---|---|---|
| `docker/original/tomcat-lab-commands.sh` | Transcribed | The Docker and Tomcat commands from the report |
| `docker/tomcat-lab.sh` | Reconstructed | Same steps without the interactive shell; pinned image; waits for HTTP 200; cleans up |
| `docker/compose/docker-compose.yml` | New | The lab's 3 tiers, built from `app/`: only the web tier is published (localhost), the API and database sit on an internal network, password from a secret file |
| `docker/compose/init-secrets.sh` | New | Creates a random database password in a git-ignored file |
| `app/api/` | New | Registration API: Python standard library + psycopg 3.3.10; reads the password from a file; stores only name and e-mail; non-root user, health check |
| `app/web/` | New | nginx 1.27: static page, `/api/` reverse proxy, security headers, no inline script |
| `k3s/manifests/nginx-deployment.yaml` | Reconstructed | `nginx-deployment`, 2 replicas, probes, limits, spread over nodes, restricted privileges |
| `k3s/manifests/nginx-service.yaml` | Reconstructed | `nginx-service`, NodePort 80:30080, as in the lab |
| `k3s/scripts/install-server.sh`, `install-agent.sh` | Reconstructed | K3s install pinned to v1.34.4+k3s1; agent token read from a file |
| `k3s/scripts/verify.sh` | New | The lab's `kubectl get` commands, then pass/fail checks |
| `docs/docker-disk-full-runbook.md` | Documented | The disk-full incident from the lab and how to fix and prevent it |
| `tests/run.sh` | New | Static checks and live tests; output in `tests/results/` |

## Run it

### K3s

```bash
# On the server VM
sudo ./k3s/scripts/install-server.sh
sudo cat /var/lib/rancher/k3s/server/node-token     # copy to each agent as a root-only file

# On each agent VM
sudo SERVER_URL=https://<server-ip>:6443 TOKEN_FILE=/root/k3s-token ./k3s/scripts/install-agent.sh

# On the server
sudo kubectl apply -f k3s/manifests/
KUBECTL="sudo kubectl" ./k3s/scripts/verify.sh
```

### Docker

```bash
./docker/tomcat-lab.sh                      # Tomcat on http://127.0.0.1:3355, then removed
cd docker/compose && ./init-secrets.sh && docker compose up -d --build --wait
# open http://127.0.0.1:8080
docker compose down                         # add -v to delete the database volume
```

### Expected results

- `verify.sh`: every line `PASS`: 3 nodes Ready, 2/2 replicas, 2 endpoints, pods on 2 nodes, HTTP 200 on port 30080 of every node.
- `tomcat-lab.sh`: `OK: http://127.0.0.1:3355/ returned 200 <title>Apache Tomcat/10.1...`
- Compose: `GET http://127.0.0.1:8080/api/health` returns `{"status": "ok", "database": "ok"}` and the page opens on the same port.

## Test results

K3s: run on 21 Dec 2026 with `PATH=/opt/bin:$PATH K3S=1 KUBECTL="docker exec -i k3s-server kubectl" ./tests/run.sh`.
Docker and Compose: run on 22 Dec 2026 with `DOCKER=1 ./tests/run.sh` (Docker 29.9), and
by the CI workflow on every push. Full output: [`tests/results/`](tests/results/).

**Test environment.** The K3s cluster was 3 containers from the official
`rancher/k3s:v1.34.4-k3s1` image (1 server, 2 agents), not 3 VMs. Traefik, ServiceLB,
local-storage and metrics-server were disabled, and containerd was set to
`restrict_oom_score_adj` because the test sandbox does not allow lowering OOM scores.
Images were preloaded as an air-gap archive. The install scripts in `k3s/scripts/` were
therefore not used to build the test cluster.

| Check | Result |
|---|---|
| yamllint (manifests, compose file) | PASS |
| kubeconform, strict, Kubernetes 1.34.0 schemas | PASS: 2 resources valid, 0 invalid |
| shellcheck (all scripts) | PASS |
| `docker compose config` | PASS |
| `kubectl apply` + rollout | PASS |
| `verify.sh`: 3/3 nodes Ready, 2/2 replicas, 2 endpoints, pods on 2 nodes, HTTP 200 on NodePort 30080 of all 3 nodes | PASS |
| Self-heal: delete one nginx pod → replaced, 2 Running | PASS |
| Drain one agent → 2/2 still available, no pod left on it, HTTP 200 on all nodes; then uncordon | PASS |
| `tomcat-lab.sh` (tomcat:10.1-jre17): HTTP 200 on port 3355 | PASS |
| Compose: images built locally from `app/api` and `app/web`; all 3 services healthy | PASS |
| `GET /api/health` through the web tier: 200; web page served | PASS |
| `POST` a synthetic user: 201; same e-mail again: 409; invalid e-mail: 400 | PASS |
| `POST` with a `password` field: 400 (the app refuses to receive passwords) | PASS |
| User stored in PostgreSQL and read back; still there after the API restarts | PASS |
| API has no published port; no route out from the API (internal network) | PASS |
| API root filesystem is read-only | PASS |
| The database password is not in the API environment and not in either image (`docker save` searched) | PASS |

### Run on my laptop

Reported on 22 Dec 2026, checked by hand (no log is stored in this repository):

- the `api` and `web` images build;
- PostgreSQL, the Python API and nginx start with Docker Compose, and all three containers are healthy;
- the API reaches the database, and the web page opens in the browser;
- a synthetic user registered through the page was then found with a query in PostgreSQL.

### Not verified

- The install scripts were checked with shellcheck only; they were not run on VMs.
- The lab's own `docker-compose.yml`, Dockerfiles and nginx manifests are not in the
  evidence. The compose file, the app and the manifests here are new.
- The K3s part has not been reproduced on my laptop yet.

## Security notes

- **Why the lab images were retired.** The Spring Boot image built in the lab (Feb 2026)
  contained the application's configuration file, including a database password. That
  password was later changed, but an image that ships a credential should not be used or
  advertised, so this project no longer pulls either lab image. The replacement follows
  the lessons from that incident:
    - no credential in source, image or environment: the API reads a file path
      (`DB_PASSWORD_FILE`) that points to a Docker secret, and the test searches both
      images and the environment for the password value;
    - images are built from source in this repository and are not pushed anywhere;
    - the API stores no user passwords at all, and refuses a request that sends one
      (the old app stored and returned them in plain text);
    - the schema is created if missing and never dropped (the old image recreated its
      tables at every start).
- Only the web tier is published, on 127.0.0.1. The API and the database are on an
  internal Docker network with no route outside.
- The API runs as a non-root user, with a read-only root filesystem, all Linux
  capabilities dropped and `no-new-privileges`.
- The secret file is mode 644 inside a 700 folder: Compose (without Swarm) mounts file
  secrets with the host's permissions, and the API's user must be able to read it.

## Next steps

- Deploy the registration app on K3s (Deployment + Service + Secret + PersistentVolumeClaim).
- Scan the built images with Trivy in CI.
- Add an Ingress (Traefik is the K3s default) with TLS instead of a NodePort.
