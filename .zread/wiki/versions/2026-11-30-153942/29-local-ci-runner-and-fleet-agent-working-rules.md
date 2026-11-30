This page documents the two governance mechanisms that keep this federated repository healthy between releases: a **local CI runner** that reproduces the GitHub Actions gate on the developer's own machine, and the **fleet agent working rules** that constrain how any automated agent (or human) may change, test, and merge code across the fleet. Because the private repos in this fleet have no GitHub Actions budget, the hosted check is structurally incapable of producing signal — so the gate has to run locally, and the rules that govern agents have to be explicit, machine-readable, and non-negotiable. This page is the advanced-developer reference for both.

## Why the Gate Runs Locally

The premise is blunt and worth stating first: on the private repos, every GitHub Actions run ends in roughly three seconds with **zero steps executed**, so a red check means nothing and a green check is impossible. The workflow file still exists and still describes the real gate, but the hosted runner never runs it. The local runner exists to make the question "is CI green?" answerable again by executing the *same* gate on the developer's machine. Its defining design decision is that it does **not** duplicate the workflow — it reads `.github/workflows/*` at run time, selects the workflow that matches the simulated event, and runs that workflow's jobs and steps in order, so editing the workflow changes the local run with no second copy to drift from.

Sources: [local_ci.sh](scripts/local_ci.sh#L1-L12), [AGENTS.md](AGENTS.md#L153-L173)

The gate being reproduced is defined in this repo's single workflow. It runs on `push` to `master`/`main` and on every `pull_request`, with `fail-fast: false` so one member's failure does not cancel the others, and it expands a matrix over six packages — the five federated members plus the demonstrator app — running `pub get`, `analyze`, `test`, and (for every package except the app) a `publish dry-run`. The app package is pure Dart (`package:test`); the federated members are Flutter plugins (`flutter_test`), which is why each matrix entry carries a `flutter:` boolean that switches every command between `dart` and `flutter`.

Sources: [test.yml](.github/workflows/test.yml#L13-L76)

## Runner Architecture: Parse, Select, Expand, Execute, Classify

The runner is a thin Bash entrypoint that locates the repo root and then `exec`s an embedded Python program. The Python program is the whole engine: a small indentation-based YAML reader (deliberately not a full YAML implementation — anything it cannot read raises `YamlError` with a line number rather than guessing), a workflow selector keyed on the simulated event, a matrix expander that produces the cross product with `include`/`exclude` merging exactly as GitHub does, and a step executor that streams each command's output live while capturing a tail for classification.

```mermaid
flowchart TD
    A["./scripts/local_ci.sh [flags]"] --> B["Locate repo root<br/>(LOCAL_CI_ROOT / git toplevel / ../.github)"]
    B --> C["exec embedded Python"]
    C --> D["Parse .github/workflows/*<br/>(indentation YAML subset)"]
    D --> E{"--list?"}
    E -->|yes| F["Print workflows, triggers, jobs"]
    E -->|no| G["Select workflow by event<br/>(default: pull_request)"]
    G --> H["Expand strategy.matrix<br/>(cross product + include/exclude)"]
    H --> I["For each job → combo → step:<br/>run_step()"]
    I --> J{"exit code == 0?"}
    J -->|yes| K["✓ ran"]
    J -->|no| L{"all paths under<br/>gitignored/untracked?"}
    L -->|yes, not --strict| M["⚠ LOCAL-ONLY<br/>(not a CI failure)"]
    L -->|no| N{"continue-on-error?"}
    N -->|yes| O["⚠ advisory"]
    N -->|no| P["✗ failed<br/>(stop unless --keep-going)"]
    K & M & O & P --> Q["summary(): ran / checked / skipped<br/>advisory / local-only / failed"]
    Q --> R{"exit 1 if any failed"}
```

Sources: [local_ci.sh](scripts/local_ci.sh#L60-L76), [local_ci.sh](scripts/local_ci.sh#L114-L120), [local_ci.sh](scripts/local_ci.sh#L1870-L1871), [local_ci.sh](scripts/local_ci.sh#L1180-L1410)

The classification step is the runner's most important intellectual contribution, because it is where the tool refuses to lie. A step that fails naming only paths that live under gitignored or untracked directories is reported as a **local-only** failure — CI checks out the committed tree and would never see those paths — while a failure naming tracked files is a real failure. The distinction is made loudly and never silently, and `--strict` collapses it back into a hard failure for operators who want it.

Sources: [local_ci.sh](scripts/local_ci.sh#L1399-L1410), [local_ci.sh](scripts/local_ci.sh#L1717-L1741)

## The CLI Surface

Every flag is parsed by a hand-rolled loop (not `argparse`), and the runner's default behavior with no arguments is to run every job of the `pull_request` workflow in order.

| Flag | Effect |
|------|--------|
| *(none)* | Run every job of the `pull_request` workflow, in order |
| `--plan` / `--dry-run` | Print every step that would run; execute nothing |
| `--list` | List workflows, their triggers, and their jobs, then exit |
| `--job <id>` | Run one job by its job id |
| `--event <name>` | Simulate a different trigger (e.g. `push`) |
| `--workflow <path>` | Pin a specific workflow file instead of auto-selecting |
| `--keep-going` | Do not stop at the first failure |
| `--strict` | Count local-only failures as real failures |
| `--allow-outside-clone` | Also run steps that would `git clone` over an existing sibling checkout |
| `-v` / `--verbose` | Echo each command before running it |

Sources: [local_ci.sh](scripts/local_ci.sh#L14-L24), [local_ci.sh](scripts/local_ci.sh#L2032-L2066), [local_ci.sh](scripts/local_ci.sh#L2074-L2094)

The startup banner is itself a contract: before any step runs, the runner prints the resolved repo root, the chosen workflow and its name, the simulated event, and an explicit statement that CI runs `ubuntu-latest` while this runs on the local host — **the step set is identical, the platform is not**. If secrets were supplied locally it names them (never their values); if the working tree is dirty or carries gitignored paths, it says so, because those are the two ways the local checkout diverges from CI's clean one.

Sources: [local_ci.sh](scripts/local_ci.sh#L2122-L2153)

## What the Runner Refuses to Fake

The runner's honesty is the whole point, so it enumerates what it cannot reproduce and prints each limitation instead of guessing. This table is the operator's mental model for reading a local run.

| Dimension | Hosted CI | Local runner behavior |
|-----------|-----------|-----------------------|
| **Platform** | `ubuntu-latest` (Linux) | Runs on the local host; `sudo apt-get install` is mapped to a local presence probe (`APT_EQUIVALENTS`), never silently passed |
| **GitHub context** (`secrets`/`inputs`/`vars`/`steps`/`needs`/`github.event`) | Present | Step is **skipped** with the reason printed; a value is never guessed |
| **Secrets** | From the Actions store | Operator-supplied for real via `LOCAL_CI_SECRET_<NAME>=…` or `LOCAL_CI_SECRETS="<NAME>,…"`; values masked to `***` in all output |
| **`uses:` actions** | Executed | Toolchain setups become a version assertion against the local tool; checkout/cache/artifacts noted as no-ops; anything else skipped by name; Windows-runner jobs skipped |
| **`container:`** | Runs in the image | Runs on the host toolchain (noted) |
| **Cargo cross targets** | rustup toolchain with the target | A local rustup toolchain carrying *every* target the step asks for is used; otherwise the step is **skipped** with `rustup target add …`; a host with no rust at all is a missing *toolchain* and the step **fails** |
| **`continue-on-error: true`** | Advisory | Advisory locally, exactly as in CI |
| **Checkout state** | Committed tree only | Also sees gitignored/untracked paths; a failure confined to them is local-only |

Sources: [local_ci.sh](scripts/local_ci.sh#L26-L56), [local_ci.sh](scripts/local_ci.sh#L643-L671), [AGENTS.md](AGENTS.md#L175-L211)

The secret-handling path deserves emphasis because it is the one place the runner accepts real external input. Supplied values are resolved into `${{ secrets.<NAME> }}`, and every echoed and captured line is scrubbed of those values — a step that prints its environment, or a tool that logs a credential, writes no token into the local log, mirroring how GitHub masks secrets in a run log. The final summary reports which secrets resolved for real and which were blanked, by name only.

Sources: [local_ci.sh](scripts/local_ci.sh#L1690-L1714), [local_ci.sh](scripts/local_ci.sh#L1680-L1687)

## The Fleet Agent Working Rules

The repository's `AGENTS.md` is the binding contract for any agent working in it, and it opens with a pointer to a fleet-level file. Before applying anything in the repo file, an agent must load `~/.agents/AGENTS.md` — the fleet-wide rules file synced from `arrrrny/skills` three times a day — which owns the cross-cutting HARD RULES: the skills-sync obligation, English-only responses, the GitHub account spelling, and the machine bootstrap contract. Where the two files disagree, the fleet file wins **unless the repo file is more restrictive**, which makes the repo file a set of local tightenings rather than a competing authority.

Sources: [AGENTS.md](AGENTS.md#L1-L16)

### The Misfire Rule (hard, non-negotiable, top priority)

The single highest-priority rule governs what to do on any **misfire** — a test failure, compilation error, runtime crash, or unexpected output. The agent must stop immediately on the first misfire, report it to the relevant GitHub repo with the failing command and expected-vs-actual output, continue with a documented workaround so the task can pass, and leave a code comment explaining the workaround. The rule splits by target: a zuraffa-related misfire is reported to `arrrrny/zuraffa`; any other repo-related misfire is reported to that repo. It explicitly takes precedence over all other rules and forbids rationalizing a misfire away.

Sources: [AGENTS.md](AGENTS.md#L19-L37)

### The forklift pool owns the PR

No agent may merge or close a pull request by hand. Every PR is driven by the **forklift pool** (the local review pipeline), which mints exactly three tasks in a fixed chain, and that chain is the only sanctioned path from "PR opened" to "PR merged":

```mermaid
flowchart LR
    A["PR opened"] --> B["1. PR review &lt;repo&gt;#&lt;n&gt;<br/>posts actionable findings"]
    B --> C["2. Apply review fixes &lt;repo&gt;#&lt;n&gt;<br/>one fixes round on the branch"]
    C --> D["3. Merge PR &lt;repo&gt;#&lt;n&gt;<br/>refuses while findings unaddressed"]
    D --> E["Merge PR row = done"]
    B -.->|findings open| B
```

Sources: [AGENTS.md](AGENTS.md#L39-L59)

The operational consequence is that the agent reads the **pool's board**, not the PR page, for state. It polls a loopback endpoint and watches the three task rows until the `Merge PR` row reads `done`; a `failed` or `cancelled` fixes row means the PR was not reviewed-and-fixed, and the agent's job is to read the row's `errorMessage`, fix the cause, and let the pipeline requeue it. A hand merge is not a shortcut — it lands code with findings still open and gets the fixes task killed by its closed-PR guard, dropping every finding with nobody to own it.

Sources: [AGENTS.md](AGENTS.md#L61-L81)

### Waiting is a status: `locked`

Dependencies between tasks are modeled as a **status**, not a retry loop. A task whose declared dependencies have not cleared sits in `locked`, and the lock is structural — the claim CAS wins only `queued` rows, so no agent decision or force-start can move a locked row onto a lane. Only the dependency sweep's release or an operator's empty `POST /tasks/<id>/dependencies` clears it. The agent declares dependencies at issue time with a `Depends on: owner/repo#123` line so the minted task is born locked, with no window where work is claimed before its prerequisite lands.

Sources: [AGENTS.md](AGENTS.md#L83-L115)

### Fix once, at the package level

Because the fleet owns its ecosystem, a defect in a shared package is fixed **in the package**, once — never patched around in each consumer. A fix that lands in only one app is an incomplete fix and must be ported down to the package that owns the behavior; when a change spans repos, the `Depends on:` declaration is exactly the orchestration that keeps the consumer's task `locked` until the package's PR merges. This rule is the load-bearing link between the dependency mechanism and the federated architecture described in [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities).

Sources: [AGENTS.md](AGENTS.md#L117-L133)

### Work in a `/tmp` clone, never in `~/Developer`

Every piece of PR or issue work happens in its own clone under `/tmp`, and that clone dies with the task. The rule forbids cloning into `~/Developer` or into the forklift checkout, because a stray checkout left in `~/Developer` is indistinguishable from the primary checkout and a bare slug clone target is how a checkout ends up nested inside the repo root. The pool's lanes already mint and remove their own clones (`/tmp/fix-pr-<n>`, `/tmp/review-pr-<n>`, `/tmp/issue-<n>`) this way.

Sources: [AGENTS.md](AGENTS.md#L135-L151)

### Test concurrency is capped at 2 (fleet guard)

Test concurrency is capped at **2** everywhere — one un-capped `flutter test` fan once starved the shared host's services (load 260). There is no config-file knob for `flutter test` (it ignores `dart_test.yaml` entirely), so the flag is the only lever and must be passed every time: `flutter test --concurrency=2` and `dart test -j 2`. The repo's CI carries the same flags in its workflow matrix, which is why the local runner's reproduction of that workflow is faithful on this dimension. See [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members) for the full test topology.

Sources: [AGENTS.md](AGENTS.md#L217-L237), [test.yml](.github/workflows/test.yml#L70-L71)

### Publishing without a dependency bump is a no-op

Before any release, the agent resolves the lockfile and aligns the *declared* constraints to what actually resolved, because the lockfile is what ships — a `pubspec.yaml` saying `^7.3.8` next to a resolved `7.4.2` guarantees the next machine resolves differently. Then it runs `dart pub outdated` and, for every package that could be upgraded but was not, the publish still **continues as normal** but a GitHub chore issue **must** be filed naming the package, current and available versions, and whether a constraint or a transitive pin holds it. The two corollaries: a `dart pub upgrade` that changes nothing is a signal (the constraint is the fix), and transitive holds are still chore material. The mechanics of the release itself live in [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline).

Sources: [AGENTS.md](AGENTS.md#L239-L279)

## How the Pieces Enforce Each Other

The rules are not a flat list; they interlock. The local CI runner gives an agent a trustworthy red/green signal before it ever opens a PR; the misfire rule governs what happens when that signal (or any command) goes red; the `/tmp`-clone rule keeps the working tree the runner reads clean and disposable; the pool rule ensures the PR that results is reviewed, fixed, and merged by the pipeline rather than by hand; the dependency rule sequences cross-repo work so a consumer never builds on an unmerged package; and the dependency-bump rule ensures the release that eventually lands is not silently stale. The spec-driven-development hooks in `.specify/extensions.yml` add a further gate — an optional GYM gate and a mandatory TDD red-green loop before implementation — which is covered in [Spec-Driven Development Records and Repository Conventions](28-spec-driven-development-records-and-repository-conventions).

Sources: [AGENTS.md](AGENTS.md#L19-L279), [.specify/extensions.yml](.specify/extensions.yml#L11-L49)

## Where to Go Next

Having internalized the local gate and the working rules, the natural next steps are the governance and quality pages that surround this one: [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members) for what the gate actually asserts, [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline) for how a green gate becomes a release, and [Spec-Driven Development Records and Repository Conventions](28-spec-driven-development-records-and-repository-conventions) for the records and hooks that frame every task.