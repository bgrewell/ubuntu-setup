#!/usr/bin/env bash
# ubuntu-setup: applies the playbook to this machine.
#
#   ubuntu-setup                 run every role
#   ubuntu-setup terminal fonts  run only the named roles
#   ubuntu-setup --update        pull the latest version first, then run
#   ubuntu-setup --check         show what would change, change nothing
#   ubuntu-setup --list          list roles
#
# Every task checks the machine's current state first, so a run on an
# already configured machine changes only what differs.

set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
USER_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/ubuntu-setup/config.yml"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

roles() { sed -n 's/^ *tags: \[\(.*\)\]$/\1/p' "$ROOT/site.yml"; }

UPDATE=false
EXTRA=()
TAGS=()
for arg in "$@"; do
    case "$arg" in
        -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --list) roles; exit 0 ;;
        --update) UPDATE=true ;;
        --check) EXTRA+=(--check --diff) ;;
        -*) EXTRA+=("$arg") ;;
        *) roles | grep -qx "$arg" || die "unknown role: $arg (see --list)"; TAGS+=("$arg") ;;
    esac
done

[ "$(id -u)" -ne 0 ] || die "run as your own user, not root; sudo is used where needed"

if $UPDATE; then
    say "Updating $ROOT"
    git -C "$ROOT" pull --ff-only --quiet
    args=()
    for a in "$@"; do [ "$a" = --update ] || args+=("$a"); done
    exec "$ROOT/setup.sh" "${args[@]}"
fi

say "Installing Ansible collections"
ansible-galaxy collection install -r "$ROOT/requirements.yml" >/dev/null

# shellcheck disable=SC2054 # "localhost," is an inline inventory
ARGS=(-i localhost, -c local "$ROOT/site.yml")
[ -f "$USER_CONFIG" ] && ARGS+=(-e "@$USER_CONFIG")
[ ${#TAGS[@]} -gt 0 ] && ARGS+=(--tags "$(IFS=,; echo "${TAGS[*]}")")
# Ask for the sudo password once, only when sudo would need one.
sudo -n true 2>/dev/null || ARGS+=(--ask-become-pass)

export ANSIBLE_CONFIG="$ROOT/ansible.cfg"
exec ansible-playbook "${ARGS[@]}" "${EXTRA[@]}"
