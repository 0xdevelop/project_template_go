#!/usr/bin/env python3
"""Offline regression checks for the release and tag retention policy."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
(repo / "tmp").mkdir(exist_ok=True)


def release(number, **overrides):
    tag = f"v0.0.{number}"
    assets = [{"name": f"project_template_go_linux_{mode}_{tag}.zip", "state": "uploaded", "size": 8}
              for mode in ("release", "test")]
    return dict({"id": number, "tag_name": tag, "assets": assets}, **overrides)


def tag(name, sha="head"):
    return {"name": name, "commit": {"sha": sha}}


def packaged_release(number, sha, linux_gui=True):
    names = subprocess.check_output(
        ["bash", "-c", 'source scripts/package_release.sh; package_release_files "$1"', "_", f"v0.0.{number}"],
        cwd=repo, env={"PATH": os.environ["PATH"], "GITHUB_REPOSITORY": "owner/repo"}, text=True)
    assets = [{"name": name, "state": "uploaded", "size": 8} for name in names.splitlines()
              if linux_gui or "_gui_linux_" not in name]
    return release(number, target_commitish=sha, assets=assets)


with tempfile.TemporaryDirectory(prefix="cleanup-test-", dir=repo / "tmp") as directory:
    root = Path(directory)
    gh = root / "gh"
    gh.write_text("""#!/bin/bash
set -eu
case "$*" in
    'api --paginate repos/owner/repo/releases?per_page=100') target=releases ;;
    'api --paginate repos/owner/repo/tags?per_page=100') target=tags ;;
    'api --method DELETE repos/owner/repo/'*) target=${4#repos/owner/repo/}; echo "$target" >> "$RUNNER_TEMP/calls" ;;
    *) exit 99 ;;
esac
if [[ "$target" == "$FAIL" ]]; then exit 22; fi
if [[ "$2" == --paginate ]]; then cat "$RUNNER_TEMP/$target.json"; fi
""")
    gh.chmod(0o755)
    legacy_sha = "a" * 40
    git = root / "git"
    git.write_text(f"""#!/bin/bash
[[ "$*" == 'rev-parse --verify -q {legacy_sha}:scripts/package_release.sh' ]] || exit 1
echo 599cfeef2ecb2acb48df716ceb3f9c992967ff1d
""")
    git.chmod(0o755)
    current, previous, old = release(12), release(9), release(2)
    refs = [tag("latest"), tag("v0.0.12"), tag("v0.0.9"), tag("v0.0.2")]
    history = [previous, current, old]
    deletes = ["releases/2", "git/refs/tags/v0.0.2"]
    full = packaged_release(12, "head")
    legacy = packaged_release(9, legacy_sha, linux_gui=False)
    mixed = [full, legacy, old]
    mixed_refs = [*refs[:2], tag("v0.0.9", legacy_sha), refs[-1]]
    incomplete = packaged_release(11, "b" * 40, linux_gui=False)
    cases = [
        ("keep prior 12-file release", mixed, mixed_refs, "", 0, deletes),
        ("prior 12-file tag missing", mixed, refs[:2], "", 5, []),
        ("prior 12-file tag changed", mixed, refs, "", 5, []),
        ("missing Linux GUI files", mixed + [incomplete], mixed_refs + [tag("v0.0.11", "b" * 40)], "", 0, deletes),
        ("first", [current], refs, "", 0, []),
        ("two", [current, previous], refs, "", 0, []),
        ("gap and numeric order", history, refs + [tag("v0.0.11")], "", 0, deletes),
        ("skip drafts", history + [release(11, draft=True)], refs, "", 0, deletes),
        ("skip prereleases", history + [release(11, prerelease=True)], refs, "", 0, deletes),
        ("skip incomplete", history + [release(11, assets=current["assets"][:1])], refs, "", 0, deletes),
        ("skip wrong filenames", history + [release(11, assets=old["assets"])], refs, "", 0, deletes),
        ("skip extra asset", history + [release(11, assets=release(11)["assets"] + old["assets"][:1])], refs, "", 0, deletes),
        ("skip non-version", history + [release(1, tag_name="nightly")], refs, "", 0, deletes),
        ("release not visible", [previous, old], refs, "", 5, []),
        ("newer release visible", history + [release(13)], refs, "", 5, []),
        ("latest stale", history, refs[1:] + [tag("latest", "old")], "", 5, []),
        ("missing previous tag", history, refs[:2], "", 5, []),
        ("old tag gone", history, refs[:-1], "", 0, deletes[:1]),
        ("release inventory failure", history, refs, "releases", 22, []),
        ("tag inventory failure", history, refs, "tags", 22, []),
        ("release deletion failure", history, refs, deletes[0], 22, deletes[:1]),
        ("tag deletion failure", history, refs, deletes[1], 22, deletes),
    ]
    for name, releases, tags, fail, status, expected in cases:
        for inventory, values in (("releases", releases), ("tags", tags)):
            pages = [values[:1], values[1:]]
            (root / f"{inventory}.json").write_text("\n".join(map(json.dumps, pages)))
        (root / "calls").write_text("")
        env = {"PATH": directory + os.pathsep + os.environ["PATH"], "FAIL": fail,
               "RUNNER_TEMP": directory, "GITHUB_REPOSITORY": "owner/repo",
               "GITHUB_REF_NAME": current["tag_name"], "GITHUB_SHA": "head"}
        result = subprocess.run(["bash", str(repo / "scripts/release_cleanup.sh")],
                                env=env, cwd=root, capture_output=True, text=True)
        calls = (root / "calls").read_text().splitlines()
        assert result.returncode == status, (name, result.returncode, result.stderr)
        assert calls == expected, (name, calls)
    print(f"{len(cases)} cleanup regression cases PASS; no real git/gh deletion")
