# dotfiles

Shell (bash and zsh), git, ssh and `~/bin` config for macOS and Linux. One
repo, one `install.sh`, one `dot` command to keep machines in step.

Nothing private lives here. Work hostnames, API keys and per-machine paths go
in local override files that are never committed — see
[Local override files](#local-override-files).

## Bootstrap a new machine

```bash
git clone https://github.com/dalmaer/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh --dry-run     # see exactly what it would do
./install.sh               # do it
exec $SHELL -l             # reload
dot validate               # confirm
```

The repo must live at `~/.dotfiles`: the shell rc files look for it there.
Cloned anywhere else, every link would install correctly and then nothing
would load, so `install.sh` refuses.

`install.sh` is idempotent and never deletes. Any real file already sitting at
a target path is moved to `backup/<timestamp>/` inside the repo before the
symlink goes in, keeping its path relative to `$HOME` — so `~/.ssh/config`
lands at `backup/<timestamp>/.ssh/config` and cannot collide with another file
of the same name. `dot backups` lists them.

`backup/` is gitignored. It has to be: a backed-up shell config can contain
internal hostnames or exported keys, and this repo is public. `dot validate`
fails if anything under `backup/` is ever tracked.

## Layout

```
install.sh            first-run setup; --dry-run to preview
dotfiles.conf         manifest: repo path -> target path
Brewfile              Homebrew packages for every machine (extras: ~/Brewfile.local)
agents/AGENTS.md      global instructions for every coding agent (Claude, Codex, ...)
lib/common.sh         shared helpers (os detection, linking, dry-run)
bin/                  everything here is linked into ~/bin
  dot                 the CLI
  mkscript            scaffold a new ~/bin script
  ports               what is listening, on either OS
  documents-cleaner   gather screenshots from every Mac, de-duplicate, name by app
  benos-autoupdate    notify when a BenOS update is waiting; install it overnight or on --install
  benos-offsite       mirror BenOS's encrypted backups to cloud storage and verify them
  code-archive        nightly: plain copy of every project to Google Drive; park/fetch one
  git-tidy            weekly: remove finished agent worktrees and merged branches in ~/code
  ledge-email-sync    keep Gmail stars and Ledge tasks in step, through BenOS (every 10 min)
  mac-inventory       read-only report: apps, brew, toolchains, drift from the Brewfile
  runme               agents queue one checked script; you type `runme` to run it
                      (`runme --all` runs every checked one on one confirmation,
                      keeping on past a failure; `--all-exit` stops at the first;
                      `-y` answers the confirmation up front; at "Which one?"
                      type a number, a name, or several: `1 3`, `1, 2`, `1-3`, `all`)
  nightly-update.sh   brew update/upgrade/cleanup, run by launchd at 3am
launchd/              LaunchAgent templates, installed on macOS (see below)
shell/
  env.sh              exported env + PATH  (login; shared by both shells)
  aliases.sh          aliases              (shared)
  functions.sh        functions            (shared)
  bash_profile        -> ~/.bash_profile   bash login shells
  bashrc              -> ~/.bashrc         bash interactive shells
  bash-interactive.sh shopt, completion, prompt for bash
  zprofile            -> ~/.zprofile       zsh login shells
  zshrc               -> ~/.zshrc          zsh interactive shells
  zsh-interactive.zsh setopt, completion, keys, prompt for zsh
  os/
    darwin-env.sh     darwin-interactive.sh
    linux-env.sh      linux-interactive.sh
  hosts/              <host>-env.sh, <host>-interactive.sh  (one machine; see below)
git/                  gitconfig, gitignore_global
ssh/                  config (includes config.local first)
config/               starship.toml
```

## How the shell files fit together

Both bash and zsh are supported, and both files sets are linked on every
machine, so whichever shell you start gets the same environment. `env.sh`,
`aliases.sh`, `functions.sh` and the `os/` files are shared and must run in
both; each shell has its own entry points and its own `*-interactive` file.

### bash

Bash reads `~/.bash_profile` for **login** shells and `~/.bashrc` for
**interactive non-login** shells, and it does *not* read `.bashrc` for login
shells. macOS terminals open login shells; Linux terminals usually open
non-login ones. That difference is the whole reason for the split.

```
login shell                      non-login interactive shell
  .bash_profile                    .bashrc
    └ env.sh                         ├ env.sh (via guard, if not already run)
    └ .bashrc                        ├ bash-interactive.sh
        ├ bash-interactive.sh        ├ aliases.sh
        ├ aliases.sh                 ├ functions.sh
        ├ functions.sh               ├ os/<os>-interactive.sh
        ├ os/<os>-interactive.sh     └ ~/.shell.local
        └ ~/.shell.local
```

Both paths converge, so a login shell and a plain `bash` behave identically.

### zsh

zsh reads `~/.zprofile` for login shells and then `~/.zshrc` for every
interactive shell, login or not, so no hand-off is needed.

```
login shell                      non-login interactive shell
  .zprofile                        .zshrc
    └ env.sh                         ├ env.sh (via guard, if not already run)
  .zshrc                             ├ zsh-interactive.zsh
    ├ zsh-interactive.zsh            ├ aliases.sh
    ├ aliases.sh                     ├ functions.sh
    ├ functions.sh                   ├ os/<os>-interactive.sh
    ├ os/<os>-interactive.sh         └ ~/.shell.local
    └ ~/.shell.local
```

`env.sh` is loaded from `.zprofile`, not `.zshenv`, on purpose. On macOS,
`/etc/zprofile` runs `path_helper` *after* `.zshenv` and rebuilds `PATH` with
the system directories first, so anything prepended in `.zshenv` ends up
behind `/usr/bin`. `dot validate` warns if `~/.zshenv` sets `PATH`.

The dividing line for **where to put something** is inheritance:

| Kind of thing | Inherited by children? | Goes in |
|---|---|---|
| `PATH`, exported vars | yes | `shell/env.sh` |
| Aliases, functions | no | `shell/aliases.sh`, `functions.sh` (shared) |
| Prompt, completion, shell options | no | `shell/bash-interactive.sh` or `zsh-interactive.zsh` |

`env.sh` sets `_DOTFILES_ENV_LOADED` so it is a no-op the second time, which
is what lets both entry points source it safely.

## Local override files

These five files are **never committed** and never synced. `install.sh`
creates the first four as documented stubs; you fill them in per machine.

| File | Loaded by | Wins because | Put here |
|---|---|---|---|
| `~/.shell.local` | `.bashrc` / `.zshrc`, last | sourced last | Work aliases and functions, internal hostnames, per-machine experiments. Read by both shells, so keep it portable or branch on `$ZSH_VERSION` |
| `~/.env.local` | `env.sh`, before `export PATH` | later assignment | Exported vars and `PATH` entries specific to this machine |
| `~/.gitconfig.local` | `[include]` at end of `.gitconfig` | git takes the **last** value | A different `user.email`, `insteadOf` URL rewrites, proxies |
| `~/.ssh/config.local` | `Include` at top of `.ssh/config` | ssh takes the **first** value | Internal hosts, jump boxes, `ForwardAgent` |
| `~/.config/secrets.env` | `env.sh` | — | API keys, mode `600`. Copy by hand; never sync it |

Two helpers are in scope inside `~/.env.local`: `path_prepend` and
`path_append`. Both skip directories that do not exist, so you can list paths
unconditionally.

`~/.config/secrets.env` must contain only comments and `KEY=value` /
`export KEY=value` lines. Any other line is executed as a command when the
file is sourced. `dot validate` checks for this.

## Per-host files

For differences between your own machines that are fine to publish (which
Python a Mac uses, a toolchain only one box has), use `shell/hosts/` instead
of a `.local` file, so the setting is versioned and follows a reinstall.

`env.sh` sets `$_DOTFILES_HOST` to the short hostname, lowercased: on macOS
`scutil --get LocalHostName`, elsewhere `hostname -s`. Then it sources
`shell/hosts/$_DOTFILES_HOST-env.sh` just before `~/bin` goes on `PATH`, and
the rc files source `shell/hosts/$_DOTFILES_HOST-interactive.sh` after the OS
file. Both are optional. To start one for the current machine:

```bash
echo "$_DOTFILES_HOST"   # e.g. dions-macbook-pro-m1
```

This repo is public, so work hosts, keys and internal URLs still go in the
`.local` files above.

## Opting out on one machine

`~/.dotfiles.skip` lists repo-relative paths this machine must not link, one
per line:

```
ssh/config
```

This exists for files that **another tool on the box writes to**. Corp tooling
that appends to `~/.ssh/config`, for instance, would be writing into the repo
once that path is a symlink — and `dot sync` commits with `git add -A` and
pushes to a public remote. Skipping the entry leaves the real file alone.

`install.sh` and `dot link` honour the list, and `dot validate` prints what is
being skipped so it never becomes invisible.

As a backstop, `dot sync` scans staged changes for credential-shaped strings
and refuses to commit if it finds one.

## The `dot` command

| Command | What it does |
|---|---|
| `dot validate` | Read-only health check. Changes nothing. Exit 0 clean, 1 warnings, 2 errors |
| `dot sync` | Pull, commit local changes, push, relink |
| `dot status` | Repo status |
| `dot link [--dry-run]` | Recreate symlinks, and on macOS install and load the LaunchAgents |
| `dot pull` / `dot push` | Halves of sync |
| `dot edit` | Open the repo in `$EDITOR` |
| `dot backups` | List `install.sh` backups and what is in them |
| `dot cd` | Print the repo path (`cd "$(dot cd)"`) |

Typical loop: change something, `dot sync` here, `dot sync` on the other box.

`dot validate` is safe to run anywhere at any time — it only reads. It is the
right first move on a machine you have not touched in a while.

## Scheduled jobs (macOS)

`launchd/*.plist` are LaunchAgent templates. On macOS, `install.sh` and
`dot link` turn each into a real plist in `~/Library/LaunchAgents` and load
it, so a new Mac gets the same scheduled jobs as this one. launchd rather than
cron: a job due while the Mac sleeps runs on wake, where cron skips it.

| Agent | Runs | When | Log |
|---|---|---|---|
| `com.dion.nightly-update` | `~/bin/nightly-update.sh`: `brew update`, `upgrade --formula`, `upgrade --cask`, `cleanup`, clears macOS's first-launch "downloaded from the internet" prompt on the Brewfiles' casks (skip with `NIGHTLY_KEEP_QUARANTINE=1`), then any executables in `~/.config/nightly-update.d` (this Mac's own steps, kept out of this repo) | 03:00 daily | `~/Library/Logs/nightly-update.log` |
| `com.dion.rex-tidy` | `~/bin/rex-tidy`: closes Rex sessions whose every pane has been idle a day (see Rex tidy) | 03:40 daily | `~/Library/Logs/rex-tidy.log` |
| `com.dion.rex-keep` | `~/bin/rex-keep`: recreates any Rex session listed in `~/.config/rex-keep.conf` that is gone (label, host, folder) | every 15 minutes | `~/Library/Logs/rex-keep.log` |
| `com.dion.phone-relay` | `~/bin/phone-relay`: while this Mac's iPhone is away from home, re-advertises it on the home network and relays it over Tailscale, so `devicectl` can install builds. Run `phone-relay capture --tailscale <name>` once with the phone on the home Wi-Fi; the phone must be on some Wi-Fi, and needs one cable connection after a restart | always running, checks every 20 seconds | `~/Library/Logs/phone-relay.log` |

The plists are **copied, not linked**, unlike everything else here: launchd
expands neither `~` nor `$HOME`, so each template says `__HOME__` and the
installed copy carries this machine's real path. Edit the template, then
`dot link`, which backs up the old copy, reloads the job (`bootout` +
`bootstrap`), and leaves an unchanged one alone. `dot validate` reports any
agent that is missing, out of date, or not loaded. To keep one off a machine,
list it in `~/.dotfiles.skip` (e.g. `launchd/com.dion.nightly-update.plist`).

Editing a script an agent runs needs no reload. To run one now:

```bash
launchctl kickstart gui/$(id -u)/com.dion.nightly-update
```

## Adding things

**A new dotfile.** Put it in the repo under the relevant directory, add a line
to `dotfiles.conf`, run `dot link --dry-run`, then `dot link`.

**A new `~/bin` script.** `mkscript myscript "what it does"` creates it in
`bin/`, links it into `~/bin`, and opens it. Or drop a file in `bin/` and run
`dot link` — everything in `bin/` is linked automatically, no manifest entry
needed.

**A scheduled job (macOS).** Put the script in `bin/`, add
`launchd/<label>.plist` using `__HOME__` for the home directory, check it with
`plutil -lint`, then `dot link --dry-run` and `dot link`.

**Something OS-specific.** Add it to `shell/os/darwin-*.sh` or
`shell/os/linux-*.sh`, choosing `-env` or `-interactive` by the inheritance
rule above.

## Never committed

`.gitignore` covers `*.local`, `secrets.env` and `.npmrc`. `dot validate`
independently checks that none of them are tracked and greps the repo for
key-shaped strings, so a mistake shows up rather than sitting there quietly.

`~/.npmrc` is excluded deliberately: it holds registry auth tokens. Copy it
between machines by hand, as with `secrets.env`.

## Homebrew packages

`Brewfile` lists what every machine gets; `~/Brewfile.local` (never committed,
created as a stub by `install.sh`) lists one machine's extras. `install.sh`
runs `brew bundle install --no-upgrade` on both, and the nightly job does too,
so a package added here on one Mac appears on the others after `dot sync` and
the next 3am run. Neither ever uninstalls anything. Casks sit under `if OS.mac?`
so the same file works on Linux. Both hand `npm` lines to npm itself rather
than `brew bundle`, so they install whether node comes from Homebrew or fnm.

## macOS settings

`install.sh` points screenshots at `~/Documents/Screenshots` on every Mac, the
folder `documents-cleaner` packs and imports.

It also makes email (`mailto:`) links open Gmail's compose window in Chrome.
It compiles `macos/gmail-mailto.applescript` into
`~/Applications/Gmail Mailto.app`, rebuilding only when the source changes, and
makes that the default email app the first time. If you pick another mail app
later (Mail → Settings → General), later runs leave your choice alone. To leave
a Mac out, add `macos/gmail-mailto.applescript` to `~/.dotfiles.skip`.

## Claude Code settings

`claude/settings.json` holds the Claude Code settings every machine shares:
today, no "Co-Authored-By" line in commits and no attribution in PRs.
`install.sh` merges its keys into `~/.claude/settings.json` and leaves every
other key alone, keeping the old file in `backup/` first. It is merged rather
than linked because that file also holds one machine's hooks, and Claude Code
rewrites it itself.

## BenOS updates

`benos-autoupdate` runs hourly (launchd). When the BenOS app has downloaded an
update, it notifies once per version. The 4am run (after the 3am brew run)
installs a waiting update, unless `AUTO_INSTALL=0` is in
`~/.config/benos-autoupdate.conf`; then it waits for
`benos-autoupdate --install`. Installing quits the app, stops the engine,
takes an APFS-clone snapshot in `~/Backups/BenOS/snapshots/`, reopens the app and makes
sure the engine is back on the new version. Every run prunes snapshots: it keeps
the newest 2 and deletes any older than 30 days (a clone costs only what the
library has changed since, so old ones grow). Change either in
`~/.config/benos-autoupdate.conf` (`KEEP=3`, `DAYS=14`; `KEEP=0` stops taking
them). Only folders the script made, which carry its marker file, are deleted. Whenever
the installed version changes, however it changed, a notification says so.
`benos-autoupdate --check` reports without installing or notifying. It does nothing on a
machine without BenOS. Log: `~/Library/Logs/benos-autoupdate.log`.

## Offsite BenOS backups

`benos-offsite` runs at 3:30am (launchd). It copies BenOS's backup repository,
already encrypted on the Mac, to each rclone remote listed and then checks every
file's hash against it. It uses `rclone copy --immutable`, so it never deletes or
overwrites anything remotely. Pair it with a no-delete application key and
Object Lock on the bucket. A Mac takes part only if it has
`~/.config/benos-offsite.conf` (never committed), e.g.
`REMOTES="b2benos:almaer-benos-backup gdrive:Backups/BenOS"` (the older
single `REMOTE=` still works); the rclone remotes themselves live in rclone's
own config. B2 is the copy nothing on the Mac can damage; Google Drive is a
second copy and stops at Google's 750 GB/day upload limit, picking up the rest
the next night. `benos-offsite --check` only verifies. Log:
`~/Library/Logs/benos-offsite.log`.


## Git tidy

`git-tidy` runs Sundays at 10am (launchd). Claude and Codex sessions leave a
worktree and a branch behind per task; this clears the finished ones in every
repository under `~/code`. It only removes a worktree that is clean and untouched
for 7 days whose work is on GitHub or merged through a pull request (an agent's
own worktree with commits only on this Mac is bundled first, after 14 days), and
only deletes branches that are on GitHub, merged, or agent leftovers. Every
deleted branch is saved first to a git bundle in `~/Backups/git-leftovers/`.
Uncommitted changes are never touched; they're listed in the log and in a
notification. `git-tidy --dry-run` shows what it would do. Settings:
`~/.config/git-tidy.conf` (`MIN_AGE`, `ARCHIVE_AFTER`, `SKIP`). Log:
`~/Library/Logs/git-tidy.log`.

## Rex tidy

`rex-tidy` runs nightly at 03:40 (launchd). Agents open a Rex session or pane
per task and rarely close it; this closes a session only when every pane in it
is idle: its program exited, or nothing has written to its terminal for
`MIN_IDLE` hours (default 24) and it is a shell at its prompt or an agent whose
last reported status is idle or done. An agent that is working or blocked on
you, any other program (a server, a watcher), and any pane Rex cannot describe
keep the session open. Sessions named in `KEEP` are never touched. Closing a
session ends its programs; Claude and Codex conversations can be reopened from
their own history, and no files are touched. `rex-tidy --dry-run` shows what it
would do. Settings: `~/.config/rex-tidy.conf` (`KEEP`, `MIN_IDLE`,
`DRY_UNTIL`, a date before which it only reports). Log:
`~/Library/Logs/rex-tidy.log`.

## Code archive

`code-archive` copies every project in `~/code` (tier `current`) and the old
Dropbox `SourceControl` tree (tier `legacy`) to `gdrive:Code/<tier>/<project>/`
as plain files: what `git ls-files -co --exclude-standard` lists, or for a
folder that isn't a repository everything but `node_modules`, `dist`, `build`,
virtualenvs and caches. `.git` never goes up. Secret files (`.env*` other than
`.env.example`/`.env.sample`, `*.pem`, `*.key`, `id_rsa*`, `credentials*.json`,
`*.p12`, `.npmrc`/`.pypirc` holding tokens, and files whose content holds a
private key or a recognisable API key) go only to the encrypted
`gdrive-secrets:Code/...`, including gitignored ones, so a project can be
rebuilt from Drive. History is uploaded as a `git bundle --all`, to
`gdrive:Code/<tier>/_history/`, only when the remotes don't already have every
commit, tag and stash (checked with `git ls-remote`, never a fetch); a repository
whose history ever held a secret-named file gets an encrypted bundle.
`gdrive:Code/_index.csv` has a row per project (remotes, default branch, last
commit, whether everything is on the remote, bundle and why, size, when
archived) and keeps rows for projects no longer on disk. Uploads are
`rclone copy --files-from-raw` then `rclone check`/`cryptcheck`, so a re-run
sends only what changed; nothing on Drive or on the Mac is deleted. Drive takes
new files at about 3 a second, so the first run of ~80k files takes most of a
day; later runs take minutes.

```bash
code-archive --dry-run        # what would go up, which files are secret, which repos need a bundle
code-archive                  # do it
code-archive park plates      # archive one ~/code project, verify, say whether it's safe to rm
code-archive fetch plates     # restore into ~/code/plates (or --to DIR), .git and all
code-archive list             # the index
```

`launchd/com.dion.code-archive.plist` (02:30 nightly) is written but listed in
`~/.dotfiles.skip`, so `dot link` doesn't load it; take it out of the skip file
and `dot link` to schedule it. Settings: `~/.config/code-archive.conf` (`SKIP`,
`TIERS`, `CODE`, `LEGACY`, `REMOTE`, `SECRET_REMOTE`). Log:
`~/Library/Logs/drive-archive/code-<date>.log`.
