#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if (( $# > 1 )); then echo 'Usage: ./git_tag.sh [auto]' >&2; exit 2; fi
config=config/config.go
current=$(awk -F '"' '/^[[:space:]]*ProjectVersion[[:space:]]*=/ {print $2}' "$config")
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
remotes=$(git remote)
if [[ -z $remotes ]]; then echo '缺少发布远端' >&2; exit 1; fi

echo "$current → $next"
edit="s/^([[:space:]]*ProjectVersion[[:space:]]*=[[:space:]]*\")[^\"]+\"/\\1$next\"/"
if [[ $(uname -s) == Darwin ]]; then
    sed -E -i '' "$edit" "$config"
else
    sed -E -i "$edit" "$config"
fi
bash ./gen_api_docs.sh

# 沿用发布提交标记生成 changelog，历史记录保留。
previous=$(git log --fixed-strings --grep='Release:--:' --format='%H' -n 1 HEAD)
if [[ -z $previous ]]; then previous=$(git rev-list --max-parents=0 HEAD | tail -n 1); fi
range="$previous..HEAD"
count=$(git rev-list --count "$range")
message="Release:--: ${next}_$(date -u +%Y-%m-%d_%H:%M:%S)_UTC"
mkdir -p changelog
{
    echo "## $next ChangeLog"
    echo
    echo "- $message"
    echo "- Range: $range"
    echo "- Commits: $count"
    echo
    echo "###  commit infos"
    echo
    if (( count == 0 )); then
        echo "- (no commits between releases)"
        echo "- (no file changes)"
    else
        stat=$(git diff --shortstat "$range")
        echo "- ${stat:-(no file changes)}"
        echo
        echo '```'
        git diff --stat "$range"
        echo '```'
    fi
    echo
    echo "### commit messages"
    echo
    if (( count == 0 )); then
        echo "- (no commits between releases)"
    else
        git log --reverse --date=short --pretty=tformat:"- %ad %h %s" "$range"
    fi
} > "changelog/$next.md"

git add -- "$config" docs/api_methods.md "changelog/$next.md"
git diff --cached --check
bash ./build.sh
git diff --exit-code --stat
git commit -m "$message"
git tag --no-sign "$next"

# 一次推送分支和轻量版本标签。latest 只在 Actions 发布成功后更新。
failed=0
for remote in $remotes; do
    if ! git push --atomic "$remote" refs/heads/main "refs/tags/$next"; then
        echo "请核对远端后重试 git push --atomic $remote refs/heads/main refs/tags/$next" >&2
        failed=1
    fi
done
exit "$failed"
