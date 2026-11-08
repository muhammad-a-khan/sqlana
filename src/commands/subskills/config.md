---
name: sqln-config
description: Manage Sqlana user and repository configuration.
---

# sqln config

## Purpose

Read, set, or remove user settings such as `hub.url`, `runtime.default`, `push.visibility`, `push.auto`, `commit.auto`, `notice.unsaved`, and `secrets.keystore`. `notice.unsaved` (`true | false`, default `true`) says once per folder, when a conversation starts in a folder nothing saves, that sqln isn't saving it. `push.visibility` is the default for a first publish when neither a push flag nor a repo preference (`sqln init --private`) says otherwise. `secrets.keystore` (`os | file`) says where the global registration key lives: the system credential store, or a private file under `SQLN_HOME/keystore/` for a machine with no desktop session (an SSH login, a CI runner; Unix only, and a backup of `SQLN_HOME` then carries the key); `SQLN_SECRETS_KEYSTORE` overrides it.

## Synopsis

```bash
sqln config [<key> [<value>]]
sqln config --list
sqln config --unset <key>
```

## Options

| Option | Meaning |
|---|---|
| `<key>` | Configuration key; read it when no value is supplied |
| `<value>` | Value to write |
| `--unset` | Remove the key |
| `--list` | List all settings |
| `--json` | Return typed settings under `result.value`; no arguments lists every setting |
| `-y, --yes` | Skip confirmation |
| `-q, --quiet` | Reduce output |
| `-C, --directory <dir>` | Use the given directory |
| `--no-color` | Disable color |
| `--tui` / `--no-tui` | Force or forbid the full-screen interface; machine-output flags still forbid it |
| `-h, --help`, `-V, --version` | Show help or version |

## Examples

```bash
sqln config hub.url
sqln config runtime.default codex
sqln config commit.auto false
sqln config secrets.keystore file   # on a machine with no desktop session
sqln config --list
sqln config --unset runtime.default
```

Configuration is not session metadata; changing it does not change an existing branch or runtime link.

On a TTY, the zero-argument form opens a full-screen editor. It labels each effective value as
coming from the environment, stored config, a built-in default, or no source, while showing the
stored value separately. Explicit arguments and non-interactive calls retain the command-line path.

JSON reads and successful writes distinguish `effective`, `stored`, and `source`
(`environment`, `stored`, `default`, or `unset`). When an environment override is
active, a successful write still reports that override as effective alongside
the newly stored value. `operation` identifies `list`, `get`, `set`, or `unset`.
Existing settings retain their string representation, including booleans.
An unset `commit.auto` has the effective default `true`; displaying it never
writes that default to disk.

## Automatic publishing

`push.auto` defaults to `false`. Repository overrides live in the local Agent repo Git config and never travel in conversation history. An unset override follows the user preference, including later changes.

```bash
sqln config --global push.auto true
sqln config --repo alice/project push.auto false
sqln config --repo alice/project push.auto
sqln config --repo alice/project --unset push.auto
sqln config --repo alice/project --list --json
```

`push.auto` supports a repository override. Session encryption is registered separately for each
session and defaults to plain for new sessions; repository configuration does not select it.
Use `sqln privacy mode OWNER/REPO@BRANCH encrypted` before registration to enable encryption.
Tool omission and attachment settings live under `sqln privacy policy`, not `sqln config`.

Repository `push.auto` JSON results distinguish `repository` from `inherited`
values. This changes the Agent repo preference, not the project code repository.

Once enabled, a successful settlement publishes its selected branch after releasing local locks.
Installed Stop hooks use the same behavior; empty settlements send nothing. Publication rechecks
the selected account, immutable destination, write access and registered session settings. Automatic
publication can create a missing destination with the noninteractive visibility default, while
retaining existing session ownership and immutable ciphertext on retries. It cannot promote a
read-only checkout. A failed upload leaves the local commit intact; use an explicit push to inspect
and retry. RC additionally requires a durable receiver acknowledgement.
