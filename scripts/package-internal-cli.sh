#!/usr/bin/env bash
set -euo pipefail

: "${SQLN_RELEASE_CHANNEL:?set SQLN_RELEASE_CHANNEL to dev}"
: "${SQLN_DEFAULT_HUB_URL:?set SQLN_DEFAULT_HUB_URL}"
: "${SQLN_BUILD_SHA:?set SQLN_BUILD_SHA to the source commit}"
: "${SQLN_ARTIFACT_TARGET:?set SQLN_ARTIFACT_TARGET to the runner target triple}"

case "$SQLN_RELEASE_CHANNEL" in
  dev) ;;
  *) echo "internal packages only support dev" >&2; exit 2 ;;
esac

base_version="$(sed -n 's/^version = "\([^"]*\)"/\1/p' Cargo.toml | head -n 1)"
test -n "$base_version"
short_sha="${SQLN_BUILD_SHA:0:12}"
export SQLN_BUILD_VERSION="${base_version}-${SQLN_RELEASE_CHANNEL}+${short_sha}"

python3 scripts/prepare-git-runtime.py "$SQLN_ARTIFACT_TARGET" .cache/git-runtime/payload.tar.gz
export SQLN_GIT_RUNTIME_ARCHIVE="$PWD/.cache/git-runtime/payload.tar.gz"
cargo build --locked --release --features bundled-git --bin sqln
python3 scripts/smoke-git-runtime.py "$SQLN_GIT_RUNTIME_ARCHIVE"

binary="target/release/sqln"
test -x "$binary"
test "$("$binary" --version)" = "sqln $SQLN_BUILD_VERSION"

package_dir="dist/package"
archive="dist/sqln-${SQLN_RELEASE_CHANNEL}-${short_sha}-${SQLN_ARTIFACT_TARGET}.tar.gz"
rm -rf "$package_dir"
mkdir -p "$package_dir"
cp "$binary" "$package_dir/sqln"
printf '%s\n' \
  "channel=$SQLN_RELEASE_CHANNEL" \
  "version=$SQLN_BUILD_VERSION" \
  "commit=$SQLN_BUILD_SHA" \
  "hub=$SQLN_DEFAULT_HUB_URL" \
  "target=$SQLN_ARTIFACT_TARGET" > "$package_dir/BUILD-INFO.txt"

case "$SQLN_ARTIFACT_TARGET" in
  x86_64-unknown-linux-gnu)
    platform_name="Linux x64"
    checksum_command="sha256sum -c SHA256SUMS"
    quarantine_command=""
    ;;
  aarch64-apple-darwin)
    platform_name="macOS ARM64"
    checksum_command="shasum -a 256 -c SHA256SUMS"
    quarantine_command="xattr -d com.apple.quarantine sqln 2>/dev/null || true"
    ;;
  *) echo "unsupported internal artifact target: $SQLN_ARTIFACT_TARGET" >&2; exit 2 ;;
esac

{
  printf 'Sqlana %s CLI installation (%s)\n\n' "$SQLN_RELEASE_CHANNEL" "$platform_name"
  printf '  %s\n' "$checksum_command"
  if [ -n "$quarantine_command" ]; then
    printf '  %s\n' "$quarantine_command"
  fi
  printf '  sudo mkdir -p /usr/local/bin\n'
  printf '  sudo install -m 0755 sqln /usr/local/bin/sqln\n'
  printf '  sqln setup\n'
  printf '  sqln --version\n'
  if [ -n "$quarantine_command" ]; then
    printf '\nThe quarantine workaround is only for trusted internal dev artifacts.\n'
    printf 'Production macOS releases should use Developer ID signing and Apple notarization.\n'
  fi
} > "$package_dir/INSTALL.txt"

(
  cd "$package_dir"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum sqln > SHA256SUMS
  else
    shasum -a 256 sqln > SHA256SUMS
  fi
)
tar -C "$package_dir" -czf "$archive" sqln BUILD-INFO.txt INSTALL.txt SHA256SUMS
printf 'built %s\n' "$archive"
