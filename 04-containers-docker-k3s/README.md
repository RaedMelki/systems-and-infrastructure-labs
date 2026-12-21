# Containers: Docker and K3s

Docker basics with Tomcat, a three-tier user-registration app (Angular, Spring Boot,
PostgreSQL) run with Docker Compose from images pushed to Docker Hub, and a 3-node K3s
cluster running an nginx Deployment behind a NodePort Service.

| | |
|---|---|
| **Source labs** | "Mise en place de Docker et Tomcat" report; Docker presentation (Dockerfiles, Docker Compose, Docker Hub push, disk-full incident); "Fonctionnement du cluster K3s" report (K3s v1.34.4+k3s1, Ubuntu 24.04.3, 1 server + 2 agents) |
| **What is original** | `docker/original/tomcat-lab-commands.sh` (**transcribed** from the report). The app images `raedmelki/spring-backend:1.0` and `raedmelki/angular-frontend:1.1`, built and pushed in the lab (Feb 2026), are used **unchanged** from Docker Hub. The app source code is in the [DevOpsProject](https://github.com/RaedMelki/DevOpsProject) repository |
| **What is reconstructed** | `docker/tomcat-lab.sh`, `docker/compose/docker-compose.yml`, the K3s manifests and scripts: the files used in the lab are not in the evidence, so these were rewritten in Dec 2026 to match the names, ports and versions in the screenshots |
| **Tested** | Yes, on 21 Dec 2026: static checks plus live tests on a 3-node K3s v1.34.4+k3s1 cluster and on Docker (see [Test results](#test-results)) |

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

    subgraph compose["Docker Compose: user-registration"]
        fe["angular-frontend<br/>nginx :80 → host :4200"]
        be["spring-backend<br/>:8080"]
        db[("postgres 16<br/>volume pgdata")]
        fe -. "browser calls API" .-> be
        be -- "JDBC" --> db
    end
    hub[("Docker Hub<br/>raedmelki/*")] -- "docker pull" --> compose
```

## What the lab showed (evidence)

| Step in the report | Screenshot |
|---|---|
| `kubectl get nodes -o wide`: 3 nodes Ready, v1.34.4+k3s1, Ubuntu 24.04.3 | [01](evidence/01-k3s-nodes.png) |
| `kubectl get pods -A` and `get svc -A`: 2 nginx pods Running, `nginx-service` NodePort 80:30080 | [02](evidence/02-k3s-pods-services.png) |
| `get componentstatuses` Healthy; `get deployments -A` | [03](evidence/03-k3s-components-deployments.png) |
| The registration app open in a browser | [04](evidence/04-app-in-browser.png) |
| Docker Hub: `angular-frontend` and `spring-backend` repositories | [05](evidence/05-docker-hub-repositories.png) |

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
| `docker/compose/docker-compose.yml` | Reconstructed | The 3 services of the lab, using the lab's Docker Hub images; password from a secret file |
| `docker/compose/init-secrets.sh` | New | Creates a random database password in a git-ignored file |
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
cd docker/compose && ./init-secrets.sh && docker compose up -d
# open http://localhost:4200
docker compose down                         # add -v to delete the database volume
```

### Expected results

- `verify.sh`: every line `PASS`: 3 nodes Ready, 2/2 replicas, 2 endpoints, pods on 2 nodes, HTTP 200 on port 30080 of every node.
- `tomcat-lab.sh`: `OK: http://127.0.0.1:3355/ returned 200 <title>Apache Tomcat/10.1...`
- Compose: `GET http://localhost:8080/api/users` returns 200 and the frontend opens on port 4200.

## Test results

Run on 21 Dec 2026 with `PATH=/opt/bin:$PATH K3S=1 DOCKER=1 KUBECTL="docker exec -i k3s-server kubectl" ./tests/run.sh`.
Full output: [`tests/results/`](tests/results/).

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
| Compose with `raedmelki/spring-backend:1.0`, `raedmelki/angular-frontend:1.1`, `postgres:16-alpine`: Spring Boot started and connected to PostgreSQL | PASS |
| `GET /api/users` 200; `POST` a test user, read it back | PASS |
| CORS preflight from `http://localhost:4200` allowed | PASS |
| Frontend on port 4200 returns 200 | PASS |
| No variable containing "password" in the backend container environment | PASS |

### Not verified

- The install scripts were checked with shellcheck only; they were not run on VMs.
- The lab's own `docker-compose.yml`, Dockerfiles for the frontend and the nginx
  manifests are not in the evidence. The compose file and manifests here are new.
- Registration through the browser UI was not clicked through; the API was tested with `curl`.

## Security notes

- The Spring backend image on Docker Hub (`raedmelki/spring-backend:1.0`) contains
  `application.properties` with a database password inside the JAR. The compose file
  overrides it with a random password from a secret file, but **the image itself still
  holds the old value** and should be rebuilt without it and the old tag deleted.
- From reading the application code: the API stores user passwords in plain text and
  `GET /api/users` returns them. A real deployment would hash passwords (BCrypt) and never
  return them. This is a finding on the app, which is not changed in this repository.
- `spring.jpa.hibernate.ddl-auto=create` in the image recreates the tables at every start;
  the compose file sets `update` so that data survives a restart.

## Next steps

- Rebuild the backend image without the embedded password, with a non-root user and a JRE base image.
- Deploy the registration app on K3s (Deployment + Service + Secret + PersistentVolumeClaim).
- Add an Ingress (Traefik is the K3s default) with TLS instead of a NodePort.
