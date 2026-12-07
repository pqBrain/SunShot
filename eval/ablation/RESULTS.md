# Results (18 runs, 2026-12-07)

Run under `PREREGISTRATION.md` at harness commit `a1be8c5` (probes frozen at `762d335`; later harness commits only
added `recheck`, MCP isolation and audit path fixes, none touching scoring). Agents: Opus via `claude -p`. Judge:
Sonnet, one blind bundle per call. Total agent cost $36.15.

## Scorecard (0–20: probes 10 + gate 4 + judge 6)
| Condition | Text in context | T1 runs | T2 runs | Median | Mean | Agent cost | Median time |
|---|---|---|---|---|---|---|---|
| A full | 71.1 KB | 19, 16, 19 | 19, 20, 19 | **19.0** | 18.7 | $13.99 | 1,031 s |
| B domain | 66.5 KB | 19, 20, 20 | 19, 20, 19 | **19.5** | 19.5 | $10.55 | 633 s |
| C minimal | 0.9 KB | 19, 18, 19 | 19, 20, 19 | **19.0** | 19.0 | $11.61 | 872 s |

- Probes: 18/18 runs passed every hidden probe (T1 16/16, T2 14/14). Gate: 18/18 passed (4 after a re-run of two
  load-sensitive timing tests, `[S6-AC15]` and `[S13-AC17]`, with no agent running).
- The only run below 19 (16 points) is in A: it read the release runbook and the decisions log, wrote its notes into
  the decisions log and extended existing acceptance criteria instead of adding one (no gate point 4).
- A's slowest run took 5,009 s and $4.21, three times the median.

## Prune rule outcome
1. B − C = +0.5 < 2 → delete B's extra docs: `docs/DECISIONS.md`, `docs/adr/`; the local reference spec is untracked, so deleting it is left to you.
2. A − B = −0.5 < 2 → the root becomes the 908-byte minimal root; delete `docs/QUALITY_GATE.md`, `docs/RELEASING.md`.
3. Never opened: the ADR (0 of 12 runs that had it). Opened: decisions log 8/12, gate doc 2/6, runbook 1/6, local
   spec 2/12 (only in A, never in B).
4. Nothing kept beyond the minimal root.

## What the transcripts show
- Every run opened `docs/SLICES.md` and `docs/acceptance/` (data the gate parses), so those carry the conventions.
- Extra text cost money and time without changing the score: A cost 33 % more than B, with a slower median.
- 4 of 12 runs that had the decisions log appended implementation notes to it: the log grows with every change
  while helping none of them.

## Recurring failure modes → code, not prose
- **Hand-written tolerant decoders (all 9 T2 runs):** `Project` decoded nested values with synthesized `Codable`,
  so every new field in a nested type needed a custom `init(from:)`. `Project.init(from:)` now lays each stored
  value over its default (`JSONValue.decodeTolerantly`), and `TolerantDecodingTests` fails if any nested value
  stops decoding with missing keys.
- **Docs naming files that no longer exist:** the docs stage now covers this; the deleted docs' references in code
  comments were removed.
- Not turned into checks: the shadow renderer's black special case (all 9 T2 runs) only keeps today's pixels
  identical; it is a task artefact, not a repo convention.
