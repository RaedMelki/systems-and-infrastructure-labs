# Test target for the playbooks: Ubuntu 24.04 with systemd, OpenSSH and Python,
# standing in for the two lab VMs. For testing only, never for production.
FROM ubuntu:24.04

# Optional: an HTTPS proxy and an extra CA certificate for apt, for build
# environments that only reach the internet through a TLS-inspecting proxy.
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
      systemd systemd-sysv openssh-server python3 sudo curl ca-certificates; \
    rm -rf /var/lib/apt/lists/*; \
    useradd -m -s /bin/bash labadmin; \
    echo 'labadmin ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/labadmin; chmod 0440 /etc/sudoers.d/labadmin; \
    mkdir -p /home/labadmin/.ssh; chmod 700 /home/labadmin/.ssh; chown -R labadmin: /home/labadmin/.ssh; \
    sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config; \
    systemctl enable ssh

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
