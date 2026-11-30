This page documents the *record-keeping layer* of `zuraffa_file_picker` rather than its runtime behaviour: the two-tier Spec Kit workspace under `.specify/`, the numbered feature records under `specs/`, the hook pipeline that is supposed to gate implementation, and the repository conventions that are enforced by test code instead of by prose. The central finding is asymmetric and worth stating up front — the tooling is fully installed and configured, the constitution slot is still an unfilled template, and only two of the four planned record artifacts per feature actually exist. What replaced the missing governance layer is a fleet rules file plus an executable consistency suite.

Sources: [constitution.md](.specify/memory/constitution.md#L1-L51), [extensions.yml](.specify/extensions.yml#L1-L57), [create-new-feature.sh](.specify/scripts/bash/create-new-feature.sh#L238-L269)

## Two Record Layers, Two Different Audiences

The repository keeps its development records in two places that answer different questions. `.specify/` is **tooling state**: the installed extension registry, hook wiring, templates, and shell scripts that Spec Kit 0.12.8 uses to scaffold work. `specs/` is the **decision record**: one directory per feature, numbered sequentially, each holding a short `spec.md` that states why the feature exists, which functional requirements it commits to, and which test files verify it. The README points readers at the second layer only, describing `specs/` as "the spec-driven development records", which matches how the two are actually used — the tooling is infrastructure, the specs are the artefact a reviewer reads.

```mermaid
graph TD
    subgraph Tooling[".specify/ — tooling state"]
        REG["extensions/.registry\n7 extensions, source: local"]
        HOOKS["extensions.yml\nhook wiring"]
        TPL["templates/\nspec, plan, tasks, checklist, constitution"]
        SH["scripts/bash/\ncreate-new-feature, setup-plan, setup-tasks"]
        MEM["memory/constitution.md\nUNFILLED TEMPLATE"]
        WF["workflows/speckit\nfull SDD cycle"]
    end
    subgraph Records["specs/ — decision records"]
        S1["001-file-picker-port/spec.md"]
        S2["002-media-source-pick/spec.md"]
    end
    subgraph Code["packages/ — shipped source"]
        P1["zuraffa_file_picker + 4 siblings"]
        T["test/*.dart\nincl. fleet_consistency_test.dart"]
    end
    REG --> HOOKS
    TPL --> S1
    SH --> S1
    SH --> S2
    WF --> HOOKS
    S1 --> P1
    S2 --> P1
    T -.enforces conventions.-> P1
```

Only `spec.md` is committed per feature: neither `001-file-picker-port/` nor `002-media-source-pick/` carries the `plan.md`, `tasks.md`, `research.md`, or `tdd/` subtree that the installed templates and the TDD extension describe. That is a verifiable gap, not an inference — the feature directories contain exactly one file each.

Sources: [README.md](README.md#L88-L93), [spec-template.md](.specify/templates/spec-template.md#L1-L11), [plan-template.md](.specify/templates/plan-template.md#L45-L57), [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L12-L25)

## Anatomy of a Committed Spec Record

Both records follow the same three-section shape — **Why**, **FRs**, **Verification** — and deliberately diverge from the shipped `spec-template.md`, which mandates prioritized user stories with independent-test statements, measurable success criteria (`SC-001`…), and an assumptions section. Neither committed spec has any of those. The replacement is tighter and more auditable: the *Why* section names the upstream issue and the epic or consumer spec that motivates the work, the *FRs* section enumerates numbered requirements in `MUST`-style prose, and *Verification* names the exact test files that discharge each requirement. A reader can therefore walk from any FR to a file path in one step, which is the property the template's success criteria were meant to provide.

| Aspect | `001-file-picker-port` | `002-media-source-pick` |
| --- | --- | --- |
| Motivating issue | zuraffa#674, EPIC zuraffa#214 | zuraffa_file_picker#2, zik_zak spec 1206 |
| Requirement IDs | FR-001 … FR-007 (zero-padded) | FR-1 … FR-5 (unpadded) |
| Subject | Port contract, Zorphy entities, use case, federation, DI | iOS photo-library source, extension parity, cancellation |
| Verification files named | 2 (app package, platform interface) | 4 (adds iOS registration, Swift parse note) |
| Template sections omitted | User Scenarios, Success Criteria, Assumptions | User Scenarios, Success Criteria, Assumptions |

The FR numbering style is inconsistent between the two records — `FR-001` in the first, `FR-1` in the second — and nothing in the repo normalises it, since the consistency suite pins versions and README/CI parity rather than spec formatting.

Sources: [spec.md](specs/001-file-picker-port/spec.md#L1-L40), [spec.md](specs/002-media-source-pick/spec.md#L1-L75), [spec-template.md](.specify/templates/spec-template.md#L11-L132)

## Numbering, Branching, and the Feature Directory

Sequential numbering is a declared setting, not a coincidence: `init-options.json` records `feature_numbering: "sequential"` and `git-config.yml` sets `branch_numbering: sequential` with an empty `branch_template`, meaning the default `{number}-{slug}` form applies. The scaffolding script implements the rule by scanning `specs/` for directories matching `^[0-9]{3,}-`, skipping timestamp-shaped names, taking the maximum, and incrementing — with base-10 forcing so `010` does not become octal 8. The resulting directory name is `specs/<NNN>-<slug>/spec.md`, seeded by copying `spec-template.md`, and the feature is persisted to `.specify/feature.json` for downstream commands.

Two frictions are visible in the actual history. First, `.specify/feature.json` is **not** committed, so any command that resolves the feature must be given `SPECIFY_FEATURE_DIRECTORY` explicitly — the script itself prints the `export` line it wants you to run. Second, the branches that carried this work are `feat/issue-1` and `feat/issue-2`, not `001-…`/`002-…`: the repo drives work from **GitHub issue numbers**, and the spec directory number is assigned independently. The 244-byte branch-name truncation guard in the script is real but has never been exercised here.

| Convention | Declared value | Observed in repository |
| --- | --- | --- |
| Feature numbering | sequential, `%03d` | `001`, `002` |
| Branch template | default `{number}-{slug}` | `feat/issue-1`, `feat/issue-2` |
| Commit style | `fixed` (static messages) | Conventional Commits (`feat:`, `fix:`, `chore(fleet):`, `docs:`) |
| Auto-commit hooks | `default: false` | enabled per-hook in `extensions.yml`, `optional: true` |
| Feature pointer file | `.specify/feature.json` | absent; `SPECIFY_FEATURE_DIRECTORY` required |

Sources: [init-options.json](.specify/init-options.json#L1-L9), [git-config.yml](.specify/extensions/git/git-config.yml#L1-L31), [create-new-feature.sh](.specify/scripts/bash/create-new-feature.sh#L93-L120), [create-new-feature.sh](.specify/scripts/bash/create-new-feature.sh#L200-L269)

## The Hook Pipeline That Gates Implementation

Spec Kit's value here is the hook graph in `extensions.yml`, which wraps every core command in optional git commits and inserts three substantive gates around implementation. The pipeline is worth reading as a flowchart because the ordering is the contract: the TDD test list is derived *after* tasks are generated, and the red-green-refactor loop runs *before* `/speckit.implement` is allowed to write code.

```mermaid
flowchart LR
    A["before_specify\ngit.feature (required)"] --> B["specify"]
    B --> C["after_specify\ngit.commit (optional)"]
    C --> D["plan\n+ before/after commit"]
    D --> E["tasks"]
    E --> F["after_tasks\ntdd.plan (optional)\n→ tdd/test-list.md"]
    F --> G["before_implement"]
    G --> G1["gym.gate (optional)\nopen GYM gate?"]
    G --> G2["tdd.run (REQUIRED)\none failing test at a time"]
    G --> H["implement"]
    H --> I["after_implement\ntdd.verify (optional)\n→ tdd/verification.md"]
```

The one non-optional hook is `tdd.run`, and the extension's own manifest explains why in terms of the failure it prevents: spec-kit only *waits* for a hook whose `optional` flag is false, so an optional pre-hook merely prints its offer while `/speckit.implement` writes the entire feature in the same run. In this repository every hook is nonetheless `optional: true` **except** `tdd.run` and the two `git` hooks (`git.initialize` before constitution, `git.feature` before specify) — the wiring is present and internally consistent, but since neither feature directory carries a `tdd/test-list.md`, the loop has no recorded input to iterate over.

| Hook point | Command | Optional | Effect |
| --- | --- | --- | --- |
| `before_constitution` | `git.initialize` | no | initialise the repository |
| `before_specify` | `git.feature` | no | create the feature branch |
| `before_implement` | `gym.gate` | yes | require a cleared GYM gate |
| `before_implement` | `tdd.run` | **no** | red-green-refactor over every behaviour |
| `after_tasks` | `tdd.plan` | yes | derive `tdd/test-list.md`, reorder tasks |
| `after_implement` | `tdd.verify` | yes | write `tdd/verification.md` audit |
| all other transitions | `git.commit` | yes | checkpoint commit with a static message |

Sources: [extensions.yml](.specify/extensions.yml#L11-L147), [extensions.yml](.specify/extensions.yml#L148-L211), [extension.yml](.specify/extensions/tdd/extension.yml#L35-L54), [workflow.yml](.specify/workflows/speckit/workflow.yml#L42-L78)

## Extension Registry and Artifact Roots

Seven extensions are installed locally and registered against the `kimi` integration, each pinned by a manifest hash in `.specify/extensions/.registry`. The architecturally interesting part is that they partition the record space by *kind of work*, and the triage extension is what enforces the partition: features go to `specs/` through `speckit.specify` and have no assessment artefact, bugs go to `.specify/bugs/<slug>/`, chores to `.specify/chores/<slug>/`, and the extension's description states the invariant flatly — never save bugs or chores as specs. Neither `.specify/bugs/` nor `.specify/chores/` exists in the tree, so all recorded work so far has been feature-shaped.

| Extension | Version | Commands | Artifact root |
| --- | --- | --- | --- |
| `git` | 1.0.0 | feature, validate, remote, initialize, commit | branches, commits |
| `tdd` | 1.1.2 | setup, plan, run, verify | `specs/<feature>/tdd/` |
| `bug` | 1.1.0 | assess, issue, fetch, fix, pr, test | `.specify/bugs/<slug>/` |
| `chore` | 1.0.0 | assess, issue, fetch, implement, pr | `.specify/chores/<slug>/` |
| `gh-triage` | 1.2.0 | triage, feature | delegates; classifies only |
| `gym` | 1.0.0 | init, run, warmup, gate, drop | gate state |
| `spec-stats` | 1.2.0 | report, open, not-green, reconcile, runs | cross-feature stats |

The registry also records the integration contract: `integration.json` and `init-options.json` both pin `kimi` with `script: sh` and `invoke_separator: "-"`, which is why the command names read `speckit.tdd.run` and the scripts under `.specify/scripts/bash/` are the POSIX `sh` variants rather than PowerShell.

Sources: [.registry](.specify/extensions/.registry#L1-L40), [extension.yml](.specify/extensions/gh-triage/extension.yml#L1-L12), [extension.yml](.specify/extensions/bug/extension.yml#L1-L10), [integration.json](.specify/integration.json#L1-L15)

## The Constitution Slot Is Empty — and What Replaced It

`.specify/memory/constitution.md` is the file the plan template's **Constitution Check** gate is supposed to consult before Phase 0 research. In this repository it is still the pristine scaffold: `[PROJECT_NAME]`, `[PRINCIPLE_1_NAME]` through `[PRINCIPLE_5_NAME]`, and a `[CONSTITUTION_VERSION]` footer that was never filled in. The gate is therefore inert — there are no principles to check a plan against, and no plan.md files in which a check would have been recorded anyway.

What actually governs work is `AGENTS.md`, a 279-line file whose first sixteen lines are a marked pointer instructing any agent to load the fleet-level `~/.agents/AGENTS.md` before applying anything below it, with an explicit precedence rule: where the two disagree, the fleet file wins unless the repo file is *more* restrictive. The repo file then carries the hard rules in HTML-comment-delimited blocks, which map cleanly onto the empty constitution slots they functionally occupy.

| Constitution slot (empty) | Functional replacement | Location |
| --- | --- | --- |
| Core Principles | Misfire rule: stop, report upstream, work around, comment | `AGENTS.md` L19–37 |
| Development Workflow | Forklift pool owns the PR: review → fixes → merge | `AGENTS.md` L39–81 |
| Additional Constraints | `locked` status for declared `Depends on:` holds | `AGENTS.md` L83–133 |
| Quality Gates | Local CI runner + test concurrency capped at 2 | `AGENTS.md` L153–237 |
| Versioning & Breaking Changes | Lockfile resolve before release; chore issue for held upgrades | `AGENTS.md` L239–279 |

Two of these rules directly shape how spec records get written. The dependency rule requires the blocker's body and the dependent's `Depends on: owner/repo#123` line to declare ordering, so a minted task is born `locked` rather than being busy-waited. The package-level fix rule forbids patching a defect around in a consumer: a `zuraffa_*` capability lands in the framework package once, and cross-repo spans are expressed as dependencies rather than duplicated fixes.

Sources: [constitution.md](.specify/memory/constitution.md#L1-L51), [plan-template.md](.specify/templates/plan-template.md#L39-L43), [AGENTS.md](AGENTS.md#L1-L16), [AGENTS.md](AGENTS.md#L83-L133)

## Conventions Enforced by Code, Not Prose

The repository's most durable convention is that several of its rules are asserted by a Dart test rather than documented. `fleet_consistency_test.dart` opens by citing its own upstream authority — zik_zak spec 1205, FR-7/FR-9/FR-11 — and then reads the repository's own files from disk: every member `pubspec.yaml` must carry the same mono version, the `zuraffa` constraint must sit at the fleet version, the README install snippet must show it, `.github/workflows/test.yml` must exercise every federated member, every member CHANGELOG must mention the fleet version, and no pubspec may point outside the repo. This is the traceability pattern in its purest form: a requirement written in a *consumer's* spec is discharged by a test inside *this* package, and the FR identifier appears in the test name so a failure names the requirement it broke.

The changelog convention is subtler and visible in the root file's structure. Fleet mono-version entries are **prepended above** the repository's own `# Changelog` heading, so lines 1–49 are fleet release history (7.6.1 back to 7.2.0) and the project's own history begins at line 50 with its `Unreleased` section naming spec 002 and issue #2. Each feature commit updates the root changelog *and* the affected member changelogs in the same commit, which is what keeps `pub publish --dry-run` from warning about a missing version entry.

| Convention | Enforcement mechanism | Failure mode it prevents |
| --- | --- | --- |
| Mono-version parity | `fleet_consistency_test.dart` | a member drifting to its own version |
| README install version | same suite | docs that install a stale fleet |
| CI covers every member | same suite | a member silently untested |
| No out-of-repo paths | same suite | overrides that cannot resolve on CI |
| Member changelog currency | `pub publish --dry-run` in CI | publish validation warnings |
| Test concurrency = 2 | `AGENTS.md` rule + CI flags | host starvation under parallel `flutter test` |

`.gitignore` encodes a few smaller decisions worth knowing: `pubspec.lock` is ignored globally with a single explicit exception for the example app, which pins its lockfile under the flutter-plugin-example contract; `.specify/extensions/.cache/` is ignored as a self-refetching catalog cache; and `.kimi-code/` is ignored as the agent working directory.

Sources: [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L1-L24), [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L40-L113), [CHANGELOG.md](CHANGELOG.md#L1-L65), [.gitignore](.gitignore#L1-L40)

## The Traceability Chain, End to End

Reading the two records against the git history reveals the chain the repository actually uses, which is shorter than the installed workflow implies. An upstream issue or consumer spec supplies the *why*; a numbered `specs/<NNN>-<slug>/spec.md` converts it into FRs and names the verifying test files; a `feat/issue-<n>` branch carries a Conventional Commit that cites the issue and the spec number; the tests named in the record are added in that same commit; and the release note appears in the `Unreleased` section of the root and member changelogs. Spec 002 is the complete worked example: one commit added `picker_source_router.dart`, `picker_source.dart`, the Swift `PHPickerViewController` delegate, three test files, `specs/002-media-source-pick/spec.md`, and the changelog entries together.

```mermaid
graph LR
    I["Upstream issue / consumer spec\nzuraffa#674 · file_picker#2"] --> S["specs/NNN-slug/spec.md\nWhy · FRs · Verification"]
    S --> B["feat/issue-N branch\nConventional Commit"]
    B --> T["Named test files\npure Dart + registration"]
    B --> C["CHANGELOG Unreleased\nroot + members"]
    T --> R["Fleet mono release\nsee PUBLISH.md"]
    C --> R
```

The gap between this chain and the installed pipeline is the absence of the intermediate artefacts: no `plan.md` means no recorded technical context or constitution check, no `tasks.md` means no per-story task ordering, and no `tdd/` subtree means no cycle log for `/speckit.tdd.verify` to audit. The specs compensate by naming verification files directly in the record, which is a lighter but still checkable form of the same guarantee.

Sources: [spec.md](specs/002-media-source-pick/spec.md#L54-L75), [CHANGELOG.md](CHANGELOG.md#L50-L65), [test.yml](.github/workflows/test.yml#L1-L12)

## Working With These Records

To add a feature record without inheriting the gaps, scaffold with the script and then fill the sections the template mandates but the existing records skip. Run `.specify/scripts/bash/create-new-feature.sh --dry-run --short-name <slug> "<description>"` first to see the computed `BRANCH_NAME`, `FEATURE_NUM`, and `SPEC_FILE` without touching the tree; drop `--dry-run` to create `specs/<NNN>-<slug>/spec.md` from the template, then export the `SPECIFY_FEATURE_DIRECTORY` line it prints, because `.specify/feature.json` is not present to fall back on. Keep the repository's three-section discipline — *Why* naming the issue, *FRs* numbered, *Verification* naming real test paths — and add the `tdd/test-list.md` that the mandatory `before_implement` hook expects, since a feature without one leaves that hook with nothing to iterate.

| Task | Command / action | Why |
| --- | --- | --- |
| Preview a feature scaffold | `create-new-feature.sh --dry-run …` | prints paths, creates nothing |
| Create the record | `create-new-feature.sh --short-name <slug> "…"` | sequential number, template copy |
| Resolve the feature later | `check-prerequisites.sh --json --paths-only` | authoritative `FEATURE_DIR` |
| Commit style | Conventional Commit citing issue + spec | matches existing history |
| Before release | lockfile resolve, then chore issue for held upgrades | publishing without a bump is a no-op |

Sources: [create-new-feature.sh](.specify/scripts/bash/create-new-feature.sh#L55-L84), [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L26-L40), [AGENTS.md](AGENTS.md#L239-L279)

## Where to Go Next

The records on this page are the *why*; the pages that follow the same chain into the code are [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members) for how the named verification files are built, [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline) for the release half of the chain, and [Local CI Runner and Fleet Agent Working Rules](29-local-ci-runner-and-fleet-agent-working-rules) for the `scripts/local_ci.sh` gate and the agent rules that `AGENTS.md` points at. For the requirement that spec 001 records as FR-001, the contract itself is documented in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade); for spec 002's FR-1 routing rule, see [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority).