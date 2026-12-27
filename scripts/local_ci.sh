#!/usr/bin/env bash
# local_ci.sh — run THIS repo's CI gate locally through the standardized
# zuraffa_ci engine (pin ^1.5.7).
#
# Why: the repo is standardized onto the zuraffa_ci local + hosted CI contract
# (issue #26). The engine is scripts/zci_engine.sh, the canonical zuraffa_ci
# guard: it activates a zuraffa_ci satisfying ZURAFFA_CI_VERSION and fails with
# the remedy instead of running a stranger. This adapter only pins the version,
# guards, and delegates — there is no second copy of the gate to drift from.
#
# Usage (all flags pass through to `zuraffa_ci:local_ci`):
#   ./scripts/local_ci.sh                  run the gate (every job, in order)
#   ./scripts/local_ci.sh --dry-run        print the standardized job plan, run nothing
#   ./scripts/local_ci.sh --plan           alias for --dry-run
#   ./scripts/local_ci.sh --job <id>       run one job (by job id)
#   ... see `zuraffa_ci:local_ci --help`
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=zci_engine.sh
. "$here/zci_engine.sh"

# The repo's engine pin: the standardized zuraffa_ci contract (^1.5.7).
export ZURAFFA_CI_VERSION="${ZURAFFA_CI_VERSION:-^1.5.7}"

# Ensure a satisfying engine is active (activating the pin when the activated
# one does not satisfy it); exit 2 with the remedy on failure instead of
# running a non-conforming engine.
zci_engine_guard || exit 2

exec dart run zuraffa_ci:local_ci "$@"
