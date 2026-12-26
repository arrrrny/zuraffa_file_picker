#!/usr/bin/env bash
# Hermetic tests for scripts/zci_engine.sh — no real `dart`, no network.
#
# A stub `dart` on PATH answers `pub global list` / `pub global activate` /
# `pub global run zuraffa_ci:zci version --satisfies` per the case's state
# file and logs every call, so each test can assert both the guard's verdict
# and whether it activated (or must not have).
#
# Cases (per the review of PR #33):
#   - installed+satisfying  -> guard keeps it, never activates
#   - installed+stale       -> guard activates the pin
#   - not-installed         -> guard activates, then satisfies
#   - activate-failure      -> exit 1 with the remedy on stderr
#   - activate-then-recheck -> exit 1 with the remedy (re-check failed)
#   - probe-less above floor-> kept, never activates
#   - probe-less below floor-> guard activates
#   - upper-only pin        -> floor unreadable: redundant activate, then the
#                             probe judges (documented behavior); with a
#                             probe-capable engine, no activate at all
#   - zci_engine_version_ge : pre-vs-pre, pre-vs-release, field-count and
#                             numeric-identifier ordering, build metadata
#   - zci_engine_floor      : operators incl. the documented exclusive > floor
#
# Run: bash test/zci_engine_test.sh   (exit 0 = all green)
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
engine="$here/scripts/zci_engine.sh"

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }

setup_stub() {
  stub="$(mktemp -d)"
  state="$stub/state"
  calls="$stub/calls.log"
  : > "$state"
  : > "$calls"
  cat > "$stub/dart" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${FAKE_DART_LOG:?}"
state="${FAKE_DART_STATE:?}"
if [ "$1" = "pub" ]; then
  shift
  [ "$1" = "global" ] && shift
  case "$1" in
    list)
      ver="$(sed -n '1p' "$state")"
      [ -n "$ver" ] && printf 'zuraffa_ci %s\n' "$ver"
      ;;
    activate)
      [ "${FAKE_ACTIVATE_EXIT:-0}" -ne 0 ] && exit 1
      printf '%s\n%s\n' "${FAKE_ACTIVATED:-1.5.9}" "${FAKE_AFTER_PROBE:-satisfy}" > "$state"
      ;;
    run)
      # dart pub global run zuraffa_ci:zci version --satisfies <pin>
      shift
      [ "$1" = "zuraffa_ci:zci" ] && shift
      [ "$1" = "version" ] && shift
      [ "$1" = "--satisfies" ] && shift
      mode="$(sed -n '2p' "$state")"
      case "$mode" in
        satisfy) exit 0 ;;
        fail) exit 1 ;;
        *) exit 2 ;;
      esac
      ;;
  esac
  exit 0
fi
exit 0
STUB
  chmod +x "$stub/dart"
  export FAKE_DART_STATE="$state" FAKE_DART_LOG="$calls"
  export PATH="$stub:$PATH"
}

# state <installed-version-or-empty> <probe-mode: satisfy|fail|probe-less>
set_state() {
  printf '%s\n%s\n' "$1" "$2" > "$state"
}

# guard_run [pin] — runs zci_engine_guard; sets GUARD_RC / GUARD_ERR.
guard_run() {
  export ZURAFFA_CI_VERSION="${1:-^1.5.7}"
  GUARD_RC=0
  GUARD_ERR="$( . "$engine"; zci_engine_guard 2>&1 >/dev/null )" || GUARD_RC=$?
}

activated_count() { grep -c '^pub global activate' "$calls" 2>/dev/null || true; }

stub_reset() {
  : > "$calls"
}

# ---------- zci_engine_version_ge (direct) ----------
ge() {  # ge A B -> 0 when A >= B
  ( . "$engine"; zci_engine_version_ge "$1" "$2" )
}

ge_case() {  # ge_case <desc> <a> <b> <expected-rc>
  local desc="$1" a="$2" b="$3" want="$4" rc=0
  ge "$a" "$b" || rc=$?
  if [ "$rc" -eq "$want" ]; then ok "version_ge $a >= $b (rc=$rc)"; else bad "version_ge $a >= $b: want rc=$want got rc=$rc"; fi
}

ge_case "pre.1 < pre.2 (the reported bug)"            "1.5.7-dev.1" "1.5.7-dev.2" 1
ge_case "pre.2 > pre.1"                                "1.5.7-dev.2" "1.5.7-dev.1" 0
ge_case "pre.10 > pre.9 (numeric, not lexical)"        "1.5.7-dev.10" "1.5.7-dev.9" 0
ge_case "pre vs release: pre < release"                "1.5.7-dev.2" "1.5.7" 1
ge_case "release vs pre: release > pre"                "1.5.7" "1.5.7-dev.2" 0
ge_case "identical pre-releases are ge"                "1.5.7-dev.2" "1.5.7-dev.2" 0
ge_case "alpha < beta"                                 "1.5.7-alpha" "1.5.7-beta" 1
ge_case "alpha.1 < alpha.2"                            "1.5.7-alpha.1" "1.5.7-alpha.2" 1
ge_case "alpha < alpha.1 (fewer fields rank lower)"    "1.5.7-alpha" "1.5.7-alpha.1" 1
ge_case "numeric id < alphanumeric id"                  "1.5.7-1" "1.5.7-alpha" 1
ge_case "alpha.beta < beta"                            "1.5.7-alpha.beta" "1.5.7-beta" 1
ge_case "build metadata ignored: equal"                 "1.5.7+build.1" "1.5.7" 0
ge_case "build metadata ignored: pre < pre"             "1.5.7-dev.1+x" "1.5.7-dev.2+y" 1
ge_case "core 1.5.8 >= 1.5.7"                          "1.5.8" "1.5.7" 0
ge_case "core 1.5.6 < 1.5.7"                           "1.5.6" "1.5.7" 1

# ---------- zci_engine_floor (direct) ----------
floor_case() {  # floor_case <desc> <pin> <expected-output|FAIL>
  local desc="$1" pin="$2" want="$3" out rc=0
  out="$( . "$engine"; zci_engine_floor "$pin" )" || rc=$?
  if [ "$want" = "FAIL" ]; then
    if [ "$rc" -ne 0 ] && [ -z "$out" ]; then ok "floor $pin -> fail"; else bad "floor $pin: want fail, got rc=$rc out='$out'"; fi
  else
    if [ "$rc" -eq 0 ] && [ "$out" = "$want" ]; then ok "floor $pin -> $want"; else bad "floor $pin: want $want, got rc=$rc out='$out'"; fi
  fi
}

floor_case "caret"        "^1.5.7"  "1.5.7"
floor_case "gte"          ">=1.5.7" "1.5.7"
floor_case "tilde"        "~>1.5.7" "1.5.7"
floor_case "exact"        "1.5.7"   "1.5.7"
floor_case "exclusive > maps to inclusive floor (documented)" ">1.5.7" "1.5.7"
floor_case "upper-only has no floor (FAIL)" "<2.0.0"  "FAIL"
floor_case "typo has no floor (FAIL)"       "garbage" "FAIL"

# ---------- zci_engine_guard (integration, stub dart) ----------
setup_stub

guard_case() {  # guard_case <desc> <installed> <probe-mode> <pin> <want-rc> <want-activate-count>
  local desc="$1" installed="$2" mode="$3" pin="$4" want_rc="$5" want_act="$6"
  set_state "$installed" "$mode"
  stub_reset
  guard_run "$pin"
  local acts; acts="$(activated_count)"
  if [ "$GUARD_RC" -eq "$want_rc" ] && [ "$acts" -eq "$want_act" ]; then
    ok "guard: $desc (rc=$GUARD_RC, activates=$acts)"
  else
    bad "guard: $desc — want rc=$want_rc activates=$want_act, got rc=$GUARD_RC activates=$acts; stderr: $GUARD_ERR"
  fi
}

guard_case "installed+satisfying keeps it (no activate)"        "1.5.8" "satisfy"  "^1.5.7" 0 0
guard_case "installed+stale activates the pin"                  "1.5.6" "fail"    "^1.5.7" 0 1
guard_case "not-installed activates then satisfies"             ""      "fail"    "^1.5.7" 0 1
guard_case "probe-less above floor kept (no activate)"          "1.5.9" "probe-less" "^1.5.7" 0 0
guard_case "probe-less below floor activates"                   "1.5.6" "probe-less" "^1.5.7" 0 1
guard_case "upper-only pin, probe-less: redundant activate, then satisfies" "1.5.9" "probe-less" "<2.0.0" 0 1
guard_case "upper-only pin, probe-capable: no activate"         "1.5.9" "satisfy"  "<2.0.0" 0 0

# activate-failure: activation itself exits nonzero, remedy on stderr.
set_state "1.5.6" "fail"
stub_reset
FAKE_ACTIVATE_EXIT=1
export FAKE_ACTIVATE_EXIT
guard_run "^1.5.7"
if [ "$GUARD_RC" -eq 1 ] && printf '%s' "$GUARD_ERR" | grep -q 'dart pub global activate zuraffa_ci \^1.5.7'; then
  ok "guard: activate-failure exits 1 + remedy on stderr"
else
  bad "guard: activate-failure — want rc=1 + remedy, got rc=$GUARD_RC; stderr: $GUARD_ERR"
fi

# activate-then-recheck: activation succeeds but the re-check still fails.
set_state "1.5.6" "fail"
stub_reset
FAKE_ACTIVATE_EXIT=0
export FAKE_ACTIVATE_EXIT
FAKE_AFTER_PROBE=fail
export FAKE_AFTER_PROBE
guard_run "^1.5.7"
if [ "$GUARD_RC" -eq 1 ] && printf '%s' "$GUARD_ERR" | grep -q 'still does not satisfy'; then
  ok "guard: activate-then-recheck failure exits 1 with remedy"
else
  bad "guard: activate-then-recheck — want rc=1 + 'still does not satisfy', got rc=$GUARD_RC; stderr: $GUARD_ERR"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]