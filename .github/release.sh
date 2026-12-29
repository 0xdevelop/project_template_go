#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./git_tag.sh
source ./scripts/package_release.sh

repo="repos/$GITHUB_REPOSITORY"
sha=$(git rev-parse HEAD)
version=$CURRENT_VERSION
draft="draft-$GITHUB_RUN_ID-$sha"
release_inventory=""
[[ $GITHUB_REF == refs/heads/main && ${TARGET_SHA:-$GITHUB_SHA} == "$sha" ]] || exit 1
[[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && -n $package_repo ]] || exit 1

release_refs() {
    refs=$(git ls-remote --refs origin refs/heads/main refs/tags/latest 'refs/tags/v*') || return 1
    head=$(awk '$2=="refs/heads/main" {print $1}' <<< "$refs")
    alias_sha=$(awk '$2=="refs/tags/latest" {print $1}' <<< "$refs")
    tag=$(awk -v ref="refs/tags/$version" '$2==ref {print $1}' <<< "$refs")
    highest=$(awk '$2~/^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/ {print substr($2,11)}' <<< "$refs" | sort -V | tail -1)
    [[ -n $head ]] || return 1
}

# 旧流水线的失败标签不能当作成功发布。只允许越过没有正式 Release 的空档。
release_baseline() {
    local published last
    [[ $head == "$sha" && -z $tag ]] || return 1
    [[ -z $highest ]] || release_newer "$highest" "$version" || return 1
    published=$(gh api --paginate "$repo/releases?per_page=100" |
        jq -r '.[] | select(.draft==false and .prerelease==false) | .tag_name |
            select(test("^v[0-9]+[.][0-9]+[.][0-9]+$"))' | sort -V | tail -1) || return 1
    if [[ -z $published ]]; then
        [[ -z $alias_sha && -z $highest ]] || return 1
        return 0
    fi
    last=$(gh api "$repo/releases/latest" --jq .tag_name) || return 1
    [[ $last == "$published" && -n $alias_sha &&
       $(awk -v ref="refs/tags/$published" '$2==ref {print $1}' <<< "$refs") == "$alias_sha" ]] ||
        { echo "最新正式版本 $published 尚未对齐两个 latest，请先恢复。" >&2; return 1; }
    git merge-base --is-ancestor "$alias_sha" "$sha"
}

release_draft() {
    local ids
    ids=$(gh api --paginate "$repo/releases?per_page=100" |
        jq -r --arg t "$draft" --arg s "$sha" --arg v "$version" '.[] | select(.tag_name==$t) |
            if .draft==true and .prerelease==false and .target_commitish==$s and .name==$v and
                .author.login=="github-actions[bot]" and .author.type=="Bot"
            then .id else error("同名草稿归属不符，停止复用") end') || return 1
    if [[ -z $ids ]]; then
        ids=$(gh api -X POST "$repo/releases" -f tag_name="$draft" -f target_commitish="$sha" \
            -f name="$version" -F body=@"changelog/$version.md" -F draft=true --jq .id) || return 1
    fi
    [[ $ids =~ ^[0-9]+$ ]] || return 1
    echo "$ids"
}

release_prepare() {
    local id
    case "$OPERATION" in
        latest|cleanup)
            version=$(gh api "$repo/releases/latest" --jq .tag_name) || return 1
            [[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
            sha=$(git rev-parse "refs/tags/$version") || return 1
            git merge-base --is-ancestor "$sha" HEAD || return 1
            if ! git cat-file -e "$sha:.github/release.sh" 2>/dev/null ||
                ! git grep -q '^package_release_files()' "$sha" -- scripts/package_release.sh; then
                echo "$version 没有本流程的发布脚本和交付清单，停止恢复和清理，保留历史版本。" >&2
                exit 1
            fi
            [[ $(git show "$sha:$VersionFile" | release_version) == "$version" ]] || return 1 ;;
        full)
            release_retry release_refs || return 1
            if [[ $tag == "$sha" ]]; then
                # 已经公开的同一提交只进回读和别名恢复。
                [[ $(gh api "$repo/releases/latest" --jq .tag_name) == "$version" ]] || return 1
            else
                release_request_matches "$sha" "$version" ||
                    { echo "发布申请的标题、版本或新增 changelog 不匹配" >&2; exit 1; }
                release_baseline || return 1
                id=$(release_retry release_draft) || return 1
                echo "draft=$id" >> "$GITHUB_OUTPUT"
                echo "build=true" >> "$GITHUB_OUTPUT"
            fi ;;
        prebuild|release|test|verify) echo "build=true" >> "$GITHUB_OUTPUT" ;;
        *) exit 2 ;;
    esac
    echo "sha=$sha" >> "$GITHUB_OUTPUT"
}

release_upload() {
    local info id
    info=$(gh api "$repo/releases/$DRAFT_ID" | jq -b -ce --arg t "$draft" --arg s "$sha" --arg f "$file" '
        select(.draft and .tag_name==$t and .target_commitish==$s) | [.assets[] | select(.name==$f)]') || return 1
    if [[ $info != '[]' ]]; then
        id=$(jq -b -er '.[0].id' <<< "$info") || return 1
        [[ $id =~ ^[0-9]+$ ]] || return 1
        if jq -b -e --arg h "$hash" '.[0] | .state=="uploaded" and .digest==("sha256:"+$h)' <<< "$info" >/dev/null; then
            if ! jq -b -e '.[0] | ((.label // "") == "" or .label == .name)' <<< "$info" >/dev/null; then
                gh api -X PATCH "$repo/releases/assets/$id" -f label='' --silent || return 1
            fi
            echo "$id"
            return
        fi
        gh api -X DELETE "$repo/releases/assets/$id" --silent || return 1
    fi
    local uploaded
    uploaded=$(gh api -X POST -H 'Content-Type: application/octet-stream' --input "$path" \
        "https://uploads.github.com/$repo/releases/$DRAFT_ID/assets?name=$file") || return 1
    jq -b -er --arg f "$file" --arg h "$hash" '
        select(.name==$f and .state=="uploaded" and .digest==("sha256:"+$h) and
            ((.label // "") == "" or .label == .name)) | .id' <<< "$uploaded"
}

release_download() {
    gh api -H 'Accept: application/octet-stream' "$repo/releases/assets/$1" > "$RUNNER_TEMP/$file" || return 1
    [[ $(package_sha256 "$RUNNER_TEMP/$file") == "$2" ]] || { echo "回读摘要不一致 $file" >&2; return 1; }
    gh api "$repo/releases/assets/$1" | jq -b -e --arg f "$file" --arg h "$2" '
        .name==$f and .state=="uploaded" and .size>0 and .digest==("sha256:"+$h) and
        ((.label // "") == "" or .label == .name)' >/dev/null ||
        { echo "附件摘要不一致 $file" >&2; return 1; }
}

release_upload_platform() {
    local mode file path id hash
    [[ $DRAFT_ID =~ ^[0-9]+$ ]] || return 1
    for mode in release test; do
        package_assets "$TARGET_OS" "$TARGET_ARCH" "$mode" "$BUILD_TARGET"
        for file in "${assets[@]}"; do
            path="$package_dir/$file"
            [[ -s $path ]] || return 1
            hash=$(package_sha256 "$path")
            id=$(release_retry release_upload)
            [[ $id =~ ^[0-9]+$ ]] || return 1
            release_retry release_download "$id" "$hash"
            cmp "$path" "$RUNNER_TEMP/$file"
            echo "Verified $file sha256:$hash"
        done
    done
}

# 发布前后核对同一组附件 ID 和摘要，避免清单变化时继续推进别名。
release_complete() {
    local inventory
    inventory=$(jq -ce --arg v "$version" --arg s "$sha" --arg t "$1" --argjson names "$names" '
        select(.target_commitish==$s and .prerelease==false and
        (if $t=="" then (.draft==false and .tag_name==$v) else (.draft and .tag_name==$t) end) and
        ([.assets[].name]|sort)==($names|sort) and
        all(.assets[]; .state=="uploaded" and .size>0 and
            (.digest|test("^sha256:[0-9a-f]{64}$")) and ((.label // "") == "" or .label == .name))) |
        [.id, ([.assets[] | [.id,.name,.size,.digest]] | sort)]') || return 1
    [[ -z $release_inventory || $inventory == "$release_inventory" ]] ||
        { echo "发布附件发生变化，停止更新 latest" >&2; return 1; }
    release_inventory=$inventory
}

release_promote() {
    local info
    info=$(gh api "$repo/releases/$DRAFT_ID") || return 1
    # PATCH 响应丢失时只回读已公开的版本。
    if jq -e '.draft==false' <<< "$info" >/dev/null; then
        release_complete '' <<< "$info" || return 1
        return 0
    fi
    release_complete "$draft" <<< "$info" || return 1
    release_refs || return 1
    release_baseline || return 1
    gh api -X PATCH "$repo/releases/$DRAFT_ID" -f tag_name="$version" -f target_commitish="$sha" \
        -F draft=false -f make_latest=true --silent
}

release_latest() {
    published=$(gh api "$repo/releases/latest") || return 1
    release_complete '' <<< "$published" || return 1
    release_refs || return 1
    [[ $tag == "$sha" && $highest == "$version" ]] || return 1
}

release_alias() {
    release_latest || return 1
    if [[ -n $alias_sha && $alias_sha != "$sha" ]]; then
        git merge-base --is-ancestor "$alias_sha" "$sha" || return 1
        gh api -X PATCH "$repo/git/refs/tags/latest" -f sha="$sha" -F force=false --silent || return 1
    elif [[ -z $alias_sha ]]; then
        gh api -X POST "$repo/git/refs" -f ref=refs/tags/latest -f sha="$sha" --silent || return 1
    fi
    [[ $(git ls-remote --refs origin refs/tags/latest | cut -f1) == "$sha" ]] || return 1
}

release_publish() {
    local manifest file id hash
    if [[ -n ${DRAFT_ID:-} ]]; then
        [[ $OPERATION == full && $DRAFT_ID =~ ^[0-9]+$ ]] || return 1
        release_retry release_promote
    else
        release_retry release_latest
        manifest=$(jq -er '.assets[] | [.name,.id,(.digest|ltrimstr("sha256:"))] | @tsv' <<< "$published")
        while read -r file id hash; do
            release_retry release_download "$id" "$hash"
        done <<< "$manifest"
    fi
    release_retry release_alias
}

case "$1:$OPERATION" in
    prepare:*) release_prepare ;;
    upload:full) release_upload_platform ;;
    publish:full|publish:latest|cleanup:full|cleanup:cleanup)
        names=$(package_release_files | jq -Rsc 'split("\n")[:-1]')
        if [[ $1 == publish ]]; then
            release_publish
        else
            release_retry release_latest || exit 1
            [[ $alias_sha == "$sha" ]] || { echo "Git latest 尚未对齐，停止清理。" >&2; exit 1; }
            GITHUB_REF_NAME="$version" GITHUB_SHA="$sha" bash ./scripts/release_cleanup.sh
        fi ;;
    *) exit 2 ;;
esac
