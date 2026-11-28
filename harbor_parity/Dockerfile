# Linux runner for the unmodified upstream harness (agents/), used for the
# original side of the Harbor parity experiment. The upstream scripts need GNU
# bash/find/timeout, jq, uv and a Docker client; the runner drives the host's
# Docker daemon through its socket, exactly as the scripts would on a Linux host.
FROM python:3.12.10-bookworm

RUN apt-get update \
 && apt-get install -y --no-install-recommends jq patch \
 && rm -rf /var/lib/apt/lists/*

COPY --from=docker:27.5.1-cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=ghcr.io/astral-sh/uv:0.9.5 /uv /uvx /usr/local/bin/

ENV UV_PYTHON_DOWNLOADS=never
