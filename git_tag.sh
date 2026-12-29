#!/usr/bin/env bash
set -euo pipefail
release_retry() {
    local delay
    for delay in 0 3 10 20; do
        if (( delay )); then sleep "$delay"; fi
        if "$@"; then return 0; fi
    done
    return 1
}

release_version() {
    awk -F '"' '/^[[:space:]]*ProjectVersion[[:space:]]*=/ {print $2; n++} END {if(n!=1) exit 1}'
}

release_newer() {
    [[ $1 != "$2" && $(printf '%s\n' "$1" "$2" | sort -V | tail -1) == "$2" ]] || return 1
}

# 只认完整的脚本标题。旧标记仍用于失败恢复和历史变更过滤。
release_title_pattern='^(Prepare release|Release:--:) (v(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*))_'
release_title_pattern+='[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])_([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]_UTC$'
config=config/config.go

# Prepare 与旧草稿核验都读取申请提交本身，不使用当前工作树的版本。
release_request_matches() {
    local commit=$1 expected=$2 log="changelog/$2.md" title prior actual
    title=$(git log -1 --format=%s "$commit") || return 1
    [[ $title =~ $release_title_pattern && ${BASH_REMATCH[2]} == "$expected" ]] || return 1
    [[ $(git diff --diff-filter=A --name-only "$commit^" "$commit" -- "$log") == "$log" ]] || return 1
    [[ $(git cat-file -s "$commit:$log") -gt 0 ]] || return 1
    prior=$(git show "$commit^:$config" | release_version) || return 1
    actual=$(git show "$commit:$config" | release_version) || return 1
    [[ $actual == "$expected" && $prior =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
    release_newer "$prior" "$actual"
}

[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0
cd "$(dirname "$0")"
if (( $# > 1 )); then echo 'Usage: ./git_tag.sh [auto]' >&2; exit 2; fi
current=$(release_version < "$config")
if [[ ! $current =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "无法读取 $config 中的版本号" >&2
    exit 1
fi

IFS=. read -r major minor patch <<< "${current#v}"
# 保留旧版只读查询。实际清理由 Actions 按成功发布的版本决定。
if [[ ${1:-} == -get_pre_del_tag_name ]]; then
    if (( patch == 0 )); then
        if (( minor == 0 )); then
            if (( major == 0 )); then echo '没有更早版本' >&2; exit 1; fi
            major=$((major - 1))
            minor=1000
        fi
        minor=$((minor - 1))
        patch=1000
    fi
    echo "Pre Del Tag With  $major.$minor.$((patch - 1))"
    exit 0
fi

# 只从配置向前递增，发布失败也保留已写入的版本。
patch=$((patch + 1))
if (( patch == 1000 )); then patch=0; minor=$((minor + 1)); fi
if (( minor == 1000 )); then minor=0; major=$((major + 1)); fi
next="v$major.$minor.$patch"
case "${1:-auto}" in
    auto) ;;
    *) echo 'Usage: ./git_tag.sh [auto]' >&2; exit 2 ;;
esac

changes=$(git status --porcelain --untracked-files=all)
if [[ $(git symbolic-ref --quiet --short HEAD) != main || -n $changes ]]; then
    echo '请先核对并提交在途改动，在干净的 main 上发版。' >&2
    exit 1
fi
if git show-ref --verify --quiet "refs/tags/$next"; then
    echo "版本号已使用: $next" >&2
    exit 1
fi
release_retry git fetch --no-tags origin refs/heads/main
[[ $(git rev-parse HEAD) == "$(git rev-parse FETCH_HEAD)" ]] ||
    { echo "请先同步 origin/main，再单独推送升版提交" >&2; exit 1; }
refs=$(git ls-remote --refs origin refs/tags/latest 'refs/tags/v*')
previous=$(awk '$2=="refs/tags/latest" {print $1}' <<< "$refs")
versions=$(awk '$2~/^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/ {print substr($2,11)}' <<< "$refs" | sort -Vr)
highest=$(head -1 <<< "$versions")
if [[ -n $highest || -n $previous ]]; then
    baseline=$(awk -v p="$previous" '$1==p && $2~/^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/ {print substr($2,11)}' <<< "$refs")
    [[ $baseline =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] && git merge-base --is-ancestor "$previous" HEAD ||
        { echo "请核对远端 latest、版本标签及 main 历史" >&2; exit 1; }
    release_newer "$highest" "$next" ||
        { echo "远端版本 $highest 已达到或超过 $next" >&2; exit 1; }
    # 旧链可能只留下版本标签。是否存在尚未补 latest 的 Release 由 Actions 查证。
    if [[ $highest != "$baseline" ]]; then
        echo "版本标签 $highest 超前于 ${baseline}，Actions 将核对公开 Release。"
    fi
fi
[[ ! -e changelog/$next.md ]] || { echo "changelog/$next.md 已存在，停止升版。" >&2; exit 1; }
echo "$current → $next"
edit="s/^([[:space:]]*ProjectVersion[[:space:]]*=[[:space:]]*\")[^\"]+\"/\\1$next\"/"
if [[ $(uname -s) == Darwin ]]; then
    sed -E -i '' "$edit" "$config"
else
    sed -E -i "$edit" "$config"
fi
bash ./gen_api_docs.sh

# 变更从最近成功交付的 latest 起算，包含中途失败版本的修复。
if [[ -z $previous ]]; then previous=$(git rev-list --max-parents=0 HEAD | tail -n 1); fi
range="$previous..HEAD"
paths=(. ':(exclude,glob)changelog/v*.md')
messages=$(git log --reverse --date=short --pretty=tformat:'%ad %h %s' "$range" |
    while read -r day hash title; do
        [[ $title =~ $release_title_pattern ]] && continue
        printf -- '- %s %s %s\n' "$day" "$hash" "$title"
    done)
count=$(awk 'NF {n++} END {print n+0}' <<< "$messages")
message="Prepare release ${next}_$(date -u +%Y-%m-%d_%H:%M:%S)_UTC"
mkdir -p changelog
{
    echo "## $next ChangeLog"
    echo
    echo "- Range: $range"
    echo "- Commits: $count"
    echo
    echo "###  commit infos"
    echo
    stat=$(git diff --shortstat "$range" -- "${paths[@]}")
    echo "- ${stat:-(no file changes)}"
    if [[ -n $stat ]]; then
        echo
        echo '```'
        git diff --stat "$range" -- "${paths[@]}"
        echo '```'
    fi
    echo
    echo "### commit messages"
    echo
    printf '%s\n' "${messages:-- (no commits between releases)}"
} > "changelog/$next.md"

bash ./build.sh
git diff --cached --quiet
git add -- "$config" docs/api_methods.md "changelog/$next.md"
git diff --cached --check
git diff --exit-code --stat
git commit -m "$message" -- "$config" docs/api_methods.md "changelog/$next.md"
sha=$(git rev-parse HEAD)
git push --no-follow-tags origin "$sha:refs/heads/main" ||
    { echo "请核对远端后重推同一提交 ${sha}，不要重复升版" >&2; exit 1; }
echo "$next 发布申请已推送到 main，正式发布以 Actions 的 Release_Build 回读结果为准。"
