#!/usr/bin/env bash
# 仅由成功发布后的 RemoveOldRelease 调用，保留最近两次成功交付。
set -euo pipefail

repo="repos/$GITHUB_REPOSITORY"
work=$(mktemp -d "$RUNNER_TEMP/release-cleanup.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
gh api --paginate "$repo/releases?per_page=100" > "$work/releases.json"
gh api --paginate "$repo/tags?per_page=100" > "$work/tags.json"

# 旧版本只有 release/test 两个 ZIP。新版本在核验所有平台后才公开。
jq -nr --slurpfile releases "$work/releases.json" --slurpfile tags "$work/tags.json" \
  --arg current "$GITHUB_REF_NAME" --arg sha "$GITHUB_SHA" '
  def version: select(test("^v[0-9]+[.][0-9]+[.][0-9]+$")) | ltrimstr("v") | split(".") | map(tonumber);
  def complete:
    all(.assets[]; .state == "uploaded" and .size > 0) and
    any(.assets[]; .name | contains("_release_")) and
    any(.assets[]; .name | contains("_test_"));
  INDEX($tags[][]; .name) as $refs |
  ([$releases[][] | select((.draft or .prerelease) | not) | select(.tag_name | version) | select(complete)]
    | sort_by(.tag_name | version) | reverse) as $published |
  if $refs.latest.commit.sha != $sha or $refs[$current].commit.sha != $sha or $published[0].tag_name != $current
    then error("Current release or tag not ready")
  elif $published[1] == null then empty
  elif $refs[$published[1].tag_name] == null then error("Previous release tag missing")
  else $published[2:][] | "releases/\(.id)", (select($refs[.tag_name]) | "git/refs/tags/\(.tag_name)")
  end' > "$work/cleanup.txt"

while IFS= read -r target; do
    echo "Removing $target"
    gh api --method DELETE "$repo/$target"
done < "$work/cleanup.txt"
