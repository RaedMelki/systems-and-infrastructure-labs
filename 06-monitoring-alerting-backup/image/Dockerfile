# Small helper image for the lab: the SSH server being watched, the "attacker" that
# generates failed logins, a web site to probe, and the webhook that receives alerts.
FROM ubuntu:24.04
ARG APT_HTTPS_PROXY=""
COPY extra-ca.crt /etc/ssl/lab-extra-ca/extra-ca.crt
RUN set -eu; \
    if [ -n "$APT_HTTPS_PROXY" ]; then \
      printf 'Acquire::https::Proxy "%s";\n' "$APT_HTTPS_PROXY" > /etc/apt/apt.conf.d/90proxy; \
      sed -i 's#http://#https://#g' /etc/apt/sources.list.d/ubuntu.sources; \
    fi; \
    if [ -s /etc/ssl/lab-extra-ca/extra-ca.crt ]; then \
      printf 'Acquire::https::CaInfo "/etc/ssl/lab-extra-ca/extra-ca.crt";\n' > /etc/apt/apt.conf.d/91ca; \
    fi; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openssh-server openssh-client sshpass python3 curl ca-certificates; \
    rm -f /etc/apt/apt.conf.d/90proxy /etc/apt/apt.conf.d/91ca; rm -rf /var/lib/apt/lists/*; \
    useradd -m -s /bin/bash labuser; mkdir -p /run/sshd
CMD ["sleep", "infinity"]
