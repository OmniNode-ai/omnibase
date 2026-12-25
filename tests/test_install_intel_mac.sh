#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2025 OmniNode.ai Inc.
# SPDX-License-Identifier: MIT
#
# install.sh stops on Intel macOS before any clone or package install (OMN-20120).
# A stub `uname` on PATH reports the platform; a stub `uv` records every call.
#   A  Intel macOS, no Homebrew/Rust          -> exit != 0, supported platforms and the
#                                                container named, uv never called
#   B  Intel macOS, Homebrew/Rust/OpenSSL ok  -> the same stop: it never reaches a source build
#   C  Apple Silicon macOS                    -> no Intel notice, exit 0
#   D  x86_64 shell under Rosetta             -> exit != 0, told to open a native terminal,
#                                                not told the Mac is unsupported
# Usage: bash tests/test_install_intel_mac.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

stage() {
    # $1 name, $2 uname -m, $3 with_intel_prereqs (yes|no), $4 under_rosetta (yes|no)
    local root="$WORK/$1"
    mkdir -p "$root/repos" "$root/bin" "$root/openssl/include/openssl"
    cp "$HERE/install.sh" "$HERE/repos.yaml" "$HERE/.env.example" "$root/"
    while IFS= read -r line; do
        if [[ "$line" =~ ^[[:space:]]*-[[:space:]]*name:[[:space:]]*(.+) ]]; then
            mkdir -p "$root/repos/${BASH_REMATCH[1]}"
            : > "$root/repos/${BASH_REMATCH[1]}/pyproject.toml"
        fi
    done < "$HERE/repos.yaml"
    cat > "$root/bin/uname" <<EOS
#!/usr/bin/env bash
case "\${1:-}" in -s) echo Darwin;; -m) echo $2;; *) echo Darwin;; esac
EOS
    local translated=0
    [ "${4:-no}" = yes ] && translated=1
    printf '#!/usr/bin/env bash\necho %s\n' "$translated" > "$root/bin/sysctl"
    cat > "$root/bin/xcode-select" <<'EOS'
#!/usr/bin/env bash
echo /Library/Developer/CommandLineTools
EOS
    cat > "$root/bin/uv" <<EOS
#!/usr/bin/env bash
echo "uv \$* OPENSSL_DIR=\${OPENSSL_DIR:-unset}" >> "$root/uv.calls"
exit 0
EOS
    printf '#!/usr/bin/env bash\necho 3.12\n' > "$root/bin/python3"
    for t in docker node npm; do printf '#!/usr/bin/env bash\necho v20.0.0\nexit 0\n' > "$root/bin/$t"; done
    if [ "$3" = yes ]; then
        printf '#!/usr/bin/env bash\necho "%s"\n' "$root/openssl" > "$root/bin/brew"
        printf '#!/usr/bin/env bash\nexit 0\n' > "$root/bin/cargo"
        printf '#!/usr/bin/env bash\nexit 0\n' > "$root/bin/rustc"
    fi
    chmod +x "$root"/bin/*
    echo "$root"
}

# Hermetic PATH: system tools only, no host brew/cargo leaking in.
run_install() {
    local root="$1" log="$2" rc
    set +e
    (cd "$root" && PATH="$root/bin:/usr/bin:/bin:/usr/sbin:/sbin" bash ./install.sh) > "$log" 2>&1
    rc=$?
    set -e
    echo "$rc"
}

# The stop every Intel Mac gets, with or without the old from-source prerequisites.
expect_intel_stop() {
    local name="$1" root="$2" log="$3" rc="$4"
    [ "$rc" -ne 0 ] || fail "$name: install.sh exited 0 on Intel macOS"
    grep -q "Intel macOS is not supported yet" "$log" || fail "$name: no not-supported message"
    grep -q "Apple Silicon macOS, and Linux on x86_64 or arm64" "$log" || fail "$name: supported platforms not named"
    grep -q "Linux container" "$log" || fail "$name: container alternative not named"
    [ ! -e "$root/uv.calls" ] || fail "$name: reached uv before stopping"
    grep -q "Cloning\|Building Python" "$log" && fail "$name: reached clone or build step"
    grep -q "from-source prerequisites found" "$log" && fail "$name: took the old from-source path"
    return 0
}

# A ------------------------------------------------------------------
a="$(stage a x86_64 no no)"
rc="$(run_install "$a" "$WORK/a.log")"
echo "A intel, no prerequisites: exit=$rc"
expect_intel_stop A "$a" "$WORK/a.log" "$rc"

# B ------------------------------------------------------------------
b="$(stage b x86_64 yes no)"
rc="$(run_install "$b" "$WORK/b.log")"
echo "B intel, from-source prerequisites present: exit=$rc"
expect_intel_stop B "$b" "$WORK/b.log" "$rc"

# C ------------------------------------------------------------------
c="$(stage c arm64 no no)"
rc="$(run_install "$c" "$WORK/c.log")"
echo "C apple silicon: exit=$rc"
grep -q "Intel macOS" "$WORK/c.log" && fail "C: Intel notice on arm64"
[ "$rc" -eq 0 ] || fail "C: exit $rc on arm64"

# D ------------------------------------------------------------------
d="$(stage d x86_64 no yes)"
rc="$(run_install "$d" "$WORK/d.log")"
echo "D x86_64 shell under Rosetta: exit=$rc"
[ "$rc" -ne 0 ] || fail "D: install.sh exited 0 under Rosetta"
grep -q "running under Rosetta" "$WORK/d.log" || fail "D: no Rosetta message"
grep -q "not supported yet" "$WORK/d.log" && fail "D: told an Apple Silicon Mac it is unsupported"
[ ! -e "$d/uv.calls" ] || fail "D: reached uv before stopping"

echo "PASS"
