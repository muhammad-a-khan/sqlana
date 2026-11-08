---
name: sqln-upgrade
description: Check for and update the Sqlana CLI.
---

# sqln upgrade

## Synopsis

```bash
sqln upgrade [--check]
```

## Options

| Option | Meaning |
|---|---|
| `--check` | Report available updates without installing |
| `-y/--yes`, `-q/--quiet`, `-C/--directory`, `--no-color` | Common options; global `--json` emits the unified CLI JSON envelope |

## Examples

```bash
sqln upgrade --check
sqln upgrade
```

On eligible user-facing CLI startup, production builds check for updates with a daily cache and
a short request timeout. A newer version prints a one-line hint to stderr, including in pipes, CI,
and JSON mode, and the command then runs. The hint names no version, because its answer can be a
day old; `sqln upgrade --check` asks the Hub and reports the current one. JSON stdout remains one
complete envelope; the hint is separate from `diagnostics.stderr` inside that envelope.

A startup check never waits for input and never installs anything: only `sqln upgrade` installs.
`--quiet` / `SQLN_QUIET` suppress both the check and the hint. Local inspection, search, scoped
review, and internal `hooks`/`mcp` paths retain their startup exclusions.

Upgrading the CLI does not migrate or delete `~/.sqln/repos`. Run `sqln doctor` afterwards to verify runtime integrations.

Prebuilt binaries carry Git and Git LFS inside the executable, so replacing that
single file upgrades the bundled runtime even through an older self-updater.
The runtime is extracted into `$SQLN_HOME/git-runtime` (default
`~/.sqln/git-runtime`) on first use and reused by content hash. Different payloads
keep separate caches so existing processes can finish. Upgrades do not change
your global Git profile or shell PATH. `SQLN_USE_SYSTEM_GIT=1` selects your system
Git and Git LFS instead.

After installing the CLI, `upgrade` runs the new executable's
`setup --skill --installed-only` to refresh existing Skills and remove versioned
legacy manuals, including `~/AGENTS.md`. This also runs when the CLI is already
current; `--check` never refreshes files. Native bundles are verified before
cleanup, and original instruction files are backed up beside the originals.
Hooks, MCP settings, project rules, and auto-push preferences are not refreshed.

An older CLI whose upgrade command only replaces the binary cannot run this
refresh automatically. After that upgrade, run
`sqln setup --skill --installed-only` once with the new CLI. npm installation
already runs setup unless `SQLN_SKIP_SETUP=1` is set.
