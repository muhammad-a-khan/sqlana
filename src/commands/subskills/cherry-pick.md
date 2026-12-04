---
name: sqln-cherry-pick
description: Add selected turns or events from another branch to a target VIEW without starting a merge agent.
---

# sqln cherry-pick

## Synopsis

```bash
sqln cherry-pick [PICKS]... [options]
```

## Options

| Option | Meaning |
|---|---|
| `[PICKS]...` | `<ref>#n`, `<ref>#a..#b`, or `<ref>#n.k`; repeatable |
| `--into <owner/repo@branch>` | Explicit target branch; an omitted target or bare branch requires `SQLN_SESSION`. `@` in the source ref also requires `SQLN_SESSION` |
| `-m, --message <message>` | Message for the operation commit |
| `-y/--yes`, `-q/--quiet`, `-C/--directory`, `--no-color` | Common options; global `--json` emits the unified CLI JSON envelope |

## Examples

```bash
sqln cherry-pick szh/p1@experiment#4 --into szh/p1@review
sqln cherry-pick alice/other@fix#3..#6 --into szh/p1@review -m "Bring in the fix conclusion"
```

This selects Sqlana events, not code Git commits. Use `merge` when the two lines require full intent reconciliation.

Copied events add context without creating new `sqln activity` contributions. Original contributions remain eligible in their source repository when available and selected by the query. See `sqln activity` for author, time and session filters.
