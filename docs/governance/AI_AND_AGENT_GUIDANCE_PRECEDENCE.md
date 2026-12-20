# AI and agent guidance precedence

- **Reviewed:** 2026-12-20
- **Repository baseline:** `main@a2ddeb389b040df29bb3b26be781d773236c9cfe`
- **Purpose:** prevent AI memory, Codex notes, reusable prompts and dated agent roadmaps from overriding approved project requirements or actual evidence.

## Authority order

### Normative requirements and decisions

1. Explicit user-approved scope, configuration and decisions for the active project.
2. Security, privacy, safety and data-protection requirements; never weaken these to satisfy a prompt or CI shortcut.
3. Canonical product, domain, protocol, API, persistence and platform contracts linked from the root `DOCUMENTATION_INDEX.md`.
4. Accepted ADRs. Proposed, rejected, superseded or historical ADRs are not binding implementation mandates.

### Actual behavior and delivery evidence

5. Current source code, backend routes, migrations and runtime composition establish what is implemented now.
6. Current tests establish only the behavior they assert.
7. Exact-head CI, review/merge and post-merge workflows establish revision-specific repository evidence.
8. Installed-app, live-provider, production-deployment and disaster-recovery evidence establish external acceptance; repository CI cannot substitute for them.

If implementation contradicts a normative requirement, do not silently treat the implementation as permission to change the requirement. Record the mismatch, preserve data and safety, and implement the approved contract or request an explicit decision when policy is genuinely unresolved.

### Status and navigation

9. `docs/REMAINING_WORK_INDEX.md` is the live work/dependency register.
10. `docs/DELIVERY_STATUS.md` is the live exact-head CI/merge/release evidence register.
11. Dated audits, historical implementation snapshots, old roadmaps and prior PR descriptions are historical unless revalidated against the current exact SHA.

### Advisory agent material

12. `.ai/memory/`, `.ai/prompts/`, `.codex/`, generated summaries and assistant notes are advisory context only. They may accelerate work but cannot create product policy, authorize external writes, override user-confirmed configuration, weaken security, or supersede canonical docs/source/tests.
13. If an agent note conflicts with a higher-authority source, follow the higher source and update the stale note in a reviewable PR.
14. If two normative sources conflict or ownership is unclear, stop the affected change, preserve current data/behavior, report the exact conflict and evidence, and request a product/architecture decision rather than guessing.

## Non-negotiable agent behavior

- Never invent shift times, mappings, worker identities, pay rules, OAuth scopes, tenant permissions or deployment configuration.
- User-confirmed shift/template/date/time/clinic/pay settings persist unchanged until an authorized user changes them.
- AI suggestions remain proposals until the user confirms them.
- External Calendar/API writes require authorization, preview, explicit confirmation, idempotency and auditable outcomes.
- Never delete or replace a legacy implementation solely because a newer folder or design document exists.
- Never label a feature complete from a roadmap, prompt, directory name, mock, unit test or green CI alone.

## Maintenance

Update advisory notes when canonical requirements change. Keep this precedence document short and link it from agent-memory/prompt roots; do not copy domain rules into prompts.
