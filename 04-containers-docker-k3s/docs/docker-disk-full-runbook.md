# Runbook: Docker host out of disk space

**Status: Documented.** This incident happened during the lab (Docker presentation,
"Problème de stockage"): the VM ran out of disk space, Docker could not create or start
containers and files such as `docker-compose.yml` could not be saved. The fix in the lab
was to remove unused images, stopped containers, unused volumes and networks. The exact
commands are not in the evidence; the steps below are the standard ones.

## 1. Confirm the problem

```bash
df -h /var/lib/docker /          # which file system is full
docker system df                  # space used by images, containers, volumes, build cache
docker system df -v | less        # per image / container / volume
```

## 2. Free space, from the safest step to the riskiest

```bash
docker container prune            # stopped containers
docker image prune                # dangling images (no tag)
docker builder prune              # build cache
docker image prune -a             # every image not used by a container (they can be pulled again)
docker network prune              # unused networks
```

**Volumes hold data** (for example the PostgreSQL database). Before `docker volume prune`,
list them and check that none is needed:

```bash
docker volume ls -f dangling=true
docker volume prune               # only after checking the list above
```

## 3. Check and restart

```bash
df -h /var/lib/docker
docker compose up -d
docker compose ps
```

## 4. Prevent it

- Limit container logs in `/etc/docker/daemon.json`, then restart Docker:
  `{ "log-driver": "json-file", "log-opts": { "max-size": "10m", "max-file": "3" } }`
- Give the VM a larger disk, or put `/var/lib/docker` on its own disk.
- Run `docker system df` in monitoring, and alert above 80 % disk use.
