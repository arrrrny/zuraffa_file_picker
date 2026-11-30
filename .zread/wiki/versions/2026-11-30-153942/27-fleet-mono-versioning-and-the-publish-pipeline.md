This page details how the `zuraffa_file_picker` monorepo maintains **lockstep semantic versioning** across all five federated packages and orchestrates atomic releases to `pub.dev`. It is written for intermediate-level developers who need to cut a fleet release, understand how `pubspec.yaml` constraints and changelogs stay synchronized, or troubleshoot publish-time validation and propagation delays. The architectural foundations of the five-package split are covered in [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities), while the automated test suites that guard release invariants are detailed in [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members).

## Why the Fleet Shares a Single Version Number
In a conventional multi-package repository, each package evolves on its own semantic version track, forcing application developers to consult a compatibility matrix when combining an app-facing library with platform-specific adapters. The `zuraffa_file_picker` repository rejects that model in favor of **fleet mono-versioning**: every package in the repository—and across the broader Zuraffa ecosystem—carries the exact same `X.Y.Z` version number (currently `7.6.1`). Because the platform interface (`zuraffa_file_picker_platform_interface`) and the three operating-system implementations (`zuraffa_file_picker_android`, `zuraffa_file_picker_ios`, `zuraffa_file_picker_macos`) declare hosted caret constraints (`^X.Y.Z`) against the core `zuraffa_file_picker` package, advancing all five packages in lockstep guarantees that a consumer installing `zuraffa_file_picker: ^X.Y.Z` alongside any subset of platform adapters never encounters an unsatisfiable transitive version intersection.
Sources: [PUBLISH.md](PUBLISH.md#L5-L14), [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L6-L16), [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L22-L26)

Mono-versioning also synchronizes the fleet's external framework dependency (`zuraffa: ^X.Y.Z`), developer documentation, and changelog headers. Whenever the fleet version is bumped—either independently or via the ecosystem-wide `update_fleet.sh` script—the root `README.md` installation snippet must be updated to match `^X.Y.Z` in the same change. Enforcing this alignment prevents documentation drift where users copy an outdated version constraint from the README while installing newer platform binaries.
Sources: [PUBLISH.md](PUBLISH.md#L36-L39), [README.md](README.md#L40-L50)

The following diagram illustrates the relationship between the mono-versioned packages, their internal caret constraints, and the external `pub.dev` registry during a fleet release:

```mermaid
graph TD
    Dev["Consumer App pubspec.yaml<br/>zuraffa_file_picker: ^X.Y.Z<br/>+ target OS adapters: ^X.Y.Z"]
    Core["zuraffa_file_picker (7.6.1)<br/>Pure Dart Facade"]
    PI["zuraffa_file_picker_platform_interface (7.6.1)<br/>MethodChannel Contract"]
    Android["zuraffa_file_picker_android (7.6.1)"]
    iOS["zuraffa_file_picker_ios (7.6.1)"]
    MacOS["zuraffa_file_picker_macos (7.6.1)"]
    Zuraffa["zuraffa (^7.6.1)"]
    PubDev[("pub.dev Hosted Registry")]

    Dev -->|Hosted ^7.6.1| Core
    Dev -.->|Hosted ^7.6.1| Android
    Dev -.->|Hosted ^7.6.1| iOS
    Dev -.->|Hosted ^7.6.1| MacOS

    Core -->|Hosted ^7.6.1| Zuraffa
    PI -->|Hosted ^7.6.1| Core
    Android -->|Hosted ^7.6.1| Core
    Android -->|Hosted ^7.6.1| PI
    iOS -->|Hosted ^7.6.1| Core
    iOS -->|Hosted ^7.6.1| PI
    MacOS -->|Hosted ^7.6.1| Core
    MacOS -->|Hosted ^7.6.1| PI

    Core -.->|Published 1st| PubDev
    PI -.->|Published 2nd| PubDev
    Android -.->|Published 3rd| PubDev
    iOS -.->|Published 4th| PubDev
    MacOS -.->|Published 5th| PubDev
```

## Dependency Constraints and Override Policies Across the Fleet
Every package in `packages/` adheres to a strict `pubspec.yaml` structure designed so that the repository can be cloned and tested in isolation without sibling path overrides, while still allowing local development flexibility. The table below summarizes the version, dependency constraints, and override rules across all five published members and the unpublished demonstrator application.

| Package / Directory | Version | Internal & Framework Constraints | `dependency_overrides` | Published to `pub.dev`? |
| :--- | :--- | :--- | :--- | :--- |
| `packages/zuraffa_file_picker` | `7.6.1` | `zuraffa: ^7.6.1` | `xml: 7.1.0` | Yes (1st in order) |
| `packages/zuraffa_file_picker_platform_interface` | `7.6.1` | `zuraffa_file_picker: ^7.6.1` | `xml: 7.1.0` | Yes (2nd in order) |
| `packages/zuraffa_file_picker_android` | `7.6.1` | `zuraffa_file_picker: ^7.6.1`<br/>`zuraffa_file_picker_platform_interface: ^7.6.1` | `xml: 7.1.0` | Yes (3rd in order) |
| `packages/zuraffa_file_picker_ios` | `7.6.1` | `zuraffa_file_picker: ^7.6.1`<br/>`zuraffa_file_picker_platform_interface: ^7.6.1` | `xml: 7.1.0` | Yes (4th in order) |
| `packages/zuraffa_file_picker_macos` | `7.6.1` | `zuraffa_file_picker: ^7.6.1`<br/>`zuraffa_file_picker_platform_interface: ^7.6.1` | `xml: 7.1.0` | Yes (5th in order) |
| `packages/zuraffa_file_picker/example` | `7.6.1` | All 5 sibling packages at `^7.6.1`<br/>`zuraffa: ^7.6.1` | `xml: 7.1.0` | No (`publish_to: 'none'`) |

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L1-L37), [pubspec.yaml](packages/zuraffa_file_picker_platform_interface/pubspec.yaml#L1-L29), [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L1-L34), [pubspec.yaml](packages/zuraffa_file_picker_ios/pubspec.yaml#L1-L33), [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L1-L33), [pubspec.yaml](packages/zuraffa_file_picker/example/pubspec.yaml#L1-L36)

Two critical rules govern `pubspec.yaml` hygiene across the fleet. First, **sibling `path:` overrides must never be committed**. In earlier monorepo layouts, relative path overrides pointing to sibling checkouts (such as `../zuraffa/...`) were used for local development, but because the Dart `pub` tool does **not** strip `dependency_overrides` when building a package archive, committing relative `path:` stanzas poisons the published artifact and breaks `pub get` on CI or any fresh clone where those sibling directories do not exist. Any developer needing local path overrides should place them in a gitignored `pubspec_overrides.yaml`. Second, the fleet commits a single `dependency_overrides: xml: 7.1.0` stanza across all packages to force resolution to `xml 7.1.0` even if a transitive dependency attempts to pull an older `xml 6.x` release.
Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L33-L36), [pubspec.yaml](packages/zuraffa_file_picker_platform_interface/pubspec.yaml#L19-L25), [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L1-L6)

## Pre-Release Guardrails: The Fleet Consistency Contract and CI Dry-Run
Before any release script runs, the repository enforces six structural invariants through `packages/zuraffa_file_picker/test/fleet_consistency_test.dart` (modeled after Spec 1205 FR-7, FR-8, FR-9, and FR-11) and the GitHub Actions matrix in `.github/workflows/test.yml`. Because `zuraffa_file_picker` has no active consuming application in-tree, CI serves as the primary gate that prevents invalid package combinations from reaching `pub.dev`.

| Invariant | Verification Mechanism | Failure Mode Prevented |
| :--- | :--- | :--- |
| **Mono-version parity (FR-11)** | `fleet_consistency_test.dart` asserts all 5 `pubspec.yaml` files declare the exact same `version:` string. | Partial version bumps where an OS adapter lags behind the core facade. |
| **Core `zuraffa` pin alignment (FR-11)** | Asserts `zuraffa: ^<version>` in `zuraffa_file_picker/pubspec.yaml` matches the fleet mono version. | Resolving against an incompatible major/minor of the Zuraffa framework. |
| **README snippet & cold-read parity (FR-9)** | Checks that root `README.md` contains `zuraffa_file_picker: ^<version>`, `## Platform support`, and `## Adoption status`. | Stale installation instructions or missing onboarding documentation. |
| **Member CHANGELOG header (FR-8)** | Verifies every `packages/<member>/CHANGELOG.md` contains `## <version>`. | `pub publish --dry-run` validation failure due to a missing version header. |
| **CI matrix coverage (FR-7)** | Asserts `.github/workflows/test.yml` explicitly names all 5 federated members. | A new or existing federated package silently bypassing CI checks. |
| **No external `path:` dependencies** | Scans all 5 member `pubspec.yaml` files and `example/pubspec.yaml` to ensure no `path:` resolves outside the repo root. | Unresolvable package archives or broken CI checkouts. |

Sources: [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L39-L138), [test.yml](.github/workflows/test.yml#L22-L76)

In addition to `dart analyze` and `dart test` / `flutter test`, the CI workflow executes `dart pub publish --dry-run` (for the pure-Dart core package) and `flutter pub publish --dry-run` (for the four Flutter packages) on every push and pull request. Running the exact same gate locally via `./scripts/local_ci.sh` before cutting a release branch guarantees that `scripts/publish.sh` will not abort midway through a fleet upload due to a `pana` scoring or changelog validation error.
Sources: [test.yml](.github/workflows/test.yml#L62-L75), [local_ci.sh](scripts/local_ci.sh#L1-L12)

## The Four-Stage Publish Pipeline
Releasing a new version of the `zuraffa_file_picker` fleet follows a deterministic four-stage sequence of shell scripts in `scripts/`, moving from an isolated `publish-<version>` branch through sequential `pub.dev` uploads and back to `master` with a matching Git tag. The diagram below traces the exact commands, state transitions, and failure guards across the pipeline.

```mermaid
flowchart TD
    Start(["1. Author Release Notes"]) --> RootChangelog["Prepend ## <version> entry<br/>to root CHANGELOG.md"]
    RootChangelog --> Prep["2. Run ./scripts/prepare_for_publish.sh <version>"]
    Prep --> CheckSemver{"Valid X.Y.Z<br/>and clean git tree?"}
    CheckSemver -->|No| Abort1["Exit 1"]
    CheckSemver -->|Yes| Branch["Create branch publish-<version><br/>Bump 5 pubspecs to <version> & ^<version><br/>Propagate CHANGELOG entry to 5 packages<br/>Commit 'Prepare for publishing version <version>'"]
    Branch --> Push["3a. git push origin publish-<version><br/>(Verify CI / local_ci.sh passes)"]
    Push --> Publish["3b. Run bash scripts/publish.sh"]
    Publish --> Loop["Iterate in dependency order:<br/>1. zuraffa_file_picker<br/>2. zuraffa_file_picker_platform_interface<br/>3. zuraffa_file_picker_android<br/>4. zuraffa_file_picker_ios<br/>5. zuraffa_file_picker_macos"]
    Loop --> CheckPub{"Already on pub.dev?"}
    CheckPub -->|Yes| NextPkg["Skip to next package"]
    CheckPub -->|No| DryRun["dart pub publish --dry-run"]
    DryRun --> Upload["dart pub publish --force"]
    Upload --> Wait["Poll pub.dev API every 10s<br/>(up to 30 retries / 5 mins)<br/>Wait for version propagation"]
    Wait --> NextPkg
    NextPkg --> AllDone{"All 5 published?"}
    AllDone -->|No| Loop
    AllDone -->|Yes| Merge["4. Run bash scripts/push_to_master.sh -f"]
    Merge --> Tag["Checkout master -> merge --no-ff<br/>Tag <version> -> push origin master --tags<br/>Delete local & remote publish-<version>"]
    Tag --> Finish(["Release Complete"])
```

### Stage 1: Authoring the Root Changelog Entry
Every release begins in the root `CHANGELOG.md`. The operator writes the release notes as a `## <version>` entry at the very top of the file (above any `## Unreleased` or prior version sections). Placing the entry at the top allows Stage 2's `awk` extractor to cleanly isolate the block from `## <version>` up to the next `## ` heading. Historically, skipping this step or forgetting to propagate the root changelog into individual package changelogs caused `pub publish --dry-run` to emit validation warnings across the fleet.
Sources: [PUBLISH.md](PUBLISH.md#L23-L29), [CHANGELOG.md](CHANGELOG.md#L1-L8), [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L36-L46)

### Stage 2: Preparing the Release Branch (`prepare_for_publish.sh`)
Once the root `CHANGELOG.md` is updated, running `./scripts/prepare_for_publish.sh <version>` (or passing no argument to read the current version from `packages/zuraffa_file_picker/pubspec.yaml`) automates branch creation and fleet-wide version alignment:
1. **Semver & Clean-Tree Check**: Validates that `<version>` matches `^[0-9]+\.[0-9]+\.[0-9]+$` and aborts if `git diff --quiet` detects uncommitted changes.
2. **Branch Creation**: Creates and checks out `publish-<version>`.
3. **Manifest & Constraint Bump**: Iterates over all five packages (`zuraffa_file_picker`, `zuraffa_file_picker_platform_interface`, `zuraffa_file_picker_android`, `zuraffa_file_picker_ios`, `zuraffa_file_picker_macos`), rewriting `version: <version>` and updating in-family dependency lines (`zuraffa_file_picker: ^<version>` and `zuraffa_file_picker_platform_interface: ^<version>`).
4. **Changelog Propagation**: Extracts the `## <version>` section from the root `CHANGELOG.md` and prepends it to each `packages/<pkg>/CHANGELOG.md` that does not already contain `## <version>`.
5. **Commit**: Stages all changes and commits `Prepare for publishing version <version>` on `publish-<version>`.

Sources: [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L1-L57), [PUBLISH.md](PUBLISH.md#L16-L21)

### Stage 3: Sequential Upload and Pub.dev Propagation (`publish.sh`)
After pushing the branch (`git push origin publish-<version>`), the operator runs `bash scripts/publish.sh`. Because `zuraffa_file_picker_platform_interface` and the three platform adapters declare `zuraffa_file_picker` as a **hosted** dependency (`^<version>`), `pub.dev` will reject any attempt to publish a dependent package before the core package version exists in the registry. `scripts/publish.sh` enforces strict topological publication order:

1. `zuraffa_file_picker`
2. `zuraffa_file_picker_platform_interface`
3. `zuraffa_file_picker_android`
4. `zuraffa_file_picker_ios`
5. `zuraffa_file_picker_macos`

For each package, the script checks `https://pub.dev/api/packages/<pkg>` to see if `<version>` is already published (making re-runs idempotent if a network hiccup occurs after some packages have uploaded). If not yet published, it runs `dart pub publish --dry-run` followed by `dart pub publish --force`. Crucially, after each successful upload, the script polls the `pub.dev` REST API every 10 seconds for up to 30 attempts (5 minutes total) until the new version propagates to `pub.dev`'s index before advancing to the next package in the list.
Sources: [publish.sh](scripts/publish.sh#L1-L31), [PUBLISH.md](PUBLISH.md#L19-L20)

### Stage 4: Merging, Tagging, and Branch Cleanup (`push_to_master.sh`)
Once all five packages are live on `pub.dev`, running `bash scripts/push_to_master.sh -f` finalizes the release on GitHub:
1. Locates the active `publish-*` branch and extracts `VERSION` from its name.
2. Verifies that `publish-<version>` has commits ahead of `master` (`git rev-list master..$BRANCH`).
3. Checks out `master` and performs an explicit no-fast-forward merge (`git merge --no-ff "$BRANCH" -m "Merge publish-$VERSION into master"`).
4. Creates a lightweight Git tag `<version>` and pushes `master` along with `--tags` to `origin`.
5. Deletes both the local `publish-<version>` branch (`git branch -d`) and the remote branch (`git push origin --delete`).

Sources: [push_to_master.sh](scripts/push_to_master.sh#L1-L24), [PUBLISH.md](PUBLISH.md#L20-L21)

## Why No Post-Publish Restoration Step Is Needed
Many federated monorepos that rely on temporary sibling `path:` overrides during local development require a post-publish script to swap `path:` stanzas back to hosted `^<version>` constraints. `zuraffa_file_picker` eliminates that entire class of errors by keeping `pubspec.yaml` files in their **publishable hosted-constraint state at all times**. As documented in `scripts/restore_dev_setup.sh` and `PUBLISH.md`, local sibling overrides (if used at all) live in untracked `pubspec_overrides.yaml` files or are ignored by `pub` during packaging, meaning the repository publishes directly from its committed state without any post-publish conversion step.
Sources: [restore_dev_setup.sh](scripts/restore_dev_setup.sh#L1-L7), [PUBLISH.md](PUBLISH.md#L21-L21)

## Operational Reference and Troubleshooting
The table below maps common release scenarios to the exact safeguard or script behavior that handles them.

| Scenario | Mechanism & Behavior | Reference Script / Test |
| :--- | :--- | :--- |
| **Uncommitted changes in working tree** | `prepare_for_publish.sh` runs `git diff --quiet` and exits with code 1 before creating a branch. | `prepare_for_publish.sh` |
| **Non-semver version argument (e.g. `7.6`)** | Rejected by regex `^[0-9]+\.[0-9]+\.[0-9]+$` before any files are modified. | `prepare_for_publish.sh` |
| **Root `CHANGELOG.md` lacks `## <version>`** | `prepare_for_publish.sh` falls back to generating a minimal entry from `git log -1 --pretty=%s`. | `prepare_for_publish.sh` |
| **Partial publish failure (e.g., timeout on iOS)** | Re-running `scripts/publish.sh` detects already-published versions via `pub.dev` API and resumes at the first unpublished package. | `publish.sh` |
| **Dependent publishes before core propagates** | `publish.sh` polls `https://pub.dev/api/packages/<pkg>` in a 30-iteration loop (10s sleep) after each upload. | `publish.sh` |
| **Accidental manual PR merge on GitHub** | Fleet rules prohibit manual PR merges; pull requests must pass through the `forklift` review-fix-merge pool before release preparation begins. | `AGENTS.md` |

Sources: [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L9-L25), [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L39-L51), [publish.sh](scripts/publish.sh#L12-L29), [AGENTS.md](AGENTS.md#L39-L62)

## Where to Go Next
Now that you understand how mono-versioning and the publish pipeline keep the five packages synchronized on `pub.dev`, continue with the remaining governance pages in the catalog:
- [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members) — Explore how `fleet_consistency_test.dart` and per-member test suites validate the repository before every release.
- [Spec-Driven Development Records and Repository Conventions](28-spec-driven-development-records-and-repository-conventions) — Review the `specs/` directory structure and functional requirement numbering referenced by the fleet consistency contract.
- [Local CI Runner and Fleet Agent Working Rules](29-local-ci-runner-and-fleet-agent-working-rules) — Learn how `scripts/local_ci.sh` reproduces the GitHub Actions workflow locally and how agent tasks are governed.
- [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities) — Revisit the structural boundaries and dependency rules across the five federated packages.