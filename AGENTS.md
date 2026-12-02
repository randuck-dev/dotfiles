# AGENTS.md

This file provides guidance to AI coding agents (Claude Code and others) when working in this repository.

## Purpose

Baseline dotfiles and machine setup shared by all of the user's machines: macOS (Homebrew + symlinks, including a work machine) and a NixOS desktop (Hyprland). The repo is **public** and must live at `~/.dotfiles`, because scripts, tmux bindings and `zshrc` hardcode that path.

## Public repo: keep machine-specific data out

- Nothing that identifies the user's employer or work setup goes in the repo. Machine-specific values are asked for during setup and stored outside the repo (see `git-identity.sh`).
- No secrets, tokens or credentials. Credentials live outside the repo (e.g. the CIFS mount reads `/root/.smbcredentials`).

## Setup

`./dev.sh` sets up any machine and is safe to re-run (the `bs` alias in `zshrc` runs it):
1. `config.sh` symlinks each `config/<name>` directory to `~/.config/<name>`, skipping targets that already exist.
2. `git-identity.sh` asks once (only when interactive) which GitHub owners need a different git email. It writes `~/.gitconfig.local` (with `includeIf "hasconfig:remote.*.url:..."` rules) and `~/.gitconfig.<owner>`. `config/git/config` includes `~/.gitconfig.local` last. Delete `~/.gitconfig.local` to be asked again.
3. Symlinks `zshrc` to `~/.zshrc` if it doesn't exist. This must come before oh-my-zsh, whose installer otherwise creates a template `~/.zshrc`.
4. `oh-my-zsh.sh` installs oh-my-zsh and the plugins `zshrc` uses, then `.ideavimrc` is symlinked into `~` if it doesn't exist.
5. On macOS, applies the flake's `mac` config with `sudo darwin-rebuild switch --flake ~/.dotfiles#mac` (the first run uses the flake's own `darwin-rebuild` package); skipped when not interactive. Needs Homebrew and Nix installed first. On NixOS it only prints a reminder to run `athena-update`.

## Nix flake

- `nix/common.nix`: packages and fonts for **every** machine. A tool wanted everywhere goes here.
- `nix/darwin.nix`: macOS-only (nix-darwin). One config, `darwinConfigurations.mac`, for all Macs; nothing machine-specific. Desktop apps are Homebrew casks (`homebrew.casks`); activation never removes other Homebrew packages (`cleanup = "none"`). Homebrew's `bin`/`sbin` are on PATH through `environment.systemPath` (after the Nix profiles, so Nix packages win). `nix.enable = false` because Nix itself is Lix, managed by its installer, which also doesn't turn on flakes by default, so pass `--extra-experimental-features "nix-command flakes"` to `nix` commands.
- `nix/claude-settings.nix` (macOS): on every switch, adds missing `env` values to `~/.claude/settings.json`. Values already there are never changed, so a machine opts out of one by setting it to `"0"` itself.
- `nix/configuration.nix` (+ `hardware-configuration.nix`): the NixOS desktop, `nixosConfigurations.nixos`. Apply with `sudo nixos-rebuild switch --flake ~/.dotfiles/#nixos` (wrapped by `bin/athena-update`).
- Inputs: `nixos-26.05` for NixOS, `nixpkgs-26.05-darwin` for macOS, `nix-darwin-26.05`, and `nixos-unstable` passed to modules as `pkgs-unstable`. Custom packages live in `nix/tools/` (`pkgs.callPackage`).
- Check locally: `nix build .#darwinConfigurations.mac.system` on a Mac. Evaluating the NixOS config needs an x86_64-linux builder (part of it is built during evaluation), so on a Mac rely on CI for that.
- New files must be `git add`ed before the flake sees them.
- `just update` updates every input in `flake.lock`; `just update <input>...` updates only those. `just nix-upgrade-mac [<input>...]` does the same update and then `sudo darwin-rebuild switch` on the Mac.

CI (`.github/workflows/flake.yml`) runs on pushes and PRs to `main`: it builds the macOS config on `macos-15` and evaluates the NixOS config on Ubuntu (not a full build: unfree packages like NVIDIA drivers aren't in the binary cache). Anything in `dev.sh` that prompts must skip when stdin isn't a terminal.

## Layout notes

- `config/`: XDG configs symlinked into `~/.config`. `.gitignore` ignores `config/*` and re-includes a whitelist, so **a new `config/<name>` directory also needs a `!config/<name>` line in `.gitignore`** or it won't be committed.
- Hyprland desktop (NixOS): `config/hypr` (main config is `hyprland.lua`), `waybar`, `wofi`, `uwsm`, `brightnessctl-rs`. `zshrc` starts Hyprland through `uwsm` when available. `bin/athena-*` are the helper scripts those configs call; `zshrc` adds `bin/` to `PATH`.
- macOS: `config/aerospace` (tiling WM).
- `config/nvim`: LazyVim. Plugin specs in `lua/plugins/`; custom Lua tools in `plugin/` (`nugetify.lua`, `gh_fetcher.lua`, `fleetingnotes.lua`).

## tmux + worktree workflow

Root-level scripts are bound in `config/tmux/tmux.conf`:
- `tmux-sessionizer.sh` (`prefix f`, `prefix d` for this repo): fzf over `~/projects` and `~/oss-projects`, opens or switches to a session.
- `tmux-worktree-picker.sh` (`prefix W`; `prefix A` and Alt-A run it with `--all`; Ghostty maps left Option to Alt for that): repo → worktrees picker over every git repo in `~/projects` (linked worktrees are grouped under their main checkout, including Claude desktop's `.claude/worktrees/*`). Opens on the current repo's worktrees; esc goes to the repo list. Rows show the Claude session's title (desktop title, else first prompt), its state in words and how long it has been in it; the preview shows your last prompt and Claude's last reply (ctrl-t flips it to git status, diff stat and log). ctrl-g opens lazygit in the highlighted worktree and returns to the picker; `prefix G` opens lazygit for the current pane in a popup. ctrl-t cycles the preview: Claude → changes (`git review --preview`, rendered with delta) → git status/log. ctrl-d (and `prefix D` for the current pane) runs `git review`.
- `bin/git-review` (`git review [dir] [target]`, works from the shell since `bin/` is on PATH): diffs a branch against its target from the merge base, so it includes uncommitted work and ignores newer target commits. Target = `origin/HEAD`, else `origin/main`/`origin/master`/`main`/`master`; no fetch. Opens `nvim -c 'let g:review_mode = 1' -c 'DiffviewOpen <base>'`; `config/nvim/lua/plugins/diffview.lua` focuses the file list and makes `q` quit Neovim in that mode (stopping persistence.nvim first so the review layout isn't saved as the folder's session). The user reviews worktree changes in lazygit, not in Claude Code's diff view. `--all` lists every Claude session across repos. Enter on a row with a Claude session jumps to the tmux pane running it, or else resumes it in a new window in the session's own folder (`claude --resume <id>`, tagged `@claude` like wt-spawn); a session still live elsewhere, usually Claude desktop, is resumed with `--fork-session` so two clients don't write one conversation. Rows without a session go to any pane in the worktree, else a new window in the repo's session. Rows are built in jq (it counts characters correctly, unlike bash 3.2 and BSD awk), and fzf calls back into `--rows`/`--preview`. tmux 3.6 prints tabs in `-F` output as `_`, so don't use tab-separated tmux formats.
- `bin/claude-status`: state tracker fed by global Claude Code hooks (`SessionStart`, `UserPromptSubmit`, `PostToolUse`, `Notification`, `Stop`, `SessionEnd`), so it covers terminal and Claude desktop sessions. One JSON file per session in `~/.cache/claude-status/` (state `working` / `input` / `done`, `since` when the state last changed, cwd, `$TMUX_PANE`, claude pid, transcript path, title, notification message; dead pids are pruned on read). Titles come from the transcript's last `custom-title` entry (the Claude desktop session name) or else its first `last-prompt`, looked up on every event except `PostToolUse`. `claude-status install` merges the hooks into `~/.claude/settings.json` (pointing at the script's own path, backup in `settings.json.bak`); run it once per machine. `claude-status tmux` is the status-bar segment (● needs you, ◆ turn done). Sessions often work outside their own folder (a devtool session makes and edits worktrees of sibling repos), so `PostToolUse` also records *touched* worktrees: exact paths from Edit/Write/MultiEdit/NotebookEdit, and a best guess from Bash (`git -C <dir>`, `cd <dir>`, `git worktree add <dir>`, `clone <repo> <dir>`), resolved to their git toplevel, excluding the session's own. Stored in `touched/<session>` and kept 14 days after the session ends (`TOUCHED_DAYS`); `claude-status touched` lists them. The picker shows such sessions on the touched worktree's row tagged `via <folder>` (ended ones as ◇ "session ended"), session rows get `+N repos`, the changes preview stacks every touched worktree, ctrl-d asks which one to review, and ctrl-o opens the worktree itself instead of the session's pane.
- `tmux-wt-spawn.sh` (`prefix C`): creates a worktree for a branch off the main checkout and opens a window running `claude` in it.

`zshrc` also wraps the `wt` command so `wt switch` opens or selects a tmux window named after the branch.

## Version control

Plain git. Parallel work happens in git worktrees (see the tmux scripts above). Remote: `https://github.com/randuck-dev/dotfiles`.
