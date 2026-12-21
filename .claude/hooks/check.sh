#!/bin/bash
# Stop hook: when Swift sources or project.yml have uncommitted changes, build and run the tests.
# Exit 2 sends Claude back with the failures, at most three times in a row per session.
# A state that already passed isn't checked again, so turns that change no code stay fast.
set -u
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" || exit 0
# Cloud sessions run on Linux, where there is no Xcode.
[ -n "${CLAUDE_CODE_REMOTE:-}" ] && exit 0
[ "$(uname)" = Darwin ] || exit 0

PATHS=(NotchOne NotchCLI Shared NotchOneTests project.yml)
session=$(jq -r '.session_id // "none"' 2>/dev/null || echo none)
tries_file="${TMPDIR:-/tmp}/notchone-check-$session"
passed_file=build/.check-passed

if [ -z "$(git status --porcelain -- "${PATHS[@]}")" ]; then
  rm -f "$tries_file"
  exit 0
fi

state=$({
  git diff HEAD -- "${PATHS[@]}"
  git ls-files -z --others --exclude-standard -- "${PATHS[@]}" | xargs -0 shasum 2>/dev/null
} | shasum | cut -d' ' -f1)
if [ "$state" = "$(cat "$passed_file" 2>/dev/null)" ]; then
  rm -f "$tries_file"
  exit 0
fi

tries=$(cat "$tries_file" 2>/dev/null || echo 0)
if [ "$tries" -ge 3 ]; then
  rm -f "$tries_file"
  echo '{"systemMessage": "check.sh: build or tests still fail after 3 tries. Run them before committing."}'
  exit 0
fi

log=$(mktemp)
if xcodegen generate -q >"$log" 2>&1 &&
  timeout 540 xcodebuild -project NotchOne.xcodeproj -scheme NotchOne -derivedDataPath build test >>"$log" 2>&1; then
  mkdir -p build && echo "$state" >"$passed_file"
  rm -f "$tries_file" "$log"
  exit 0
fi

echo $((tries + 1)) >"$tries_file"
{
  echo "Build or tests failed (.claude/hooks/check.sh). Fix them, or tell the user why not:"
  # xcodebuild prints a harmless "failed with exit code 0" line for some compiles.
  failures=$(grep -E "error:|✘|Terminated" "$log" | grep -v "failed with exit code 0" | awk '!seen[$0]++' | head -40)
  if [ -n "$failures" ]; then echo "$failures"; else tail -30 "$log"; fi
} >&2
rm -f "$log"
exit 2
