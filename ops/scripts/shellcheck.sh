#!/usr/bin/env bash
#
# Lint every tracked shell script, at one severity, from one definition.
#
# (That first line does not open with the linter's own name on purpose. Any
# comment whose first word is `shellcheck` is parsed as a DIRECTIVE, so a prose
# one fails to parse and this file reports two errors against itself.)
#
# ## Why a script rather than a CI step
#
# A lint that only exists inside a workflow file is a lint developers meet for
# the first time in a red pull request. This runs identically on a laptop and in
# CI: same file list, same severity, same exclusions. CI calls this; it does not
# restate it.
#
# ## Why `-S warning` and not `-S info`
#
# MEASURED 2026-08-26 with `koalaman/shellcheck:stable` across every tracked
# `.sh`: 18 findings at `warning`, of which ONE was real -- an `rm -rf
# "$ROOT/$DIR"` in `test/loop_scenario_oracle_test.sh` where an empty `ROOT`
# would have targeted an absolute path outside the repository. At `info` there
# are 99, mostly SC2086 and SC2016, and many of them deliberate. Gating on 99
# findings that are 98% noise trains everyone to ignore the gate.
#
# Eighteen findings across ~7000 lines is a clean codebase, which is the
# argument for gating rather than against it: it costs nothing today and catches
# the next one.
#
# ## What this does not replace
#
# `test/shell_lint_test.sh` covers two idioms shellcheck does not flag, and both
# were found here by writing something that used them and watching it lie:
# `cmd | grep -q PAT` under `pipefail` reporting a match as a non-match via
# SIGPIPE at 141, and `stat -f '%...'` probed before `stat -c`, which on GNU
# coreutils prints a filesystem paragraph and then has the real mode appended by
# the fallback. Neither was flagged by the linter this script runs, and that
# linter found nothing the bespoke one did. They are complementary, which is the
# argument for both.
#
# Usage:
#   ops/scripts/shellcheck.sh              every tracked .sh, at $SEVERITY
#   ops/scripts/shellcheck.sh path...      only those files
#   SEVERITY=info ops/scripts/shellcheck.sh
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 1

SEVERITY=${SEVERITY:-warning}
IMAGE=${SHELLCHECK_IMAGE:-koalaman/shellcheck:stable}

# ⚠️ `git ls-files`, not `find`. `find` walks `deps/`, `_build/` and
# `node_modules/`, which together hold far more shell than this repository
# writes, and none of it is ours to fix. Tracked files are exactly the ones a
# reviewer can be asked about.
#
# `-z` and `xargs -0`, because a path with a space in it would otherwise arrive
# as two paths and shellcheck would report both as missing.
#
# ⚠️ `docs/legacy/` is excluded, and this is the only exclusion. It holds a
# frozen copy of third-party Spec Kit tooling that we do not maintain and are
# removing; editing it would fork someone else's code to satisfy our linter.
# The count of what was skipped is PRINTED on every run, because an exclusion
# that grows quietly is how a clean lint stops meaning anything.
EXCLUDE=':(exclude)docs/legacy/*'

files() {
  if [ $# -gt 0 ]; then
    printf '%s\n' "$@"
  else
    git ls-files -z -- '*.sh' "$EXCLUDE" | tr '\0' '\n'
  fi
}

list=$( files "$@" )
if [ -z "$list" ]; then
  echo "no shell scripts to check" >&2
  exit 1
fi
count=$( printf '%s\n' "$list" | wc -l | tr -d ' ' )

skipped=0
if [ $# -eq 0 ]; then
  all=$( git ls-files -- '*.sh' | wc -l | tr -d ' ' )
  skipped=$(( all - count ))
fi

[ "$skipped" -gt 0 ] && printf '>> %s tracked script(s) excluded: docs/legacy\n' "$skipped"

# The local binary wins when it is there. Docker is the fallback rather than the
# default because pulling an image on every laptop run is slower than the check.
if command -v shellcheck >/dev/null 2>&1; then
  printf '>> shellcheck %s, severity=%s, %s files\n' \
    "$(shellcheck --version | awk '/^version:/ {print $2}')" "$SEVERITY" "$count"
  # shellcheck disable=SC2086
  printf '%s\n' "$list" | tr '\n' '\0' | xargs -0 shellcheck -S "$SEVERITY" -x
  rc=$?
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  printf '>> shellcheck via %s, severity=%s, %s files\n' "$IMAGE" "$SEVERITY" "$count"
  # `-x` follows sourced files, so the container needs the whole repository
  # mounted rather than the listed files copied in.
  printf '%s\n' "$list" | tr '\n' '\0' \
    | xargs -0 docker run --rm -v "$PWD:/mnt" -w /mnt "$IMAGE" -S "$SEVERITY" -x
  rc=$?
else
  # ⚠️ Exit 2, not 0. A linter that cannot run is not a clean lint, and a CI job
  # that silently skips is worse than no job because the badge stays green.
  echo "!! neither shellcheck nor a running docker daemon is available" >&2
  echo "   brew install shellcheck, or start Docker" >&2
  exit 2
fi

[ $rc -eq 0 ] && printf '   clean\n'
exit $rc
