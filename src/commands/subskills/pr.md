---
name: sqln-pr
description: Create, inspect, fetch, and merge pull requests between Agent repos.
---

# sqln pr

## Subcommands

| Subcommand | Purpose | Arguments |
|---|---|---|
| `create <target>` | Open a PR from your forked branch | `-b/--branch <your-branch>` required, `-m/--message` |
| `list <repo>` | List a repo's PRs | `<repo>` |
| `show <id>` | Show a PR | `<id>` |
| `fetch <id>` | Fetch proposal commits into local `pr/<id>` for review | `<id>` |
| `merge <id>` | Approve and land a PR without starting a merge agent | `<id>`; `--adopt <new-branch>` adopts the contributor branch |

## Synopsis

```bash
sqln pr create <owner/repo> -b <your-branch> -m "description"
sqln pr list <owner/repo>
sqln pr show <id>
sqln pr fetch <id>
sqln pr merge <id> [--adopt <new-branch>]
```

All `pr` commands support common `-y/--yes`, `-q/--quiet`, `-C/--directory`, and `--no-color` options. Global `--json` emits the unified CLI JSON envelope.

## Example

```bash
sqln push szh/p1 -b feature-a
sqln pr create alice/p1 -b feature-a -m "Implementation and tests"
sqln pr fetch 42
sqln diff pr/42
sqln pr merge 42
```

`pr merge` is a remote approval/landing action. Use `sqln merge` when turns must be selected by intent.
