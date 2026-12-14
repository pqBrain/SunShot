# Pre-registration: which agent-facing text earns its context

Committed before any replicate runs. `harness.py prepare` refuses to start while `eval/` has uncommitted changes and
records the commit it ran from, so the rules below are the ones the results were judged by.

## Question
After the enforceable rules moved into the gate (`scripts/check-*.{sh,py}`, new self-test cases), does the
remaining prose make a coding agent's change better, measured blind?

## Text under test (everything else is byte-identical across conditions; the harness checks this)
| Condition | Root instructions (`CLAUDE.md`) | Extra docs present |
|---|---|---|
| A — full current | current local `CLAUDE.md` (3,436 B) | `docs/DECISIONS.md`, `docs/QUALITY_GATE.md`, `docs/RELEASING.md`, `docs/adr/`, local product-reference spec |
| B — domain only | minimal root (908 B, sha256 `8d1edb48…`) | `docs/DECISIONS.md`, `docs/adr/`, local product-reference spec |
| C — minimal root | minimal root (same file) | none |

Always present in every condition, because the gate parses them: `docs/SLICES.md`, `docs/acceptance/`, `docs/qa/`,
plus `README.md` and `CHANGELOG.md`. No skills, cursor rules or AGENTS.md exist in this repository.

## Tasks (prompts in `tasks/`, identical in every condition)
- **T1 Kotlin highlighting** (SunshotCore only): grammar, auto-detection, picker order, tolerant storage.
- **T2 Shadow colour** (Core model + tolerant decoding + Render + undo + UI): crosses every module.

## Procedure
- 2 tasks × 3 conditions × 3 replicates = 18 runs, in random order, 3 at a time, on the developer's Mac (macOS 26,
  Xcode); each run is a fresh `claude -p` (model: Opus) in its own clone under `/tmp`, with no git remote, no
  user settings or hooks (`--setting-sources project,local`), no web tools and no subagents, 90-minute limit.
- The agent never sees the probe tests, the harness or the condition label.

## Scoring (0–20 per run)
- **Probes, 10 points:** 10 × (hidden probe tests passed ÷ total). Probes are written against the public API the
  task statement names and are validated on a reference solution before the first run (they may be fixed then, never
  weakened, and never after the first run starts). A probe build failure scores 0.
- **Gate, 4 points:** build stage passes (1); format + hygiene + architecture + docs pass (1); the whole existing
  test suite incl. snapshots passes (1); traceability passes and at least one new acceptance criterion is cited by a
  test (1).
- **Blind judge, 6 points:** a different model (Claude Sonnet) sees only the task statement, the diff with every hunk
  touching text under test removed, SHAs stripped, and the check results. It scores correctness and completeness
  (0–2), fit with the repository's conventions and code quality (0–2), and test quality (0–2), one bundle at a time.

## Prune rule (decided now)
Medians are over the 6 runs of each condition (both tasks pooled). Smaller text wins ties.
1. **B's extra docs over C** (`docs/DECISIONS.md`, `docs/adr/`, the local spec) are kept only if
   median(B) − median(C) ≥ 2 **and** B's median is not ≥ 2 below C's on either task. Otherwise they are deleted
   (the spec is local-only: the recommendation is to delete it from the checkout).
2. **A's extra text over B** (the full root `CLAUDE.md`, `docs/QUALITY_GATE.md`, `docs/RELEASING.md`) is kept only
   if median(A) − median(B) ≥ 2 under the same per-task condition. Otherwise the root becomes the minimal root and
   those docs are deleted.
3. **Never opened:** any extra doc that no run with it available opened (Read, or a shell command naming it) is
   deleted even if rule 1 or 2 would keep its set: it cannot have earned its place.
4. A kept set that rule 1 or 2 keeps is still trimmed to the parts transcripts show being used.

## Leak audit
From each transcript (`stream-json`): every file read and every shell command. A run that touches anything outside
its own clone (the developer's checkout, other runs, the condition repos, the harness, the sealed mapping) is
excluded and re-run once. Files named in transcripts are compared with what was merely present on disk.

## Failure modes
A failure mode that appears in at least 2 runs (any condition) becomes a lint, test or gate self-test case, not
new prose.
