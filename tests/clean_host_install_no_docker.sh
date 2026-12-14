#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2025 OmniNode.ai Inc.
# SPDX-License-Identifier: MIT
#
# OMN-20123 AC4: a clean host with no Docker installs the default local path.
# Run it inside a fresh container, for example:
#   docker run --rm -v "$PWD/tests/clean_host_install_no_docker.sh":/run.sh:ro ubuntu:24.04 bash /run.sh
# It first proves docker does not resolve and no socket exists, then installs
# git, uv and node 20, clones omnibase main from GitHub and runs
# ./install.sh --path local with no terminal. It exits with the install exit code.
set -u
echo "== host: $(hostname)  started: $(date -u +%FT%TZ)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null && apt-get install -y -qq git curl ca-certificates xz-utils >/dev/null || { echo "apt failed"; exit 2; }
echo "== positive control for the no-Docker claim"
if command -v docker >/dev/null 2>&1; then echo "docker on PATH: $(command -v docker) -- NOT a clean host"; exit 3; fi
echo "docker on PATH: NONE"
if [ -S /var/run/docker.sock ]; then echo "docker socket present -- NOT a clean host"; exit 3; fi
echo "docker socket: NONE"
echo "== prerequisites the local path names (git, uv, node 20+)"
curl -LsSf https://astral.sh/uv/install.sh | sh >/dev/null 2>&1
export PATH="$HOME/.local/bin:$PATH"
curl -fsSL https://nodejs.org/dist/v20.18.1/node-v20.18.1-linux-x64.tar.xz | tar -xJ -C /opt
export PATH="/opt/node-v20.18.1-linux-x64/bin:$PATH"
echo "git $(git --version | cut -d' ' -f3)  uv $(uv --version | cut -d' ' -f2)  node $(node -v)"
echo "== clone omnibase main"
git clone -q https://github.com/OmniNode-ai/omnibase.git /work/omnibase || exit 4
cd /work/omnibase
echo "omnibase main: $(git rev-parse HEAD)"
echo "== ./install.sh --path local (no terminal, so no prompts)"
./install.sh --path local </dev/null > /work/install.log 2>&1
rc=$?
echo "install exit: $rc"
echo "-- lines naming Docker:"
grep -niE "docker" /work/install.log | head -10
echo "-- Missing prerequisites lines:"
grep -n "Missing prerequisites" /work/install.log || echo "(none)"
echo "-- last 15 lines:"
tail -15 /work/install.log
echo "== finished: $(date -u +%FT%TZ)"
exit $rc
