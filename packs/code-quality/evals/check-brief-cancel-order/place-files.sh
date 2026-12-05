#!/usr/bin/env bash
# Builds the test repository: the base version is the first commit on main, then the
# change is laid on top, uncommitted, on a branch called "change".
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
cp -R "$here/files/base/." .
git init -q -b main
git add -A
git -c user.name=eval -c user.email=eval@example.com commit -qm "base version"
git switch -q -c change
if [ -d "$here/files/change" ]; then cp -R "$here/files/change/." .; fi
