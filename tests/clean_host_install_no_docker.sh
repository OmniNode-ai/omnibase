#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2025 OmniNode.ai Inc.
# SPDX-License-Identifier: MIT
#
# OMN-20123 AC4: on a clean host with no Docker, the default local install does
# what docs/GETTING_STARTED.md tells the reader to expect.
#
# Run it from the checkout under test, inside a fresh container that is given
# the checkout read-only and no Docker socket:
#   docker run --rm -e OMNIBASE_SHA="$(git rev-parse HEAD)" -v "$PWD":/src:ro \
#     ubuntu:24.04 bash /src/tests/clean_host_install_no_docker.sh
#
# It first proves docker does not resolve and no socket exists, installs the
# prerequisites the local path names (git, uv, node 20), copies the checkout and
# runs ./install.sh --path local with no terminal. It then fails unless the
# outcome matches the guide: the install exits 0, no prerequisite is reported
# missing, the installer says the local path needs no Docker, and the runtime
# configuration it writes uses the in-memory bus.
set -u
echo "== host: $(hostname)  started: $(date -u +%FT%TZ)  checkout: ${OMNIBASE_SHA:-unknown}"
[ -f /src/install.sh ] || { echo "no checkout at /src (mount it read-only there)"; exit 2; }
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null && apt-get install -y -qq git curl ca-certificates xz-utils >/dev/null || { echo "apt failed"; exit 2; }

echo "== no Docker on this host"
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

echo "== copy the checkout under test"
mkdir -p /work/omnibase
tar -C /src --exclude=./.git --exclude=./repos --exclude=./.venv -cf - . | tar -C /work/omnibase -xf -
cd /work/omnibase || exit 2

echo "== ./install.sh --path local (no terminal, so no prompts)"
./install.sh --path local </dev/null > /work/install.log 2>&1
rc=$?
echo "install exit: $rc"
echo "-- last 15 lines:"
tail -15 /work/install.log

fail=0
echo "== the outcome against GETTING_STARTED"
if [ "$rc" -ne 0 ]; then echo "FAIL the install exited $rc"; fail=1; else echo "ok   the install exited 0"; fi
if grep -n "Missing prerequisites" /work/install.log; then
    echo "FAIL the installer reported missing prerequisites:"; grep -A6 "Missing prerequisites" /work/install.log; fail=1
else
    echo "ok   no prerequisite reported missing"
fi
if grep -qiE '^\s*- .*docker' /work/install.log; then
    echo "FAIL a listed item names Docker:"; grep -niE '^\s*- .*docker' /work/install.log; fail=1
else
    echo "ok   no listed item names Docker"
fi
if grep -qF "The local path needs no Docker" /work/install.log; then
    echo "ok   the installer says the local path needs no Docker"
else
    echo "FAIL the installer did not say the local path needs no Docker"; fail=1
fi
config=$(find /work -path '*/config/onex/runtime/runtime_config.yaml' 2>/dev/null | head -1)
if [ -n "$config" ] && grep -qE '\binmemory\b' "$config"; then
    echo "ok   $config uses the in-memory bus"
else
    echo "FAIL no runtime configuration on the in-memory bus (found: ${config:-none})"; fail=1
fi
echo "== finished: $(date -u +%FT%TZ)  result: $([ $fail -eq 0 ] && echo PASS || echo FAIL)"
exit $fail
