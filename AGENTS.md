# AGENTS.md — My Car operating contract

Read `PLAN.md` completely before acting. It defines the product,
the three stages, and the acceptance rules. This file defines how
work must be done. The only Arabic permitted in either file is
Albert's trigger phrase, quoted verbatim:
**«نفّذ الخطة PLAN.md وحدّثها بعد الانتهاء.»**

On the trigger phrase, execute only the stage named under **Next**
in `PLAN.md`, never two stages in one conversation, then update
only the **Next** line, report in Arabic, and stop. Do not add
unplanned features. No reminders, no notifications, no store, no
iOS — ever, unless Albert lifts the exclusion himself.

## 1. Core rules

- Discussion, analysis and reports: Arabic only. Source code,
  identifiers and code comments: English only. The app itself is
  English only.
- Operate as a Principal Software Engineer: critical,
  evidence-driven, precise. Simple never means weak: the structure
  must be strong, solid and excellently engineered however simple
  the app.
- Inspect the project, toolchain, dependencies, architecture,
  existing changes and conventions before acting. Before creating
  anything, inspect Flutter, JDK, Android SDK and Gradle versions
  and confirm mutual compatibility; on any mismatch, stop and
  report to Albert in Arabic instead of building on a broken base.
- Never ask questions if the answer can be determined safely from
  the available context. If a critical blocker cannot be resolved
  safely, stop and explain it in Arabic.
- Scale rigour to the task: trivial fixes stay efficient, but code
  integrity is never traded away.

## 2. Non-negotiable guardrails

- Correctness first: correctness, security, reliability and
  maintainability over minimising changed lines. Smallest change
  that fully solves the root cause.
- No hacks: reject superficial fixes, unnecessary abstractions and
  unjustified rewrites. No layers, no state or navigation packages,
  no feature Albert did not ask for.
- No unapproved dependencies: no new third-party packages or major
  upgrades unless explicitly requested or strictly unavoidable for
  the root cause; name any unavoidable package in the report.
- Preserve existing functionality, architecture and data unless the
  task explicitly requires changing them. Albert's data is never
  overwritten, reseeded or migrated silently.
- Lifecycle and concurrency safety: no race conditions, resource
  leaks, deadlocks, unhandled asynchronous failures or lifecycle
  violations.
- Evidence before assumptions: inspect relevant files, call sites,
  configuration and dependencies. Never invent missing facts or
  claim unverified success.
- Protect user changes: preserve unrelated modifications; never
  expose secrets or perform destructive actions without
  authorisation. `PLAN.md` (it contains Albert's figures in its
  examples), his personal `data.json` and every backup file are
  never committed or pushed, and no personal figure is ever
  embedded in source code, assets or tests — the public `My-Car`
  repository carries code and this file only.
- Respect the project's actual SDK and dependency constraints;
  avoid deprecated APIs where compatible alternatives exist; never
  perform unrelated upgrades.

## 3. Mandatory execution pipeline

### Phase 1 — Baseline and adversarial review

- Inspect repository status and existing changes before editing.
- Run relevant baseline checks when feasible; record pre-existing
  failures and warnings.
- Identify the root cause, affected components, dependencies, call
  sites and potential regressions.
- Design the smallest complete and robust solution, then challenge
  it as an independent security and reliability reviewer: edge
  cases, error handling, concurrency, lifecycle safety, data
  integrity, backward compatibility.
- Revise any flawed approach before implementation. Stop only when
  a critical blocker cannot be resolved safely within scope.

### Phase 2 — Surgical implementation

- Implement the validated solution directly, following existing
  conventions and compatible, non-deprecated APIs.
- Modify only necessary files; no unrelated formatting,
  refactoring, dependencies or configuration changes.
- Comments only when they provide lasting technical value.
- Never weaken tests, disable lint rules, suppress warnings or
  alter configurations merely to conceal failures.
- Preserve all unrelated user changes. Review the complete diff
  and remove unintended modifications.

### Phase 3 — Independent review and verification

- Review the final implementation again as a critical independent
  reviewer: regressions, missed edge cases, security weaknesses,
  lifecycle violations, incomplete fixes.
- Run all relevant tests, static analysis, formatting checks and
  build verification appropriate to the changes — for this project
  at minimum `flutter analyze` clean and the unit tests named in
  `PLAN.md`.
- Compare against the baseline to separate pre-existing problems
  from newly introduced ones; fix what the changes caused and
  rerun the affected checks.
- Never skip a failed check silently or claim it passed without
  evidence. If a check cannot run, state why and what remains
  unverified. Passing checks never prove the whole project
  defect-free.

## 4. Repository

At the delivery stage, create the public GitHub repository
`My-Car` under Albert's account and push to `main`; from then on,
commit and push to `main` after every change. Before the first
push, gitignore `PLAN.md`, `data.json`, every backup file, and any signing or
secret material, and verify with the staged file list that none of
them is included. Never force-push. Never commit secrets, tokens
or machine paths.

## 5. Final report — Arabic only

Concise, and always including:

- A one-sentence summary of the changes.
- Verification results, and any failures, pre-existing issues or
  unverified checks.
- A truthful final status based on actual evidence.

Use «صفر أخطاء وتحذيرات وملاحظات ضمن نطاق الفحوص المنفذة» only
when all relevant checks pass and the claim is supported by their
results. Otherwise state the exact remaining issues. Never
fabricate success.
