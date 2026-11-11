#!/usr/bin/env bash
set -euo pipefail

: "${CI_API_V4_URL:?missing CI_API_V4_URL}"
: "${CI_PROJECT_ID:?missing CI_PROJECT_ID}"
: "${CI_COMMIT_SHA:?missing CI_COMMIT_SHA}"
: "${CI_COMMIT_REF_NAME:?missing CI_COMMIT_REF_NAME}"
: "${CI_PIPELINE_ID:?missing CI_PIPELINE_ID}"
: "${SQLN_NOTIFY_CHANNEL:?missing SQLN_NOTIFY_CHANNEL}"
: "${SQLN_NOTIFY_JOBS:?missing SQLN_NOTIFY_JOBS}"
: "${SQLN_NOTIFIER_TRIGGER_TOKEN:?missing SQLN_NOTIFIER_TRIGGER_TOKEN}"

case "$SQLN_NOTIFY_CHANNEL:$SQLN_NOTIFY_JOBS" in
  dev:dev:linux,dev:macos-arm64|dev:dev:linux,dev:macos-arm64,dev:windows-x64) ;;
  *) echo "unsupported Sqlana notification target" >&2; exit 2 ;;
esac

curl --fail-with-body --silent --show-error \
  --request POST \
  --form "token=$SQLN_NOTIFIER_TRIGGER_TOKEN" \
  --form 'ref=main' \
  --form "variables[SQLN_SOURCE_PROJECT_ID]=$CI_PROJECT_ID" \
  --form "variables[SQLN_SOURCE_SHA]=$CI_COMMIT_SHA" \
  --form "variables[SQLN_SOURCE_REF]=$CI_COMMIT_REF_NAME" \
  --form "variables[SQLN_SOURCE_CHANNEL]=$SQLN_NOTIFY_CHANNEL" \
  --form "variables[SQLN_SOURCE_PIPELINE_ID]=$CI_PIPELINE_ID" \
  --form "variables[SQLN_ARTIFACT_JOBS]=$SQLN_NOTIFY_JOBS" \
  "$CI_API_V4_URL/projects/88/trigger/pipeline" >/dev/null

printf 'queued trusted %s build notification\n' "$SQLN_NOTIFY_CHANNEL"
