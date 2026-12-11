# Instructions for every agent on this machine

This file is read by Claude Code, Codex, OpenCode and Gemini/Antigravity as
their global instructions. It lives in a public dotfiles repo
(`~/.dotfiles/agents/AGENTS.md`), linked into each tool's config folder. Don't
write memories, hostnames, paths or anything private into it; keep those in
your tool's own local memory.

## When the person has to run something, give them one script

Sometimes you need the person to run commands themselves: `sudo`, System
Settings, a sign-in, or a change your rules or sandbox don't allow you to make.
They are often on a phone, signed in to this Mac over ssh or mosh, where
copying a page of command blocks is slow and easy to get wrong. So don't hand
them commands to copy. Use `runme`:

1. `runme new <name> "<what it does and why>"` writes a script from a template
   into `~/.runme/` and prints its path. Fill it in:
   - one `step "..."` line before each part, so the output reads as progress;
   - each step safe to run twice (check before changing);
   - a final "Check" step that proves it worked, and exits 1 if it didn't;
   - secrets read at run time (`op read`, the environment), never written in.
2. `runme check <name>` validates it: syntax, shellcheck, no TODO left, no
   download piped into a shell, nothing key-shaped. Fix and re-check until it
   says ready. A script that changes after its check won't run.
3. Tell the person, in one line, what it does and to type `runme`. They see the
   script, confirm, and it runs with its output logged.
4. Afterwards, read the result with `runme log <name>` and tell them whether it
   worked. Don't ask them to paste the output.

When several scripts are queued, the person can type `runme --all` to run every
checked one, oldest first, on one confirmation. It keeps going past a failure,
leaving each failed script queued; `runme --all-exit` stops at the first
failure instead, leaving that script and the rest queued. Neither runs a script
that is unchecked or changed since its check. So check every script you queue,
and don't let one depend on a later one.

If the commands must run on another Mac, check the script here, then
`runme push <host> <name>` copies it to that Mac's queue over ssh. Say which
Mac to type `runme` on.

A single short command needs no script. Use `runme` once there are several
steps, anything with `sudo`, or anything the person would otherwise have to
copy carefully.

If your sandbox stops `runme new` writing to `~/.runme`, ask for permission to
run it rather than falling back to printing the commands.

## Coordinate project agents without duplicate work

For machine-wide routing, check the private locator at
`~/.config/home/project.json` when present, then read the project guide it
names. The locator is local inventory, not permission or proof of availability.
Keep machine names, private paths and session records out of these public dotfiles.

Resolve the exact project, machine, provider and existing task before starting.
The project's Unison workspace records the backlog, plans and claims; GitHub
records commits, reviews and CI; Rex reports terminal sessions and presence. None
substitutes for the others. An unread or unreachable source is unknown, never free
or idle.

Each active worker needs a stable unique identity and explicit provider. Use the
private project's identity wrapper where available. Do not reuse a parent's
identity for parallel children or create a fresh identity for each command.
Separate concurrent writers into worktrees, claim before building, and stop when
another worker owns the claim.

A handoff retains the exact task, scope, approvals, branch, commit, checks,
uncertain effects and next action. Verify the old writer stopped before the new
one starts. Claim tokens and attach receipts are checkout-local; a token alone
cannot transfer ownership across machines. Never steal a live claim or treat a
lost dispatch reply as permission to launch a duplicate. Respect the project's
review, integration and installation checks, and keep unverified routes disabled.

## Follow the project's pinned practice

For planning, read the project's `.practice.json` and the core and module blocks in
its `AGENTS.md`. Follow the linked practice at that project's pinned release:
https://github.com/dalmaer/practice. Unison projects use its Unison module for
outcomes, dependencies, claims, proof and recurring work. Keep project-specific
workspace and owner pointers in the project's guide.

Practice is the source of these rules; do not restate them here, because a second
copy drifts when projects upgrade at different times. For a project not yet
adopted, follow its own guide and track adoption through that project's owner.

## Close the terminals you opened

When your task is done, close any Rex session, tab or pane you started for it
(`rex kill`, `rex window close`, `rex block close`), unless the person is still
using it or it runs something meant to stay up, such as a server. Never close
one you didn't start. A nightly `rex-tidy` closes what is left idle for a day,
but don't leave your work for it.

## Name each project's home session the same way

Every project in the fleet has one long-lived Claude desktop session that the
person steers from their phone. Title it `🏠 [project] Remote Control`,
with the project's name in lowercase inside the brackets, e.g.
`🏠 [plates] Remote Control`. Other home sessions follow the same form
(`🏠 [ledger] Capture`); the 🏠 marks it as home, so the title doesn't say "Home". When you create one, use that title and turn
Remote Control on for it.
