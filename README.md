# ubuntu-setup

Takes a fresh Ubuntu install to a configured machine, and keeps existing
machines in line with it. An Ansible playbook run against the local machine;
tested on Ubuntu 26.04 LTS.

## Install or update

```bash
curl -fsSL https://raw.githubusercontent.com/bgrewell/ubuntu-setup/main/install.sh | bash
```

Run it as your own user; it asks for your sudo password once when it needs
it. The script:

1. installs `git`, `ansible-core` and `python3-psutil` from apt if missing;
2. clones this repository into `~/.local/share/ubuntu-setup`, or
   fast-forwards it when it is already there;
3. links the `ubuntu-setup` command into `~/.local/bin`;
4. runs the playbook.

Every task checks the current state first, so the same command updates an
existing machine and changes only what differs. After the first install:

```bash
ubuntu-setup --update       # pull the latest version and run everything
ubuntu-setup terminal fonts # run only the named roles
ubuntu-setup --check        # show what would change, change nothing
ubuntu-setup --list         # list roles
```

## Roles

| Role | What it does |
|---|---|
| `packages` | Installs `packages` from Ubuntu's archive: git, make, just, Python 3 with venv, pip and pipx, build-essential, clang, cmake, shellcheck, Git LFS, btop |
| `apt-repos` | Adds the vendor apt repositories in `apt_repos` and installs from them: `gh` (GitHub CLI), `cloudflared`, VS Code, Tailscale, Vault, Rex |
| `go-tools` | Builds `go_tools` with `go install …@latest`: golangci-lint, staticcheck, govulncheck, buf, protoc-gen-go, protoc-gen-go-grpc, protoc-gen-connect-go |
| `node` | Installs nvm and the current Node.js LTS as the default, or updates them |
| `incus` | Installs Incus and adds you to `incus-admin` (effective at next login); run `incus admin init` yourself |
| `git` | Sets `init.defaultBranch`, `fetch.prune`, your name and email, and Git LFS (the email stays in your local config as `git_user_email`) |
| `bash` | Writes `~/.bashrc.d/ubuntu-setup.sh` (PATH, nvm, `bash_aliases`) and has `~/.bashrc` source `~/.bashrc.d/*.sh` |
| `go` | Installs the latest Go from go.dev into `/usr/local/go`, replacing an older one; `/usr/local/go/bin` and `~/go/bin` go on PATH for login shells |
| `jetbrains` | Installs GoLand and PyCharm from JetBrains' release tarballs into `/opt`, with a command and a launcher entry; updates when a newer build is out |
| `rex` | Starts your [Rex](https://superlogical.com/rex) server at boot (`rex server install`); the `rex` package comes from Superlogical's apt repository, pinned over Ubuntu's unrelated `rex` |
| `herdr` | Installs herdr with its installer, or runs `herdr update` |
| `codex` | Installs the OpenAI Codex CLI binary from its latest GitHub release into `~/.local/bin` |
| `claude-code` | Installs [Claude Code](https://code.claude.com) with the official installer, or runs `claude update` when it is installed |
| `fonts` | Installs `font_packages` (JetBrains Mono by default) |
| `ghostty` | Installs Ghostty and writes its theme and font to `~/.config/ghostty/ubuntu-setup`, loaded from its main config |
| `terminal` | Sets the theme and font on the default profile of Ptyxis (Ubuntu's terminal since 25.10) and GNOME Terminal |
| `dock` | Pins `dock_apps` to the Ubuntu dock (Firefox, Files, Ghostty by default) and hides Trash |
| `ssh` | Installs and enables the OpenSSH server, and adds `ssh_authorized_keys` to `~/.ssh/authorized_keys` (GitHub usernames, URLs, or key lines). Asked for on the first run and saved; `UBUNTU_SETUP_SSH_KEYS` overrides it. Once the account has a key, password login over SSH is turned off for that account only (`ssh_disable_password_auth`) |
| `wireguard` | Installs `wireguard-tools`; given a client `.conf` (such as one a UniFi gateway generates), imports it into NetworkManager as `wireguard_name`, off until switched on from the system menu. The file is never stored by this repo: `ubuntu-setup wireguard` asks for its path, or set `UBUNTU_SETUP_WIREGUARD_CONF` |
| `firefox` | Installs Firefox extensions (1Password by default) through `/etc/firefox/policies/policies.json`; Firefox adds them on its next start |
| `timeshift` | Installs Timeshift when `/` is btrfs on subvolume `@` and `/home` on `@home`; warns on btrfs without that layout, skips otherwise |

The `terminal` role needs a desktop session. Run over SSH, it uses the
logged-in session's bus when there is one, and skips itself otherwise.

## Customizing

Defaults live in [`config/defaults.yml`](config/defaults.yml). Per-machine
overrides go in `~/.config/ubuntu-setup/config.yml`, which takes precedence
and is never touched by updates:

```yaml
terminal_font: Fira Code
terminal_font_size: 13
font_packages: [fonts-firacode]
terminal_theme: graphite
```

Themes are files in [`themes/`](themes/): a name, background, foreground,
cursor and the 16-color palette. Copy `graphite.yml` to add another, then
set `terminal_theme` to its file name.

## Adding a role

1. Add `roles/<name>/tasks/main.yml`, using Ansible modules (or commands
   with `changed_when`) so a re-run reports no change.
2. List it in [`site.yml`](site.yml) with `tags: [<name>]`; the tag is its
   name on the `ubuntu-setup` command line.
3. Put its settings in `config/defaults.yml`.

`home` (your home directory) and `theme` are available to every role.
