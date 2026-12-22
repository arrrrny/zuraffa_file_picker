# Bug Assessment: master CI red on zuraffa_file_picker

- **Slug**: ci-master-red
- **Created**: 2026-12-22
- **Source**: https://github.com/arrrrny/zuraffa_file_picker/issues/20
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

> ## Summary
> Restore green `master` `CI` on `arrrrny/zuraffa_file_picker`.
>
> ## Verified Failing `master` Jobs (`CI`)
> - `Coverage (adopted floor)` -> `Coverage (floor measured on the Linux runner)`
> - `Proof + TDD evidence` -> `TDD evidence for this branch`
> - `Federated plugin gate / manifest` -> `Run dart run zuraffa_ci:zci manifest-check --profile federated-plugin`
> - `Mutation gate (push baseline) / diff` -> `Sweep the changed scope`, `Grade the sweep`

Read against run [50742127993](https://github.com/arrrrny/zuraffa_file_picker/actions/runs/50742127993) on `master` at `ad73cdb`.

## Symptom

Four `CI` jobs are red on `master`, from four independent causes: a stale
README version, a branch audit with no branch to audit, a committed
`dependency_overrides` block, and a mutation sweep whose root test command has
no root suite. Expected: every `CI` job green on `master`.

## Reproduction

1. `gh run view 50742127993 --repo arrrrny/zuraffa_file_picker --log-failed`
2. Read the four failing jobs:
   - `Coverage`: `test/fleet_consistency_test.dart: README install guide shows the fleet version (FR-9)` — `Expected: contains 'zuraffa_file_picker: ^8.0.0-dev.58'`, README says `^8.0.0-dev.51`.
   - `Proof + TDD evidence`: `zfa tdd verify audited 0 lib files across every member - a vacuous pass is not evidence` (push to `master`: `base="origin/master"` is the pushed commit).
   - `Federated plugin gate / manifest`: `pubspec.yaml: remove committed dependency_overrides: before merging`.
   - `Mutation gate / diff`: `FAILED: Command: "dart test -j 2"` / `No test files were passed and the default "test/" directory doesn't exist`, then `no mutation report … (the change reaches the mutation scope, so its evidence is owed)`.

## Suspected Code Paths

- `README.md:44-49` — install snippet still pins `8.0.0-dev.51`.
- `.github/workflows/ci.yml` (`TDD evidence for this branch`) — base and guard.
- `pubspec.yaml:28-33` — committed `dependency_overrides: xml: 7.1.0`.
- `.github/workflows/ci.yml` / `.github/workflows/mutation.yml` (`auto-scope: true`, `auto-workspace: true`) plus the workspace root having no `test/`.
- `packages/zuraffa_file_picker/test/fleet_consistency_test.dart` — codifies the mutation workflow's `auto-scope` shape.

## Root Cause Hypothesis

High confidence. (1) The mono version moved to `8.0.0-dev.58` without the
README install guide. (2) The TDD step diffs `origin/master..HEAD`; on a push
to `master` that range is empty, so every member audits 0 files and the
vacuous-pass guard fails. (3) `zci manifest-check --profile federated-plugin`
bans committed `dependency_overrides`. (4) `--auto-scope --auto-workspace`
emits a manifest with ONE root `<command>dart test -j 2</command>`; the root
package has no `test/` directory, and `mutation_test` has no `<package>`
routing, so the sweep cannot even establish its baseline. `zci workspace all`
fails the same root-suite hole (`workspace: zuraffa_file_picker_workspace
(.): dart test -j 2` → exit 65).

## Proposed Remediation

**Preferred**: update the README to the fleet version; audit TDD evidence only
where a branch exists and only when the diff touches `lib/`; drop the committed
override; give the workspace root a real `test/` suite; run the mutation gate
from the curated `mutation-scope.xml` (one file, one package command) instead
of `--auto-scope`, and update the fleet-consistency assertion that pinned the
unusable auto-scope shape.

**Files likely to change**:
- `README.md`
- `pubspec.yaml`
- `.github/workflows/ci.yml`
- `.github/workflows/mutation.yml`
- `test/workspace_contract_test.dart` (new)
- `packages/zuraffa_file_picker/test/fleet_consistency_test.dart`

**Tests to add or update**:
- A root workspace-contract suite (members exist and resolve, mono version,
  mutation scope paths).
- The fleet-consistency test's mutation workflow expectations.

## Risks & Considerations

- Removing the `xml` override changes resolution; the committed lock is not
  tracked, so CI resolves fresh. `zci manifest-check` passes locally after the
  removal and the suites are green.
- The curated mutation scope covers one domain file; the auto-scope sweep
  covered more files but could never kill their mutants.

## Open Questions

None.
