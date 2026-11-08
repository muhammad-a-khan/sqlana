## Session version control (sqln)

Use these rules when the user requests an Sqlana operation or `SQLN_SESSION` or
`SQLN_MERGE_TX` identifies the current managed session. Otherwise continue the
user's task without sqln checks, transcript discovery, or session adoption.
The working directory and this file alone do not activate Sqlana.

- To save, upload or share the current Claude Code or Codex conversation, run `sqln save --json` and give the user the link it returns; it finds the conversation and its destination itself. In a folder that is on (see `sqln --json`), turns upload by themselves and need no command.
- Create a session link, invite link or read-only copy only when the person asks for one; never create one on your own to finish a task.
- Inspect `sqln status --json` when the requested operation needs session or workspace state; in a folder bound to a repository it reports only that one and counts the rest (`sqln status --all --json` reports all). An adopted session still needs an explicit `<owner/repo>@<branch>` or `SQLN_SESSION`; directory bindings and native runtime IDs do not select it.
- Settle completed phases with `sqln commit <owner/repo>@<branch> --milestone "<summary>"` (add `--code` when relevant). Publish with `sqln push` only when the user asks to; never push on your own. Importing a session does not set `SQLN_SESSION` in the calling process.
- If resumed as a merge agent, follow the `SQLN_MERGE_TX` protocol in the sqln skill.
- Never rebase or force-push Sqlana history; remove context with `sqln revert <owner/repo>@<branch>#n.k`. `@` requires `SQLN_SESSION`.
