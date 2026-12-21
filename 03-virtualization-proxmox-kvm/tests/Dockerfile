# Test image standing in for the ubuntu/focal64 Vagrant box (Ubuntu 20.04) used in the lab.
# It has the "vagrant" user with passwordless sudo, like the box. For testing only.
ARG BASE=ubuntu:20.04
FROM ${BASE}

# Optional: an HTTPS proxy and an extra CA certificate for apt, for build environments
# that only reach the internet through a TLS-inspecting proxy.
ARG APT_HTTPS_PROXY=""
COPY extra-ca.crt /etc/ssl/lab-extra-ca/extra-ca.crt
RUN set -eu; \
    if [ -n "$APT_HTTPS_PROXY" ]; then \
      printf 'Acquire::https::Proxy "%s";\n' "$APT_HTTPS_PROXY" > /etc/apt/apt.conf.d/90proxy; \
      for f in /etc/apt/sources.list /etc/apt/sources.list.d/ubuntu.sources; do \
        [ -f "$f" ] && sed -i 's#http://#https://#g' "$f"; done; \
    fi; \
    if [ -s /etc/ssl/lab-extra-ca/extra-ca.crt ]; then \
      printf 'Acquire::https::CaInfo "/etc/ssl/lab-extra-ca/extra-ca.crt";\n' > /etc/apt/apt.conf.d/91ca; \
    fi; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openssh-server openssh-client sudo ca-certificates iproute2; \
    useradd -m -s /bin/bash vagrant; \
    echo 'vagrant ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vagrant; chmod 0440 /etc/sudoers.d/vagrant; \
    mkdir -p /run/sshd; \
    sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
CMD ["sleep", "infinity"]
