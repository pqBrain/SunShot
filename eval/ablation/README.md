# Agent-text ablation

Rules: `PREREGISTRATION.md`. Hidden probes: `probes/`. Task prompts: `tasks/`. Runs on a Mac with Xcode and a
signed-in `claude` CLI; results stay in `$ABLATION_WORK` (default `/tmp/sunshot-ablation`), never in the repo.

```sh
git clone -b agent-text-to-checks https://github.com/pqBrain/SunShot /tmp/sunshot-eval && cd /tmp/sunshot-eval
python3 eval/ablation/harness.py prepare --src ~/dev/sunshot   # needs CLAUDE.md, the spec, .claude/ablation/root-min.md
python3 eval/ablation/harness.py probe <repo-with-reference-solution> T1   # probes must all pass first
python3 eval/ablation/harness.py run-all --jobs 3
python3 eval/ablation/harness.py audit
python3 eval/ablation/harness.py blind --out ~/dev/sunshot/.claude/ablation/blind
```
