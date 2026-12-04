# Sqlana menu bar app (macOS)

A small macOS menu bar app that shows what sqln is doing on this Mac: which folders upload
their conversations, the conversations being saved there, recent uploads and failures, and
the signed-in Hub account. It is a window onto the `sqln` CLI, not a second implementation:
every number it shows comes from the CLI's JSON output, and every action it offers runs an
`sqln` command.

## Build and run

Requirements: macOS 13 or later, Swift 5.9 or later (Xcode, or only the Command Line Tools),
and an `sqln` that has `sqln project list` (check with `sqln project list --json`); with an
older sqln the app says so and offers the update command.

```sh
cd apps/macos-menubar
./build-app.sh                 # writes build/Sqlana.app, signed ad hoc for this Mac
open build/Sqlana.app
```

The app has no Dock icon; look for the cloud icon in the menu bar. To start it at login, add
`Sqlana.app` under System Settings → General → Login Items.

For development, `swift run` starts the same app without a bundle (no notifications then).
macOS draws menu bar items in a separate process, so the app cannot open its own menu, and a
crowded menu bar can hide the icon; `open --env SQLN_MENUBAR_OPEN=menu build/Sqlana.app`
(or `guide`, `enroll`) also shows that view in an ordinary window, for screenshots and UI checks.

### Which sqln it runs

The app looks for sqln, in order, at:

1. the program chosen in the app (gear menu → "Choose the sqln program…"), stored as
   `defaults write com.agentgit.menubar sqlnPath /path/to/sqln`;
2. `$SQLN_MENUBAR_CLI`;
3. `~/.local/bin/sqln`, `/usr/local/bin/sqln`, `/opt/homebrew/bin/sqln`,
   `~/.npm-global/bin/sqln`;
4. `~/Library/Application Support/SqlanaMenuBar/sqln-dev`;
5. `command -v sqln` in a login shell.

The folder list needs sqln 0.2.30 or later. When the sqln the app runs is older, the app reads the
list through the first other sqln above that has it, and runs every action through its own sqln
still; with none, it says which release brings the list.

It inherits the environment it was started with, so `SQLN_HOME` and `SQLN_HUB_URL` work as they
do for the CLI.

For each sqln program and version it runs, the app runs `sqln setup --hooks --installed-only`
until it succeeds once. That repairs sqln hooks your agent runtimes already have but cannot start,
such as one whose path holds a space, and installs none. Only the broken command text changes; the
file as it was is kept beside it, readable only by you, with `.sqln-backup` added to its name, and
the app tells you once what it repaired.

Where every sqln hook in your Claude Code settings runs the app's sqln and that sqln has the
permission hook, the app asks once for each Claude Code settings file whether to add it. The hook
lets approvals you answer in Sqlana allow or deny Claude Code's permission requests on this
computer, which Claude Code's security default otherwise keeps from Sqlana; Claude Code's own
dialog still answers as before. Cancel is the default. Add runs
`sqln setup --hooks --runtime claude-code`, which rewrites the settings file and keeps the file as
it was before Sqlana first changed it beside it, with `.sqln-backup` added to the name.

## What it shows

| Icon | Meaning |
| --- | --- |
| `checkmark.icloud` | Every folder that uploads automatically is up to date. |
| `arrow.clockwise.icloud` | A conversation is waiting for, or in, an upload, or the app is running an sqln command. |
| `exclamationmark.icloud` | Something needs you: sign-in expired, uploads from a folder fail, an automatic upload of a branch didn't go through, or sqln is missing or too old. |
| `icloud.slash` | No folder uploads automatically (nothing set up, or paused). |

The menu lists each folder from `sqln project list --json` with its state ("Uploads
automatically", "Upload blocked", "Paused", "Saved on this Mac only"), its destination repository,
and its newest conversations with the title Claude Code or Codex gave them, when they last
changed, and whether they are uploaded. A failed upload shows sqln's reason and a retry button. A
folder set to upload whose repository has automatic publication turned off on this Mac
(`sqln config --repo OWNER/NAME push.auto false`) reads "Upload blocked" and needs attention: it
says why and how many of its conversations are saved but not uploaded, and offers to turn
automatic upload on. Turning it on, from there or from the folder's switch, asks first: the
question says the repository's automatic upload is off, how many conversations it releases, and
who can read them, and Cancel is its default answer.

A folder set to upload that sqln says is held shows why in sqln's words, with the one step that
answers it where the app has one: Sign in when sqln isn't signed in as the folder's account, and
the folder's switch, which asks the public question, when a public repository waits to be switched
on. Another account, or a repository that doesn't let the account write, is said without a button.
A reason this app doesn't know is shown as sqln wrote it and still needs attention. A repository
the Hub last reported as public says so on the folder's row. A runtime installed here that doesn't
save the folder's conversations yet shows sqln's step on the row, and needs attention only when sqln
says the folder has that runtime's conversations (`used_here`; an sqln without it is answered by the
recent conversations listed); one sqln couldn't ask in time shows nothing. Records sqln
couldn't read for the list are named under it. "Upload again now" says how many conversations
uploaded, and names apart those still in their first turn or left out, which are not failures.

Every branch whose newest automatic upload didn't go through, wherever its conversation ran,
shows as `owner/repo@branch` with sqln's words for what happened, which name the command that goes
on from it; where they don't, the row adds `sqln push owner/repo@branch`, which shows what to do.
The row's button copies that command. These come from the `uploads_not_through`
list of `sqln project list --json`, the same one `sqln status` shows, and leave when sqln clears
them: a later upload of the branch goes through, or the Hub has the branch from any push. They
carry nothing of the conversation.

Actions and the commands behind them:

| Action | Command |
| --- | --- |
| Turn uploads on for a listed folder (asks first) | `sqln --yes project bind <folder> --repo <owner/name> --history none --auto-upload`, preceded by `sqln config --repo <owner/name> push.auto true` when the repository's automatic upload is off on this Mac, which the question names |
| Turn automatic upload on for a blocked folder's repository (asks first) | `sqln config --repo <owner/name> push.auto true` |
| Turn uploads off | `sqln project unbind <folder>` |
| Add a folder (asks first) | `sqln --yes repo create <name> --private` when asked to create it, then the bind above |
| Retry uploads / upload again now | `sqln --yes project sync <folder>` |
| Pause / resume syncing | unbind every folder that uploads / bind the same folders again (asks first) |
| Sign in | `sqln login` (opens the browser), then the `complete_command` it returns |
| Open on the Hub, copy a link | the `repository_url` and `url` fields of `sqln project list` |

Turning uploads on is publication, so the app always asks with the destination, Hub and account
spelled out before it passes `--yes`; nothing is enrolled or uploaded silently. `project bind
--auto-upload` also turns on the repository's own automatic publication on this Mac, which every
conversation saved in that repository inherits, and the confirmation says so. Creating a missing
repository always makes it private.

Notifications are posted only for things the user must act on (sign-in expired, an upload
refused with its reason), at most once per problem every six hours. A branch whose automatic upload
didn't go through is notified once when it appears, and again only if it clears and comes back; a
folder's own refused upload is not notified as well when a branch of its repository is. An upload
notification names no repository, branch or folder, since it can show on the lock screen; the menu
says which.

## Data and credentials

The app reads state only through `sqln whoami --json` (token states and expiry times, never
token values) and `sqln project list --json`. It stores no credentials. It keeps small values in
its own defaults: the uploads it saw finish (sqln itself records only each folder's last result),
which folders it paused, and digests of the branches whose upload didn't go through with whether
each was notified.

## Distribution (not done yet)

The local build is signed ad hoc and runs only on the Mac that built it (Gatekeeper rejects it
elsewhere). Shipping it with the npm installer would need:

1. **Signing**: a Developer ID Application certificate in CI, `codesign --options runtime
   --timestamp` on the app (hardened runtime; no extra entitlements are needed, since the app only
   launches `sqln` and opens URLs).
2. **Notarization**: `xcrun notarytool submit Sqlana.zip --wait` with an App Store Connect API
   key kept as a CI secret, then `xcrun stapler staple Sqlana.app` so it opens offline.
3. **Building**: a macOS runner (the CLI pipeline already has one for `dev:macos-arm64`) building a
   universal binary (`swift build -c release --arch arm64 --arch x86_64`) into the same bundle.
4. **Packaging**: a notarized, stapled `Sqlana.app.zip` attached to the release, and an opt-in
   step in `create-sqln` / the npm postinstall (macOS only) that downloads it, checks its
   SHA-256 against the release manifest, unpacks it into `~/Applications`, and offers to open it.
   It must stay opt-in and never register a login item without asking.
5. **Updates**: either reuse `sqln upgrade` to replace the app next to the CLI, or Sparkle with
   an EdDSA-signed appcast; the app should refuse to run against an sqln too old for
   `project list`, as it does now.
