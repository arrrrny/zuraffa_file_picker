#!/bin/sh
# Print the changed hand-written lib/ sources between <base> and [head].
#
# The CI TDD-evidence step owes an audit only when lib behaviour changed.
# Generated sources are not behaviour -- `zfa tdd verify` audits none of them --
# so a Zorphy regeneration-only diff must print nothing. Counting it as
# behaviour reddened master through the step's vacuous-pass guard
# (run 51293869900).
#
# Usage: scripts/changed-lib-files.sh <base> [head]
# Exit 0 with the changed files (one per line, possibly none); non-zero when
# git cannot produce the diff (the caller reports that as a CI error).
set -eu
base="${1:?usage: changed-lib-files.sh <base> [head]}"
head="${2:-HEAD}"

changed="$(git diff --name-only "$base" "$head")"
printf '%s\n' "$changed" \
  | grep -vE '\.(g|zorphy|freezed|mocks|gr)\.dart$' \
  | grep -E '(^|/)lib/' || true
