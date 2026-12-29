#!/usr/bin/env bash
# 仅由成功发布后的 RemoveOldRelease 调用，保留最近两次成功交付。
set -euo pipefail

repo="repos/$GITHUB_REPOSITORY"
work=$(mktemp -d "$RUNNER_TEMP/release-cleanup.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
gh api --paginate "$repo/releases?per_page=100" > "$work/releases.json"
gh api --paginate "$repo/tags?per_page=100" > "$work/tags.json"

# 新版本按打包脚本的完整清单核对，缺件的版本不参与清理。
cd "$(dirname "$0")/.."
source ./git_tag.sh
source ./scripts/package_release.sh
names=$(package_release_files 'v{version}' | jq -Rsc 'split("\n")[:-1]')
# v0.0.24 和 v0.0.25 使用同一份 12 件打包脚本。只读 Git 对象 ID，
# 不执行历史代码，也不把后来缺四件 Linux 桌面包的版本判为完整。
legacy_package_blob=599cfeef2ecb2acb48df716ceb3f9c992967ff1d
legacy=$(jq -r '.[] | select((.assets | length) == 12) | .target_commitish | strings |
    select(test("^[0-9a-f]{40}$"))' "$work/releases.json" |
    while read -r commit; do
        if [[ $(git rev-parse --verify -q "$commit:scripts/package_release.sh") == "$legacy_package_blob" ]]; then
            echo "$commit"
        fi
    done | jq -Rsc 'split("\n")[:-1]')
jq -nr --slurpfile releases "$work/releases.json" --slurpfile tags "$work/tags.json" \
  --arg product "$product_name" --argjson names "$names" --argjson legacy "$legacy" \
  --arg current "$GITHUB_REF_NAME" --arg sha "$GITHUB_SHA" '
  def version: select(test("^v[0-9]+[.][0-9]+[.][0-9]+$")) | ltrimstr("v") | split(".") | map(tonumber);
  def complete($refs):
    ([.assets[].name] | sort) as $files |
    .tag_name as $v | .target_commitish as $commit |
    ([$names[] | sub("\\{version\\}"; $v[1:])] | sort) as $expected |
    all(.assets[]; .state == "uploaded" and .size > 0) and
    ($files == $expected or
     (($legacy | index($commit)) != null and
      $files == ($expected | map(select(startswith($product + "_gui_linux_") | not))) and
      (if $refs[$v] != null and $refs[$v].commit.sha != $commit then error("Historical release tag mismatch") else true end)) or
     $files == ["\($product)_linux_release_\($v).zip", "\($product)_linux_test_\($v).zip"]);
  INDEX($tags[][]; .name) as $refs |
  ([$releases[][] | select((.draft or .prerelease) | not) | select(.tag_name | version) | select(complete($refs))]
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

# 草稿不占正式版保留名额。仅处理本仓自动生成、已有后续成功版的失败申请。
jq -cS '.[] | select(.draft == true and .prerelease == false and has("published_at") and .published_at == null and
    .author.login == "github-actions[bot]" and .author.type == "Bot" and
    (.id | type == "number") and (.body | type == "string"))' \
    "$work/releases.json" > "$work/drafts.jsonl"
while IFS= read -r candidate; do
    fields=$(jq -r '[.id, .tag_name, .target_commitish, .name] | @tsv' <<< "$candidate")
    IFS=$'\t' read -r id tag target version <<< "$fields"
    [[ $id =~ ^[1-9][0-9]*$ && $tag =~ ^draft-([1-9][0-9]*)-([0-9a-f]{40})$ ]] || continue
    run=${BASH_REMATCH[1]}
    [[ $run != "$GITHUB_RUN_ID" && $target == "${BASH_REMATCH[2]}" && $target != "$GITHUB_SHA" ]] || continue
    [[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
    release_newer "$version" "$GITHUB_REF_NAME" || continue
    git merge-base --is-ancestor "$target" "$GITHUB_SHA" || continue
    release_request_matches "$target" "$version" || continue
    git show "$target:changelog/$version.md" > "$work/changelog"
    jq -e --rawfile body "$work/changelog" '.body == $body' <<< "$candidate" >/dev/null || continue

    gh api "$repo/actions/runs/$run" > "$work/run.json" || exit 1
    event=$(jq -er --argjson id "$run" --arg repo "$GITHUB_REPOSITORY" --arg target "$target" '
        select(.id == $id and .repository.full_name == $repo and .head_repository.full_name == $repo and
        .name == "Release_Build" and (.path == ".github/workflows/release.yml" or
            .path == ".github/workflows/release.yml@main" or .path == ".github/workflows/release.yml@refs/heads/main") and
        .head_branch == "main" and .head_sha == $target and .status == "completed" and
        (.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out")) | .event
    ' "$work/run.json") || continue
    [[ $event == push || $event == workflow_dispatch ]] || continue
    # 手动运行还要证明走过 full。旧流程可用实际执行过的草稿上传步骤确认。
    if [[ $event == workflow_dispatch ]]; then
        gh api --paginate "$repo/actions/runs/$run/jobs?per_page=100" > "$work/jobs.json" || exit 1
        jq -se --argjson id "$run" --arg target "$target" '
            any(.[].jobs[]; .run_id == $id and .head_sha == $target and
                any(.steps[]?; .conclusion == "success" and
                    (.name == "Prepare full" or .name == "Upload and verify draft assets")))
        ' "$work/jobs.json" >/dev/null || continue
    fi

    # 按 ID 重新读取完整记录。期间公开、编辑或追加附件的草稿全部保留。
    fresh=$(gh api "$repo/releases/$id" | jq -cS .) || exit 1
    [[ $fresh == "$candidate" ]] || continue
    echo "Removing superseded draft $version (release $id, run $run)"
    gh api --method DELETE "$repo/releases/$id"
done < "$work/drafts.jsonl"
