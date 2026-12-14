#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2025 OmniNode.ai Inc.
# SPDX-License-Identifier: MIT
#
# OMN-20123 AC3: docs/GETTING_STARTED.md states that the default local path
# needs no Docker and that Docker is required only by the docker install path,
# and the installer tells a local install the same.
#
# Each claim is checked as the guide words it today, so rewording or removing
# one fails here and the guide has to be re-read against AC3. A line that says
# Docker is required, or requires Docker, without naming the docker path also
# fails. The run starts with two controls: the checks must reject the guide
# with its key sentence removed, and with a planted "Docker is required." line.
set -u
cd "$(dirname "$0")/.." || exit 2
GUIDE=docs/GETTING_STARTED.md

# Reads the guide text on stdin; prints one line per finding; non-zero on any.
claims() {
    local text rc=0
    text=$(cat)
    has() { printf '%s\n' "$text" | grep -qE -- "$1"; }
    has '^\| `local` \(default\) \|.*\| No \|$' \
        || { echo "FAIL the path table's local row does not say No under Needs Docker"; rc=1; }
    has '^\| `docker` \|.*\| Yes \|$' \
        || { echo "FAIL the path table's docker row does not say Yes under Needs Docker"; rc=1; }
    has '^Docker is only for the `docker` path\.' \
        || { echo "FAIL the sentence 'Docker is only for the \`docker\` path.' is gone"; rc=1; }
    has '^\| Docker \|.*\| the docker path only \|' \
        || { echo "FAIL the requirements table no longer lists Docker for the docker path only"; rc=1; }
    has 'never needs Docker' \
        || { echo "FAIL the guide no longer says an unattended install never needs Docker"; rc=1; }
    has 'Docker and its Compose plugin are checked only on the docker path' \
        || { echo "FAIL the guide no longer says Docker is checked only on the docker path"; rc=1; }
    local required
    required=$(printf '%s\n' "$text" | grep -niE 'docker is required|requires? docker|docker.*\bmandatory\b' \
        | grep -viE 'docker path|`docker`|--path docker|not require|needs no docker|no docker' || true)
    if [ -n "$required" ]; then
        echo "FAIL a line makes Docker required without naming the docker path:"
        printf '  %s\n' "$required"
        rc=1
    fi
    return $rc
}

echo "== control 1: the guide without 'Docker is only for the docker path.'"
if grep -v '^Docker is only for the `docker` path\.' "$GUIDE" | claims >/dev/null; then
    echo "FAIL control 1 passed: the checks cannot see a removed claim"; exit 1
fi
echo "ok   rejected"
echo "== control 2: the guide with a planted 'Docker is required.' line"
if { cat "$GUIDE"; echo "Docker is required."; } | claims >/dev/null; then
    echo "FAIL control 2 passed: the checks cannot see a planted requirement"; exit 1
fi
echo "ok   rejected"

echo "== $GUIDE"
claims < "$GUIDE" || exit 1
echo "ok   the guide states the local path needs no Docker and Docker is for the docker path only"

echo "== install.sh, local path closing message"
if ! grep -qF 'The local path needs no Docker. Docker is used only by the docker install path' install.sh; then
    echo "FAIL install.sh no longer tells a local install that it needs no Docker"; exit 1
fi
echo "ok   install.sh says the same"
