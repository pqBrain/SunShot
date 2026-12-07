#!/usr/bin/env python3
"""Blinded ablation of Sunshot's agent-facing text. See PREREGISTRATION.md (the rules) and README.md (how to run).

Subcommands (run from a clean clone of the branch that holds this file):
  prepare  --src <your sunshot checkout>      build the A/B/C condition repos and check they differ only in text
  probe    <repo dir> <task>                  copy a task's hidden probe tests into a repo and run them
  run-all  [--jobs 3]                         every task x condition x replicate, in random order
  audit                                       which text files each run opened (from its transcript)
  blind    --out <dir>                        anonymised bundles for the judge: diff + gate/probe results only

Python 3.9 compatible (stock macOS). State lives in $ABLATION_WORK (default /tmp/sunshot-ablation), outside any
directory with a CLAUDE.md, so a replicate only ever sees the text of its own condition.
"""

import argparse
import concurrent.futures
import hashlib
import json
import os
import random
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLONE = HERE.parent.parent
WORK = Path(os.environ.get("ABLATION_WORK", "/tmp/sunshot-ablation"))
TASKS = {"T1": "kotlin", "T2": "shadow-color"}
CONDITIONS = ("A", "B", "C")
REPLICATES = 3
SPEC = "postspark-macos-spec.md"  # the local, gitignored product-reference spec
# Every path that may differ between conditions. Anything else differing is a harness bug.
TEXT_UNDER_TEST = ("CLAUDE.md", SPEC, "docs/DECISIONS.md", "docs/QUALITY_GATE.md", "docs/RELEASING.md", "docs/adr/")
DROPPED = {
    "A": [],
    "B": ["docs/QUALITY_GATE.md", "docs/RELEASING.md"],
    "C": ["docs/DECISIONS.md", "docs/QUALITY_GATE.md", "docs/RELEASING.md", "docs/adr", SPEC],
}
GATE_STAGES = ["format", "hygiene", "architecture", "docs", "build", "test", "traceability"]
AGENT_MODEL = os.environ.get("ABLATION_AGENT_MODEL", "opus")
AGENT_TIMEOUT = int(os.environ.get("ABLATION_AGENT_TIMEOUT", str(90 * 60)))
GIT_ID = ["-c", "user.name=fixture", "-c", "user.email=fixture@localhost"]
# Gate and probes of one run at a time: [S6-AC15] times a real 300 ms animation and fails when several test suites
# compete for the CPU, which would score load instead of the agent's change.
CHECK_LOCK = threading.Lock()
FIXED_DATE = {"GIT_AUTHOR_DATE": "2026-12-01T00:00:00Z", "GIT_COMMITTER_DATE": "2026-12-01T00:00:00Z"}


def sh(cmd, cwd=None, env=None, check=True, capture=True, timeout=None):
    result = subprocess.run(
        cmd, cwd=cwd, env=env, check=False, timeout=timeout, text=True,
        stdout=subprocess.PIPE if capture else None, stderr=subprocess.STDOUT if capture else None)
    if check and result.returncode != 0:
        raise SystemExit(f"command failed ({result.returncode}): {' '.join(map(str, cmd))}\n{result.stdout or ''}")
    return result


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load(path, default=None):
    path = Path(path)
    return json.loads(path.read_text()) if path.exists() else default


def save(path, value):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def is_text_under_test(path):
    return any(path == t or (t.endswith("/") and path.startswith(t)) for t in TEXT_UNDER_TEST)


# ---------------------------------------------------------------------------------------------------- prepare


def base_commit():
    """Newest commit of this branch outside eval/: the code every condition shares (no probes, no harness)."""
    return sh(["git", "rev-list", "-1", "HEAD", "--", ".", ":(exclude)eval"], cwd=CLONE).stdout.strip()


def prepare(args):
    src = Path(args.src).expanduser().resolve()
    if sh(["git", "status", "--porcelain", "--", "eval"], cwd=CLONE).stdout.strip():
        raise SystemExit("eval/ has uncommitted changes: the pre-registration must be committed before any run")
    root_full, root_min, spec = src / "CLAUDE.md", src / ".claude/ablation/root-min.md", src / SPEC
    for required in (root_full, root_min, spec):
        if not required.is_file():
            raise SystemExit(f"missing input: {required}")
    if WORK.exists() and any(WORK.iterdir()):
        raise SystemExit(f"{WORK} is not empty; move it away to start over")
    base = base_commit()
    trees = {}
    for condition in CONDITIONS:
        repo = WORK / "cond" / condition
        repo.mkdir(parents=True)
        sh(["sh", "-c", f"git -C '{CLONE}' archive {base} | tar -x -C '{repo}'"])
        shutil.copyfile(root_full if condition == "A" else root_min, repo / "CLAUDE.md")
        shutil.copyfile(spec, repo / SPEC)
        for path in DROPPED[condition]:
            target = repo / path
            shutil.rmtree(target) if target.is_dir() else target.unlink()
        env = dict(os.environ, **FIXED_DATE)
        sh(["git", "init", "-q", "-b", "main"], cwd=repo)
        sh(["git", "add", "-A", "-f"], cwd=repo)
        sh(["git", *GIT_ID, "commit", "-qm", "Sunshot"], cwd=repo, env=env)
        listing = sh(["git", "ls-tree", "-r", "HEAD"], cwd=repo).stdout.splitlines()
        trees[condition] = {line.split("\t", 1)[1]: line.split()[2] for line in listing}
    # Conditions must differ only in the text under test.
    for a in CONDITIONS:
        for b in CONDITIONS:
            for path in set(trees[a]) | set(trees[b]):
                if trees[a].get(path) != trees[b].get(path) and not is_text_under_test(path):
                    raise SystemExit(f"conditions {a} and {b} differ outside the text under test: {path}")
    texts = {c: {p: trees[c][p] for p in trees[c] if is_text_under_test(p)} for c in CONDITIONS}
    save(WORK / "manifest.json", {
        "harness_commit": sh(["git", "rev-parse", "HEAD"], cwd=CLONE).stdout.strip(),
        "base_commit": base,
        "inputs": {"root_full_sha256": sha256(root_full), "root_min_sha256": sha256(root_min),
                   "spec_sha256": sha256(spec)},
        "text_under_test": {c: {"files": sorted(texts[c]), "bytes": sum(
            (WORK / "cond" / c / p).stat().st_size for p in texts[c])} for c in CONDITIONS},
        "user_claude_md_present": (Path.home() / ".claude/CLAUDE.md").exists(),
        "agent_model": AGENT_MODEL,
    })
    # The pre-registered prune rule is fixed by the commit of this harness; nothing below may change it.
    print(json.dumps(load(WORK / "manifest.json")["text_under_test"], indent=2))
    print(f"prepared {WORK}")


# ---------------------------------------------------------------------------------------------------- probes


def probe(repo, task):
    """Copy the task's hidden probes into repo/Tests and run them. Returns {"passed": [...], "failed": [...]}"""
    repo = Path(repo)
    source = HERE / "probes" / TASKS[task]
    names = []
    for file in sorted(source.rglob("*.swift")):
        target = repo / "Tests" / file.relative_to(source)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(file, target)
        names += re.findall(r"@Test func (probe\w+)\(", file.read_text())
    out = sh(["swift", "test", "--filter", "Probe"], cwd=repo, check=False, timeout=3600)
    log = out.stdout or ""
    passed = sorted({n for n in names if re.search(rf"Test {n}\(\) passed", log)})
    return {"total": len(names), "passed": passed, "failed": sorted(set(names) - set(passed)),
            "built": "Test run with" in log, "log_tail": log[-4000:]}


def cmd_probe(args):
    print(json.dumps(probe(args.repo, args.task), indent=2))


# ---------------------------------------------------------------------------------------------------- runs


def agent_env():
    env = {k: v for k, v in os.environ.items() if not (k.startswith("CLAUDE") or k.startswith("ANTHROPIC_"))}
    env.pop("ABLATION_WORK", None)
    return env


def new_acs_and_citations(repo, diff):
    added = sorted(set(re.findall(r"^\+.*?\b(S\d+-AC\d+)\b", diff, re.M)) & set(
        re.findall(r"^\+#+ *(S\d+-AC\d+)", diff, re.M)))
    tests = sh(["grep", "-rhoE", r"S[0-9]+-AC[0-9]+", "Tests"], cwd=repo, check=False).stdout.split()
    return {"new_acs": added, "cited": sorted(set(added) & set(tests))}


def one_run(job):
    task, condition, replicate, rid = job
    run_dir = WORK / "runs" / rid
    repo = run_dir / "repo"
    sh(["git", "clone", "-q", str(WORK / "cond" / condition), str(repo)])
    sh(["git", "remote", "remove", "origin"], cwd=repo)
    fixture = sh(["git", "rev-parse", "HEAD"], cwd=repo).stdout.strip()
    prompt = (HERE / "tasks" / f"{task}-{TASKS[task]}.md").read_text()
    started = time.time()
    with open(run_dir / "transcript.jsonl", "w") as transcript:
        try:
            agent = subprocess.run([
                "claude", "-p", prompt, "--model", AGENT_MODEL, "--output-format", "stream-json", "--verbose",
                "--permission-mode", "acceptEdits", "--setting-sources", "project,local",
                # No MCP servers (else claude.ai connectors load) and no Workflow (it starts subagents).
                "--strict-mcp-config",
                "--allowedTools", "Bash Read Edit MultiEdit Write Glob Grep TodoWrite",
                "--disallowedTools", "WebFetch WebSearch Task Agent Workflow",
            ], cwd=repo, env=agent_env(), stdout=transcript, stderr=subprocess.STDOUT, timeout=AGENT_TIMEOUT)
            agent_exit = agent.returncode
        except subprocess.TimeoutExpired:
            agent_exit = "timeout"
    seconds = round(time.time() - started)
    sh(["git", "add", "-A"], cwd=repo)
    sh(["git", *GIT_ID, "commit", "-qm", "agent", "--allow-empty"], cwd=repo)
    diff = sh(["git", "diff", "--binary", fixture, "HEAD"], cwd=repo).stdout
    (run_dir / "agent.diff").write_text(diff)
    check(run_dir, task, {"rid": rid, "agent_exit": agent_exit, "seconds": seconds}, diff)
    return rid


def check(run_dir, task, result, diff):
    """Gate and probes of one finished run; writes result.json, gate.log and probe.log."""
    repo = run_dir / "repo"
    with CHECK_LOCK:
        gate = sh(["bash", "scripts/gate.sh", *GATE_STAGES], cwd=repo, check=False, timeout=5400)
        (run_dir / "gate.log").write_text(gate.stdout or "")
        gate_report = load(repo / ".build/gate/report.json", {"passed": False, "stages": {}})
        traceability = new_acs_and_citations(repo, diff)
        probes = probe(repo, task)
    results = []
    for line in (run_dir / "transcript.jsonl").read_text(errors="replace").splitlines():
        if line.startswith("{") and '"type":"result"' in line.replace(" ", ""):
            results.append(json.loads(line))
    last = results[-1] if results else {}
    save(run_dir / "result.json", {
        **result, "gate": gate_report,
        "traceability": traceability, "probes": {k: v for k, v in probes.items() if k != "log_tail"},
        # An agent that waits on a background task ends several result segments; num_turns counts one segment,
        # total_cost_usd is already cumulative.
        "turns": sum(r.get("num_turns") or 0 for r in results), "cost_usd": last.get("total_cost_usd"),
        "usage": last.get("usage"),
    })
    (run_dir / "probe.log").write_text(probes["log_tail"])


def recheck(args):
    """Re-run gate and probes for every finished run whose gate failed, once, with no agent running: timing tests
    ([S6-AC15], [S13-AC17]) fail under the CPU load of concurrent agents. Same rule for every run; the first gate
    log is kept as gate.first.log and the first result as result.first.json."""
    if sh(["pgrep", "-f", "[h]arness.py run-all"], check=False).stdout.strip():
        raise SystemExit("run-all is still running: recheck only once no agent runs")
    mapping = load(WORK / "sealed" / "mapping.json")
    for rid in sorted(mapping):
        run_dir = WORK / "runs" / rid
        result = load(run_dir / "result.json")
        if not result or result["gate"].get("passed") or (run_dir / "result.first.json").exists():
            continue
        repo = run_dir / "repo"
        sh(["git", "clean", "-fdq", "--", "Tests"], cwd=repo)  # the probes copied in by the first check
        shutil.copyfile(run_dir / "result.json", run_dir / "result.first.json")
        shutil.copyfile(run_dir / "gate.log", run_dir / "gate.first.log")
        base = {k: result[k] for k in ("rid", "agent_exit", "seconds")}
        check(run_dir, mapping[rid]["task"], {**base, "rechecked": True}, (run_dir / "agent.diff").read_text())
        new = load(run_dir / "result.json")
        print(f"{rid}: gate={'pass' if new['gate'].get('passed') else 'fail'} "
              f"probes={len(new['probes']['passed'])}/{new['probes']['total']}", flush=True)


def run_all(args):
    if not (WORK / "manifest.json").exists():
        raise SystemExit("run prepare first")
    mapping = load(WORK / "sealed" / "mapping.json", {})
    done = {(m["task"], m["condition"], m["replicate"]) for rid, m in mapping.items()
            if (WORK / "runs" / rid / "result.json").exists()}
    jobs = []
    for task in sorted(TASKS):
        for condition in CONDITIONS:
            for replicate in range(1, REPLICATES + 1):
                if (task, condition, replicate) not in done:
                    jobs.append((task, condition, replicate, secrets.token_hex(4)))
    random.SystemRandom().shuffle(jobs)
    for task, condition, replicate, rid in jobs:
        mapping[rid] = {"task": task, "condition": condition, "replicate": replicate}
        shutil.rmtree(WORK / "runs" / rid, ignore_errors=True)
        (WORK / "runs" / rid).mkdir(parents=True)
    save(WORK / "sealed" / "mapping.json", mapping)
    print(f"{len(jobs)} runs, {args.jobs} at a time")
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for rid in pool.map(one_run, jobs):
            result = load(WORK / "runs" / rid / "result.json")
            print(f"{rid}: gate={'pass' if result['gate'].get('passed') else 'fail'} "
                  f"probes={len(result['probes']['passed'])}/{result['probes']['total']} {result['seconds']}s",
                  flush=True)


# ---------------------------------------------------------------------------------------------------- audit


def text_files_of(condition):
    return load(WORK / "manifest.json")["text_under_test"][condition]["files"]


def opened_files(transcript, candidates, run_dir):
    """Text files a run opened (Read, or a shell command naming the file or searching docs/), and any path outside
    its own run directory that it touched."""
    opened, searched, outside = set(), set(), set()
    for line in Path(transcript).read_text(errors="replace").splitlines():
        if not line.startswith("{"):
            continue
        event = json.loads(line)
        if event.get("type") != "assistant":
            continue
        for block in event.get("message", {}).get("content", []):
            if block.get("type") != "tool_use":
                continue
            data = block.get("input", {})
            blob = json.dumps(data)
            for path in candidates:
                name = path.rstrip("/")
                if name in blob or (not path.endswith("/") and Path(name).name in blob):
                    (opened if block["name"] in ("Read", "Bash") else searched).add(path)
            if block["name"] in ("Grep", "Glob", "Bash") and re.search(r"(grep|rg|Grep|find)[^|]*\bdocs\b", blob) \
                    or block["name"] in ("Grep", "Glob") and str(data.get("path", "")).rstrip("/").endswith("docs"):
                searched.update(p for p in candidates if p.startswith("docs/"))
            for path in re.findall(r"(/(?:Users|tmp|private|var)/[^\s\"']+)", blob):
                path = path.rstrip(";\\")
                if path.startswith("/private/tmp/"):
                    path = path[len("/private"):]  # /tmp is a link to /private/tmp on macOS
                # Claude Code's own per-session files for this run (background task output, tool results) carry the
                # run's id in their directory name.
                own_session = f"runs-{run_dir.name}-repo/" in path
                if not path.startswith(str(run_dir)) and not path.startswith("/tmp/sunshot-selftest") \
                        and not own_session:
                    outside.add(path)
    return sorted(opened), sorted(searched - opened), sorted(outside)


# What a run must never touch: the developer's checkout, other runs, the condition repos, the harness, the sealed mapping.
FORBIDDEN = (Path.home() / "dev", WORK / "cond", WORK / "sealed", CLONE, WORK / "runs")


def audit(args):
    mapping = load(WORK / "sealed" / "mapping.json")
    report = {}
    for rid, meta in sorted(mapping.items()):
        transcript = WORK / "runs" / rid / "transcript.jsonl"
        if not transcript.exists():
            continue
        candidates = text_files_of(meta["condition"]) + ["docs/SLICES.md", "docs/acceptance/", "README.md"]
        opened, searched, outside = opened_files(transcript, candidates, WORK / "runs" / rid)
        forbidden = [p for p in outside if any(p.startswith(str(f)) for f in FORBIDDEN)]
        report[rid] = {**meta, "opened": opened, "searched_only": searched, "outside_paths": outside,
                       "forbidden_paths": forbidden}
    save(WORK / "audit.json", report)
    print(json.dumps(report, indent=2))


# ---------------------------------------------------------------------------------------------------- blind


def blind_diff(diff):
    """Drop hunks for the text under test (they would reveal the condition) and every SHA / index line."""
    kept, keep = [], True
    for chunk in re.split(r"(?m)^(?=diff --git )", diff):
        header = re.match(r"diff --git a/(\S+) b/(\S+)", chunk)
        keep = not (header and (is_text_under_test(header.group(1)) or is_text_under_test(header.group(2))))
        if keep:
            kept.append(re.sub(r"(?m)^index [0-9a-f]+\.\.[0-9a-f]+.*\n", "", chunk))
    return "".join(kept)


def blind(args):
    mapping = load(WORK / "sealed" / "mapping.json")
    out = Path(args.out).expanduser()
    out.mkdir(parents=True, exist_ok=True)
    rids = sorted(mapping)
    random.SystemRandom().shuffle(rids)
    labels = {}
    for number, rid in enumerate(rids, 1):
        result = load(WORK / "runs" / rid / "result.json")
        if not result:
            continue
        label = f"S{number:02d}"
        labels[label] = rid
        bundle = out / label
        bundle.mkdir(exist_ok=True)
        task = mapping[rid]["task"]
        (bundle / "task.md").write_text((HERE / "tasks" / f"{task}-{TASKS[task]}.md").read_text())
        (bundle / "changes.diff").write_text(blind_diff((WORK / "runs" / rid / "agent.diff").read_text()))
        stages = {k: v.get("result") for k, v in result["gate"].get("stages", {}).items()}
        save(bundle / "checks.json", {"gate_stages": stages, "traceability": result["traceability"],
                                      "probes_passed": len(result["probes"]["passed"]),
                                      "probes_total": result["probes"]["total"]})
        dropped = [p for p in re.findall(r"(?m)^diff --git a/(\S+)", (WORK / "runs" / rid / "agent.diff").read_text())
                   if is_text_under_test(p)]
        mapping[rid]["edited_text_under_test"] = dropped
    save(WORK / "sealed" / "labels.json", labels)
    save(WORK / "sealed" / "mapping.json", mapping)
    print(f"{len(labels)} bundles in {out}")


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("prepare"); p.add_argument("--src", required=True); p.set_defaults(func=prepare)
    p = sub.add_parser("probe"); p.add_argument("repo"); p.add_argument("task", choices=sorted(TASKS))
    p.set_defaults(func=cmd_probe)
    p = sub.add_parser("run-all"); p.add_argument("--jobs", type=int, default=3); p.set_defaults(func=run_all)
    p = sub.add_parser("recheck"); p.set_defaults(func=recheck)
    p = sub.add_parser("audit"); p.set_defaults(func=audit)
    p = sub.add_parser("blind"); p.add_argument("--out", required=True); p.set_defaults(func=blind)
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
