---
name: sqln-repair
description: Put back values an older sqln replaced with placeholders in a repository's files; real credentials stay replaced.
---

# sqln repair

## Purpose

Older sqln versions replaced some values that are not credentials (checksums, data URIs, links)
with `{{SQLN_SECRET_V…}}` placeholders in the files they published, which broke those files for
everyone who downloaded them. `sqln repair placeholders` puts the values back from this device's
dictionary and protects each file again under the current check. It lands as one local commit on
the file line; history isn't rewritten and nothing is published until a push.

## Synopsis

```bash
sqln repair placeholders OWNER/REPO[@BRANCH] [--dry-run]
```

## Examples

```bash
sqln repair placeholders alice/project@main --dry-run
sqln repair placeholders alice/project
```

## Before pushing

The repaired files hold everything the current check doesn't treat as a credential. Show the user
the listed files and let them decide; run `sqln push OWNER/REPO` only after they say so.

A placeholder this device has no value for is listed by file and line, and the command exits with
a precondition error: sign in here so the dictionary syncs, or run the repair on the device that
published the files.
