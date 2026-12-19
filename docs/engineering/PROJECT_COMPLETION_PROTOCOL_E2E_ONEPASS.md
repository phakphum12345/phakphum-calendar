# Project Completion Protocol — E2E-ONEPASS

**Repository:** `phakphum12345/phakphum-calendar`  
**Execution baseline:** Protocol v1 + [Change Delivery Protocol](CHANGE_DELIVERY_PROTOCOL.md)  
**Purpose:** finish the repository as one dependency-aware mission, not as disconnected PR conversations.

This document orchestrates completion; it does not replace domain specifications, source contracts, the acceptance matrix, or the repository's existing change-delivery rules. Protocol v1 remains the execution discipline for every code/data change: read the current state, bind writes to the observed revision, write minimally, read back, and verify recovery. This E2E protocol coordinates all workstreams and evidence.

> **Canonical protocol:** This is the single authoritative E2E execution protocol. The compatibility path `docs/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` is deprecated and contains only a link back here. Do not maintain parallel execution rules.

## 1. Non-negotiable operating rules

1. The live repository is authoritative. Re-fetch main, branches, PRs, issues, workflows, checks, reviews, and file contents before making a decision. Historical summaries are leads, never current evidence.
2. Never push directly to `main`. Work on focused branches and PRs; group changes only when they share a safe review boundary.
3. Never merge a stale head. Reconcile the branch with current main, then rerun exact-head checks after the final commit.
4. A required check is PASS only when its result is completed successfully on the exact SHA. Pending, failed, skipped, cancelled, missing, stale, or unknown are not PASS.
5. A successful parent workflow does not make a skipped child step successful. Build, artifact upload, deployment, live health, and deployed-SHA verification are separate evidence.
6. Preserve user data, public APIs, schemas, migrations, business rules, and passing tests. Do not delete unfinished work, weaken tests, or change behavior merely to make CI green.
7. Reuse existing implementation and canonical documents. Search before adding files or abstractions; avoid duplicate features and competing sources of truth.
8. Keep automated evidence separate from real-user/provider/device/production acceptance. Use synthetic data and controlled test accounts by default.
9. Do not introduce paid infrastructure or external services where a zero-cost/local-first design meets the requirement. Record unavoidable operational constraints explicitly.
10. Do not claim background execution after the session ends. Persist the exact checkpoint, decisions, evidence, blockers, and next dependency in the repository so a later session can resume without rediscovery.

## 2. One-pass execution phases

### Phase 0 — Reality audit

- Read the default branch SHA and repository metadata.
- Enumerate all open PRs and issues; inspect every PR's base/head SHA, changed files, review decisions, unresolved threads, check runs, and mergeability.
- Enumerate workflow definitions and latest main runs; inspect nested jobs/steps for skipped deployment or artifact work.
- Inventory source, tests, migrations, configuration, docs, and release assets.
- Record limitations of connector permissions or unavailable environments as UNKNOWN, not as inferred facts.

**Output:** a dated, SHA-bound baseline and a reconciled open-work list.

### Phase 1 — Requirements and dependency registry

- Reconcile product requirements, business rules, architecture, API contracts, data model, tests, docs, and open issues.
- Assign stable work-package IDs and map each to source paths, acceptance tests, dependencies, owner boundary, and evidence.
- Classify each requirement as `PASS`, `PARTIAL`, `FAIL`, `BLOCKED`, `PLANNED`, or `UNKNOWN`.
- Identify duplicates and superseded branches without deleting historical evidence or unfinished implementation.

**Output:** one dependency-ordered registry linked from the live work index.

### Phase 2 — Architecture, data, security, and compatibility

- Trace canonical roster data from import through persistence, transactions, pay, sync, notifications, exports, and history.
- Verify ownership/tenant boundaries, authentication, authorization, idempotency, revision/CAS behavior, migrations, rollback, backup, and restore.
- Verify backward compatibility and explicit confirmation boundaries before external writes.
- Threat-model AI/provider input, prompt injection, privacy, retention, secrets, and untrusted imported content.

**Output:** accepted architecture/data contracts or explicit blocking findings.

### Phase 3 — Continuous implementation

- Implement in dependency order, keeping each change minimal and independently reviewable.
- Add tests at the lowest useful layer and at the user-journey boundary.
- Update canonical requirements, design, acceptance, traceability, and user documentation with each behavior change.
- Do not stop after each package to ask whether to begin the next package. Continue while repository access and required evidence are available.
- Stop only at a real boundary: missing user-owned credentials/data, required external approval, unavailable hardware/provider, permission denial, or an unsafe/destructive action.

**Output:** tested PRs with traceable requirements and explicit boundaries.

### Continuous CI feedback and failure-propagation protocol

CI is a continuous diagnostic feedback loop, not a source-edit freeze and not a reason to stop implementation while unrelated workflows are still running.

- Start investigation as soon as any job, step, test, analyzer, build, security scan, migration check, or runtime check reports a failure. Do not wait for every workflow in the round to finish before investigating or preparing/fixing a confirmed defect.
- Retrieve the complete failed-job logs and identify the first actionable failure, exact command, environment, file/path, line, and underlying cause. Distinguish the root failure from downstream jobs that fail only because an upstream check failed.
- Perform impact and dependency analysis beyond the reported file: search callers, implementers, imports, generated code, shared models, serialization, persistence, API contracts, migrations, platform-specific implementations, tests, and workflows that depend on the affected contract. Inspect adjacent code for likely latent failures even when CI has not reported them yet.
- Group fixes by shared root cause and dependency boundary. Fix the cause and all confirmed or strongly evidenced related defects together; do not make narrow symptom-only changes, weaken tests, suppress meaningful diagnostics, or change unrelated behavior.
- Work may continue while other workflows are queued or running. Keep every observation tied to its exact commit SHA and label checks from older SHAs as historical, never as validation of a newer edit.
- After each commit, trigger/observe checks for the new exact head. Continue reading results as they arrive, investigate each new failure immediately, and iterate. A newly started run does not invalidate useful diagnosis from an older SHA, but only the latest exact-head results can satisfy merge gates.
- A final merge/release decision still requires all required checks to reach terminal successful results on the exact final head, with no missing, skipped, cancelled, stale, or unknown required evidence. This merge gate must not be misread as a prohibition on concurrent diagnosis or implementation.

**Required failure loop:** DETECT → COLLECT LOGS → FIND ROOT CAUSE → TRACE DEPENDENCIES / BLAST RADIUS → BATCH FIX → ADD / PRESERVE REGRESSION TESTS → COMMIT → VALIDATE NEW EXACT SHA → REPEAT.

### External technical research escalation when root cause is unresolved

If repository-local evidence does not establish the root cause after the complete failed-job logs, source paths, dependency/blast-radius trace, and related tests have been examined, escalate the investigation to relevant authoritative external documentation and technical sources before proposing a fix.

- Search official documentation first for the exact technology and version in use: Google Calendar API / Google Workspace, Google OAuth and identity, Flutter/Dart, the relevant Laravel/PHP version, database/queue/cache providers, and the exact packages or SDKs involved. Check release notes, migration guides, API references, platform-specific behavior, and documented error semantics.
- Search the relevant package/SDK repositories and issue trackers (especially GitHub Issues, Discussions, changelogs, and release history) for the exact error text, stack trace, API response, version combination, platform, and reproduction conditions. Use maintainer-confirmed answers and reproducible reports where available.
- Broaden to reputable engineering references only when official documentation and upstream project sources do not resolve the question. Treat forum posts, blogs, generated answers, and unverified workarounds as leads, not authoritative proof.
- Verify that each source matches the actual dependency version, API version, runtime, operating system, and configuration in this repository. Do not apply advice for a different major/minor version without proving compatibility.
- Record the searched terms, source URLs, relevant version/date, findings, and how each finding supports or rules out a hypothesis in the issue/PR checkpoint. Distinguish confirmed upstream defects, known limitations, configuration mistakes, and repository-specific defects.
- Translate findings into a testable hypothesis. Reproduce locally or in a focused regression test where feasible, then fix the underlying cause and trace its repository-wide blast radius as required above. Do not blindly copy workarounds, suppress errors, weaken tests, or change production behavior solely because an online post suggests it.
- If sources conflict or evidence remains inconclusive, keep the cause/status as UNKNOWN or BLOCKED, document competing hypotheses and the next evidence needed, and do not claim the issue is resolved. Continue investigating other independent failures/workstreams where safe.

**Required escalation path:** LOCAL LOGS / SOURCE / TESTS → DEPENDENCY & BLAST-RADIUS TRACE → OFFICIAL DOCUMENTATION → UPSTREAM REPOSITORY / RELEASE NOTES / ISSUES → REPUTABLE SECONDARY SOURCES → VERSION-COMPATIBILITY CHECK → REPRODUCTION / REGRESSION TEST → ROOT-CAUSE FIX → EXACT-SHA VALIDATION.

This escalation applies to every failure domain in this repository, including Calendar provider/API behavior, OAuth, Flutter/Dart, Laravel/backend, database, notifications, imports, platform builds, CI infrastructure, and integrations. It is mandatory when local evidence is insufficient; it does not replace repository-local diagnosis or authorize unverified changes.


### Phase 4 — Verification

For each affected package, run applicable formatting, static analysis, unit, widget, backend, integration, E2E, security, migration, performance, and platform tests. Preserve existing tests. Record exact commands, environment, SHA, results, and limitations.

Real workbook/provider/device tests must use user-approved or controlled test material. Synthetic fixtures prove only the cases they contain.

**Output:** requirement-level acceptance evidence, not merely a test count.

### Phase 5 — PR integration and merge

Before merge, re-fetch and verify:
- current base SHA and exact PR head SHA;
- full diff, deletions, generated files, and compatibility risk;
- reviews and unresolved threads;
- all required checks and nested job outcomes on the exact head;
- mergeability and branch freshness.

Merge only when all repository-required gates are verifiably PASS and the merge is within the user's standing authorization. Re-fetch the PR and record the merge commit SHA. Never merge on historical green checks.

**Output:** an ordered merge ledger with exact SHAs.

### Phase 6 — Post-merge and release

- Fetch all workflows for each resulting main SHA and inspect their jobs/steps.
- Verify artifacts separately: existence, target platform, signing state, checksum, and installation.
- Verify deployment separately: configured HTTPS origin, successful deploy step, live health, and exact deployed SHA.
- Verify database migration, backup/restore, rollback, and operational health before claiming production readiness.
- Do not turn skipped optional artifacts into a release claim.

**Output:** post-merge verification and a truthful release-readiness record.

### Phase 7 — Independent final audit

Re-audit the complete repository against the requirements registry without relying on the implementer's summary. Check for missing requirements, stale docs, hidden TODOs, untested code paths, unresolved security issues, broken links, duplicate sources of truth, and unverified release claims.

**Output:** final completion report with closed packages, evidence, and remaining external blockers.

## 3. Evidence vocabulary

| State | Meaning |
|---|---|
| PASS | Required evidence executed successfully for the stated scope and exact revision |
| FAIL | Evidence demonstrates a defect or failed requirement |
| PARTIAL | Some, but not all, acceptance criteria are proven |
| BLOCKED | Cannot proceed without a named external dependency or approval |
| PLANNED | Requirement is defined but implementation/evidence is not established |
| UNKNOWN | Evidence is missing, stale, inaccessible, or cannot be tied to the target revision |
| SKIPPED | The check/action did not execute; never equivalent to PASS |

Every status must name its scope. A unit-test PASS is not an E2E PASS. A workflow PASS is not a deployment PASS.

## 4. Project-level Definition of Done

The project is complete only when:

- Every approved product requirement and business rule is mapped to implementation and acceptance evidence.
- No known Blocker/Critical defect remains open.
- Data integrity, tenant isolation, authorization, compatibility, migrations, backup, and restore are accepted.
- Required automated checks pass on exact current revisions.
- Real-world acceptance is complete for the platforms/providers/features advertised as supported.
- Documentation and status indexes agree with the actual repository.
- Required PRs are merged and post-merge main checks are verified.
- Release artifacts and deployment are independently verified, or the product is explicitly labeled not released.
- Every remaining item is either closed or listed as a named external blocker with owner/action/evidence needed.

A repository with no open PRs is not necessarily complete. A green CI badge is not necessarily a release. A package with an external blocker must remain BLOCKED rather than being silently marked PASS.

## 5. Durable checkpoint contract

At every stopping boundary, update the live work index with:
- current main SHA and date/time;
- open PRs and their base/head SHAs;
- exact-head and post-merge check states;
- completed packages and evidence links;
- current blockers and the specific external action needed;
- the next dependency-ordered action;
- files changed and commits/PRs created.

A later execution resumes from this checkpoint by revalidating live state, not by trusting the checkpoint blindly.

## 6. Continuous PR pipeline — parallel work without weakening gates

This section extends the one-pass protocol. It explicitly removes any assumption that one long-running PR (including PR #359) must finish before independent work can start.

### 6.1 Work packages and dependency graph

- Split the mission into small, outcome-based work packages with stable IDs. Each package records its goal, acceptance criteria, owned paths/modules, tests, dependencies, risk, and evidence.
- Maintain a directed dependency graph. A package may start when its own prerequisites are available; unrelated packages must not wait for it.
- Use stacked PRs only when a real source dependency exists. Name the parent PR and exact parent SHA, and keep the dependent diff limited to its own changes.
- Re-evaluate dependencies whenever a parent changes, merges, closes, or is superseded. Never silently retarget a dependent PR to an incompatible base.
- Do not split a change so finely that it loses a coherent review or test boundary. Do not combine unrelated domains merely to reduce PR count.

### 6.2 Parallel branch and file ownership

- Every active package uses its own branch and PR. Branch names should identify the package, not a presumed single master PR.
- Record owned paths/modules and shared interfaces in the work ledger before editing.
- Detect overlapping changed paths across open PRs. If overlap is intentional, document the shared contract and integration order; otherwise move the work to non-overlapping ownership boundaries.
- Never overwrite another branch's work or resolve conflicts by dropping unknown changes. Re-read both sides, reconcile intent, and add regression tests.
- Limit parallel execution to actual runner, API-rate, database, and review capacity. Parallelism must not overload shared self-hosted runners or create nondeterministic tests.

### 6.3 CI as a continuous feedback loop

- CI is not a source-edit freeze. Continue analysis, implementation, and focused tests in independent packages while another PR's workflows are queued or running.
- Use three validation tiers: **L1** fast package checks (format, analysis, focused unit tests); **L2** affected integration/regression and required PR checks; **L3** full platform/E2E/security/release acceptance at integration and release boundaries.
- Tiering may optimize when checks run, but may not bypass, downgrade, or mark any repository-required check as passed. The final merge gate still requires every required check to be terminal-success on the exact merge candidate SHA.
- Start independent checks early and avoid rerunning unaffected expensive jobs when the workflow supports safe path-aware execution. Preserve a full regression gate at the defined integration/release boundary.
- A check that is queued, in progress, skipped, cancelled, missing, stale, or unknown is not PASS.

### 6.4 Failure isolation and recovery

- On the first actionable failure, fetch the complete available logs and identify the first root failure, not just downstream cascade errors.
- Classify the failure as product defect, test/fixture defect, workflow/configuration defect, runner/capacity issue, external service/provider issue, or unknown.
- Trace the blast radius through callers, models, serializers, persistence, APIs, migrations, platform adapters, tests, and workflows.
- Fix confirmed root causes in dependency-aware batches, add regression coverage, and validate the new exact SHA. Continue unrelated work while blocked workflows or external dependencies are unresolved.
- Do not weaken assertions, delete coverage, or relabel a failure as infrastructure without evidence. If a runner/provider issue is external, record the blocker and the next retry/alternative while continuing independent packages.

### 6.5 PR readiness contract

Every PR description must include:
- work-package ID and outcome;
- scope and explicit non-goals;
- dependency/parent PRs and exact parent SHAs, if any;
- owned paths and known overlap;
- acceptance criteria and tests added/changed;
- exact-head CI status and any checks not yet terminal;
- migration/API/data compatibility and rollback notes where relevant;
- remaining blockers and evidence not claimed.

Keep PRs reviewable and independently mergeable where possible. A PR may remain Draft while incomplete; it must not block unrelated packages.

### 6.6 Integration and merge queue

- Select the next merge candidate by readiness and dependency order, not by PR number or creation order.
- Before merge, refresh main and the PR head, inspect the full diff/reviews/threads, reconcile drift, and run required checks against the exact merge candidate.
- Where GitHub merge queue is available, use it so the candidate is validated against the latest target branch. Otherwise serialize merges and revalidate each subsequent candidate after main advances.
- Merge one safe candidate at a time when shared files, migrations, contracts, or integration tests could interact. Independent implementation and CI remain parallel.
- After each merge, verify the resulting main SHA and its required workflows, then update affected dependency edges and PR bases.
- Never merge a PR solely because another PR passed or because its branch is conflict-free.

### 6.7 Progress ledger and no-idle rule

Maintain one canonical work ledger with:
- package ID, title, state, branch, PR URL/number, base/head SHA;
- dependencies and owned paths;
- current L1/L2/L3 checks and exact SHA;
- failure classification, blocker, owner/action;
- review/merge state, merge SHA, and post-merge verification;
- next action that can proceed now.

When a package is blocked or waiting for CI, select the next ready package from the dependency graph and continue. Do not ask the user to restart work at every PR boundary. Ask only when a genuine user decision, credential, original source file, external authorization, or destructive approval is required.

### 6.8 Completion and operating limits

- Measure progress by accepted requirements and verified user journeys, not PR count, commit count, or green badges alone.
- Keep the main branch protected by the existing required checks and review rules. Do not disable CI or lower merge protections to make the pipeline appear faster.
- Keep production credentials, private roster data, and personal provider accounts out of public fixtures, logs, and PR descriptions.
- This protocol enables continuous work during an active session; it does not imply that an agent continues executing after the session ends. Persist checkpoints so work can resume reliably.
