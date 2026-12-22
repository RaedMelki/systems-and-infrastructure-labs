# Registration API: built locally from this folder, never pushed to a registry.
FROM python:3.13-slim
# Optional, for build environments behind a TLS-inspecting proxy: an extra CA file.
COPY requirements.txt extra-ca.cr[t] /tmp/build/
RUN set -eu; \
    if [ -s /tmp/build/extra-ca.crt ]; then export PIP_CERT=/tmp/build/extra-ca.crt; fi; \
    pip install --no-cache-dir --disable-pip-version-check -r /tmp/build/requirements.txt; \
    rm -rf /tmp/build; \
    useradd --system --uid 10001 --no-create-home api
COPY app.py /app/app.py
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/api/health', timeout=2).status == 200 else 1)"
CMD ["python", "-u", "/app/app.py"]
