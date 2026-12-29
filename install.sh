#!/usr/bin/env bash
# Bootstrap for ubuntu-setup: installs Ansible, fetches or updates the
# repository, links the `ubuntu-setup` command, then runs the playbook.
#
#   curl -fsSL https://raw.githubusercontent.com/bgrewell/ubuntu-setup/main/install.sh | bash
#
# Arguments are passed through to `ubuntu-setup`, so a subset of roles can be
# run from the one-liner as well:
#
#   curl -fsSL .../install.sh | bash -s -- terminal ghostty
#
# Safe to re-run: an existing checkout is fast-forwarded, never reset.

set -euo pipefail

REPO_URL="${UBUNTU_SETUP_REPO:-https://github.com/bgrewell/ubuntu-setup.git}"
BRANCH="${UBUNTU_SETUP_BRANCH:-main}"
DEST="${UBUNTU_SETUP_DIR:-$HOME/.local/share/ubuntu-setup}"
BIN_DIR="$HOME/.local/bin"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "run as your own user, not root; sudo is used where needed"

# Rationale: when piped from curl, stdin is this script; sudo and the
# playbook's password prompt read from the terminal instead.
TTY=/dev/null
# Without a controlling terminal /dev/tty exists but cannot be opened, so
# check by opening it.
if (exec </dev/tty) 2>/dev/null; then TTY=/dev/tty; fi

missing=()
for p in git ansible-core python3-psutil; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' || missing+=("$p")
done
if [ ${#missing[@]} -gt 0 ]; then
    say "Installing ${missing[*]}"
    # shellcheck disable=SC2024 # the redirect is for sudo's prompt, not a file
    sudo apt-get update -qq <"$TTY"
    # shellcheck disable=SC2024
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}" <"$TTY" >/dev/null
fi

if [ -d "$DEST/.git" ]; then
    say "Updating $DEST"
    git -C "$DEST" fetch --quiet origin "$BRANCH"
    git -C "$DEST" merge --ff-only --quiet "origin/$BRANCH" \
        || die "$DEST has local changes that conflict with origin/$BRANCH; resolve them and re-run"
else
    say "Cloning $REPO_URL into $DEST"
    mkdir -p "$(dirname "$DEST")"
    git clone --quiet --branch "$BRANCH" "$REPO_URL" "$DEST"
fi

mkdir -p "$BIN_DIR"
ln -sfn "$DEST/setup.sh" "$BIN_DIR/ubuntu-setup"

exec "$DEST/setup.sh" "$@" <"$TTY"
