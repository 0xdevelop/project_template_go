"""用模拟的 gh 检查 requeue.sh。用法：python3 .github/scripts/test_requeue.py"""
import json, os, pathlib, stat, subprocess, sys, tempfile, unittest

HERE = pathlib.Path(__file__).resolve().parent
QUEUE = "The job was not acquired by Runner of type hosted even after multiple attempts"

FAKE_GH = r'''#!/usr/bin/env python3
import json, os, re, subprocess, sys
path = os.environ["FAKE_STATE"]
state = json.load(open(path))
args = sys.argv[1:]
def save(): json.dump(state, open(path, "w"))
def reply(body):
    if "--jq" in args:
        p = subprocess.run(["jq", "-r", args[args.index("--jq") + 1]], input=json.dumps(body), text=True, capture_output=True)
        sys.stdout.write(p.stdout); sys.stderr.write(p.stderr); sys.exit(p.returncode)
    print(json.dumps(body))
state["calls"] += 1
if state["flaky"] and state["calls"] % 3 == 0:
    save(); sys.exit(1)
if args[:2] == ["run", "rerun"]:
    assert "--failed" in args
    state["log"].append("rerun"); state["attempt"] += 1; state["polls"] = 0; state["cancelled"] = False
    save(); sys.exit(0)
if args[:2] == ["run", "cancel"]:
    state["log"].append("cancel"); state["cancelled"] = True; save(); sys.exit(0)
url = next(a for a in args if a.startswith("repos/"))
frames = state["attempts"].get(str(state["attempt"]), [[]])
def jobs(number):
    frames = state["attempts"][str(number)]
    current = frames[min(state["polls"], len(frames) - 1)] if number == state["attempt"] else frames[-1]
    if number == state["attempt"] and state["cancelled"]:
        current = [dict(j, status="completed", conclusion=j.get("conclusion") or "cancelled") for j in current]
    return current
if m := re.search(r"/attempts/(\d+)/jobs", url):
    body = {"jobs": jobs(int(m[1]))}; state["polls"] += 1; save(); reply(body)
elif m := re.search(r"/check-runs/(\d+)/annotations", url):
    reply([{"annotation_level": "failure", "message": state["notes"].get(m[1], "boom")}])
elif "/git/ref/heads/" in url:
    reply({"object": {"sha": state["head"]}})
else:
    now = jobs(state["attempt"])
    done = bool(now) and all(j["status"] == "completed" for j in now)
    reply({"status": "completed" if done else "in_progress", "run_attempt": state["attempt"], "head_branch": "main", "head_sha": "aaa"})
'''


def job(id, conclusion=None, runner=0, steps=0, own=False):
    status = "completed" if conclusion else ("in_progress" if runner else "queued")
    return {"id": id, "status": status, "conclusion": conclusion, "runner_id": runner, "steps": [{}] * steps,
            "labels": ["self-hosted", "macOS", "ARM64"] if own else ["macos-15"]}


OK = job(1, "success", 5, 7)
NO_RUNNER = job(2, "cancelled")


class Requeue(unittest.TestCase):
    def run_script(self, attempts, attempt=1, notes=None, head="aaa", flaky=False, **env):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / "gh").write_text(FAKE_GH)
            (root / "gh").chmod(0o755)
            (root / "sleep").write_text("#!/bin/sh\n")
            (root / "sleep").chmod(0o755)
            state = root / "state.json"
            state.write_text(json.dumps({"attempts": attempts, "attempt": attempt, "notes": notes or {"2": QUEUE}, "head": head,
                                         "flaky": flaky, "calls": 0, "polls": 0, "cancelled": False, "log": []}))
            result = subprocess.run(["bash", str(HERE / "requeue.sh")], text=True, capture_output=True, timeout=60, env={
                **os.environ, "PATH": f"{root}:{os.environ['PATH']}", "FAKE_STATE": str(state), "GITHUB_REPOSITORY": "o/r",
                "RUN_ID": "9", "RUN_ATTEMPT": str(env.pop("RUN_ATTEMPT", attempt)), "PICKUP_SECONDS": "30", **env})
            return result.returncode, json.loads(state.read_text())["log"], result.stdout + result.stderr

    def check(self, want_code, want_log, *args, **kwargs):
        code, log, output = self.run_script(*args, **kwargs)
        self.assertEqual((code, log), (want_code, want_log), output)

    def test_own_runner_takes_over(self):
        self.check(0, ["rerun"], {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3, own=True)], [OK, job(3, "success", 8, 7, own=True)]]})

    def test_second_round_on_own_runner_is_watched(self):
        first, second = job(3, "success", 8, 7, own=True), job(6, own=True)
        self.check(0, ["rerun", "cancel", "rerun"],
                   {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3, own=True)], [OK, job(3, runner=8, own=True)], [OK, first, second]],
                    "3": [[OK, job(7, "success", 6, 7)]]})

    def test_offline_own_runner_returns_to_official(self):
        self.check(0, ["rerun", "cancel", "rerun"],
                   {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3, own=True)]], "3": [[OK, job(4)], [OK, job(4, "success", 6, 7)]]})

    def test_official_queue_again_moves_to_own_runner(self):
        self.check(0, ["rerun"], {"3": [[OK, NO_RUNNER]], "4": [[OK, job(3, "success", 8, 7, own=True)]]}, attempt=3)

    def test_real_failure_is_left_alone(self):
        self.check(0, [], {"1": [[OK, job(2, "failure", 6, 4)]]})

    def test_real_failure_next_to_queue_failure_is_left_alone(self):
        self.check(0, [], {"1": [[job(1, "failure", 5, 4), NO_RUNNER]]})

    def test_failure_on_own_runner_is_left_alone(self):
        self.check(0, [], {"2": [[OK, job(3, "failure", 8, 4, own=True)]]}, attempt=2)

    def test_unknown_reason_without_runner_is_left_alone(self):
        self.check(0, [], {"1": [[OK, NO_RUNNER]]}, notes={"2": "The workflow was cancelled by a user"})

    def test_other_running_jobs_are_never_cancelled(self):
        busy, waiting = job(4, runner=6), job(3, own=True)
        self.check(0, ["rerun"], {"1": [[NO_RUNNER, job(5, "cancelled")]], "2": [[busy, waiting]] * 12 + [[job(4, "success", 6, 7), job(3, "success", 8, 7, own=True)]]},
                   notes={"2": QUEUE, "5": QUEUE})

    def test_pull_request_stays_on_official(self):
        self.check(0, ["rerun"], {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3)], [OK, job(3, "success", 6, 7)]]})

    def test_already_rerun_by_someone(self):
        self.check(0, [], {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3)]]}, attempt=2, RUN_ATTEMPT=1)

    def test_moved_branch(self):
        self.check(0, [], {"1": [[OK, NO_RUNNER]]}, head="bbb", REQUIRE_HEAD="true")

    def test_limit_is_reported(self):
        self.check(1, [], {"8": [[OK, NO_RUNNER]]}, attempt=8)

    def test_unstable_api(self):
        self.check(0, ["rerun"], {"1": [[OK, NO_RUNNER]], "2": [[OK, job(3, "success", 8, 7, own=True)]]}, flaky=True)


if __name__ == "__main__":
    unittest.main()
