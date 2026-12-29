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

roles() { sed -n 's/^ *tags: \[\(.*\)\]$/\1/p' "$ROOT/site.yml" | grep -vx always; }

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

# SSH keys: UBUNTU_SETUP_SSH_KEYS wins; otherwise the config's
# ssh_authorized_keys; otherwise ask once and save the answer to the config.
# Entries are separated by commas, since a key line contains spaces.
keys_json() {
    python3 -c 'import json, re, sys; print(json.dumps([k.strip() for k in re.split(r"[,\n]", sys.argv[1]) if k.strip()]))' "$1"
}
SSH_KEYS_JSON=""
if [ -n "${UBUNTU_SETUP_SSH_KEYS:-}" ]; then
    SSH_KEYS_JSON="$(keys_json "$UBUNTU_SETUP_SSH_KEYS")"
elif ! grep -qs '^ssh_authorized_keys:' "$USER_CONFIG" \
        && { [ ${#TAGS[@]} -eq 0 ] || printf '%s\n' "${TAGS[@]}" | grep -qx ssh; }; then
    if [ -t 0 ]; then
        echo "Keys allowed to SSH in to this machine as $(id -un):"
        echo "  GitHub usernames, https URLs, or public key lines, separated by commas."
        read -r -p "  Keys (blank for none): " answer
        mkdir -p "$(dirname "$USER_CONFIG")"
        echo "ssh_authorized_keys: $(keys_json "$answer")" >>"$USER_CONFIG"
        say "Saved to $USER_CONFIG"
    else
        say "No terminal to ask for SSH keys; set UBUNTU_SETUP_SSH_KEYS or ssh_authorized_keys in $USER_CONFIG"
    fi
fi

# WireGuard client config: a path, never stored. Asked for only when the
# wireguard role is requested by name.
WG_CONF="${UBUNTU_SETUP_WIREGUARD_CONF:-}"
if [ -z "$WG_CONF" ] && [ -t 0 ] && printf '%s\n' "${TAGS[@]}" | grep -qx wireguard; then
    read -r -e -p "Path to the WireGuard client .conf (blank to skip): " WG_CONF
fi
if [ -n "$WG_CONF" ]; then
    WG_CONF="${WG_CONF/#\~/$HOME}"
    [ -f "$WG_CONF" ] || die "no such file: $WG_CONF"
    WG_CONF="$(readlink -f "$WG_CONF")"
fi

say "Installing Ansible collections"
ansible-galaxy collection install -r "$ROOT/requirements.yml" >/dev/null

# shellcheck disable=SC2054 # "localhost," is an inline inventory
ARGS=(-i localhost, -c local "$ROOT/site.yml")
[ -f "$USER_CONFIG" ] && ARGS+=(-e "@$USER_CONFIG")
[ -n "$WG_CONF" ] && ARGS+=(-e "$(python3 -c 'import json, sys; print(json.dumps({"wireguard_conf": sys.argv[1]}))' "$WG_CONF")")
[ -n "$SSH_KEYS_JSON" ] && ARGS+=(-e "{\"ssh_authorized_keys\": $SSH_KEYS_JSON}")
[ ${#TAGS[@]} -gt 0 ] && ARGS+=(--tags "$(IFS=,; echo "${TAGS[*]}")")
# Ask for the sudo password once, unless sudo needs none (NOPASSWD).
# Rationale: -k ignores credentials cached in this terminal, which
# Ansible's own sudo calls, made without a terminal, cannot use.
sudo -k -n true 2>/dev/null || ARGS+=(--ask-become-pass)

export ANSIBLE_CONFIG="$ROOT/ansible.cfg"
exec ansible-playbook "${ARGS[@]}" "${EXTRA[@]}"
