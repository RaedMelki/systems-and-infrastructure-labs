# One small Ubuntu image for every node of the lab (firewall, servers, clients).
# The role of a container is set by the command it runs, not by the image.
FROM ubuntu:24.04

# Optional: HTTPS proxy and extra CA for apt (build environments behind a TLS proxy).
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
      nftables dnsmasq iproute2 iputils-ping curl netcat-openbsd nginx-light \
      openssh-server openssh-client isc-dhcp-client dnsutils ca-certificates tcpdump conntrack; \
    rm -f /etc/apt/apt.conf.d/90proxy /etc/apt/apt.conf.d/91ca; \
    rm -rf /var/lib/apt/lists/*
CMD ["sleep", "infinity"]
