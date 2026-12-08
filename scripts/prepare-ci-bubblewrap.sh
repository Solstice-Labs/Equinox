#!/usr/bin/env bash
set -euo pipefail

# Ubuntu's package transaction scans the hosted image's full dpkg database and
# runs post-install hooks. CI needs only the signed-archive payload, so fetch the
# current signed package via apt-get download (which verifies Release.gpg and
# package hashes without hardcoding a transient pool filename) and extract it
# into the ephemeral runner directory.

: "${RUNNER_TEMP:?prepare-ci-bubblewrap requires RUNNER_TEMP}"
: "${GITHUB_PATH:?prepare-ci-bubblewrap requires GITHUB_PATH}"

if [[ "$(uname -s)" != 'Linux' ]]; then
  echo 'prepare-ci-bubblewrap supports only Linux hosted runners' >&2
  exit 1
fi

root="${RUNNER_TEMP}/dsh-bubblewrap"

sudo apt-get update -qq
rm -f "${RUNNER_TEMP}"/bubblewrap_*.deb
(
  cd "$RUNNER_TEMP"
  apt-get download bubblewrap
)
archive="$(find "$RUNNER_TEMP" -maxdepth 1 -name 'bubblewrap_*.deb' | head -n 1)"
if [[ -z "$archive" || ! -f "$archive" ]]; then
  echo 'prepare-ci-bubblewrap: failed to download bubblewrap .deb' >&2
  exit 1
fi

mkdir -p "$root"
dpkg-deb --extract "$archive" "$root"
printf '%s\n' "$root/usr/bin" >> "$GITHUB_PATH"

sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 \
  || echo 'apparmor userns knob absent — the functional probe decides'
"$root/usr/bin/bwrap" --version
"$root/usr/bin/bwrap" --ro-bind / / --dev /dev --unshare-pid --proc /proc --die-with-parent -- true
echo 'bubblewrap functional probe passed'
