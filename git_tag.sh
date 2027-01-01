#!/usr/bin/env bash
# 收尾：改版本号、写 changelog、提交、打标签，一次推送。由 release.sh 在构建全部通过后调用。
# 用法：git_tag.sh vX.Y.Z        发布这个版本
#       git_tag.sh next          输出下一个版本号
#       git_tag.sh set vX.Y.Z    只改版本号，供构建使用
set -euo pipefail
cd "$(dirname "$0")"

# 本仓配置
config='config/config.go'   # 版本号所在文件
key='ProjectVersion'        # 版本号的键
sync=''                     # 把版本号同步到其他文件的脚本，没有就留空
sync_files=''               # 它会改的文件，和版本号一起提交

# 在本机直接执行时，走完整的发版流程
if [[ -z ${GITHUB_ACTIONS:-} ]]; then exec ./release.sh "$@"; fi

pattern="(${key}\"?[[:space:]]*[:=][[:space:]]*\")(v[0-9]+\.[0-9]+\.[0-9]+)\""
current=$(sed -nE "s/^.*$pattern.*/\2/p" "$config")
[[ $current =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "$config 里读不到唯一的版本号" >&2; exit 1; }

# 除了版本号所在文件和 sync_files，还有哪些文件有改动
others() {
    local file skip=()
    for file in "$config" $sync_files; do skip+=(":(exclude)$file"); done
    git status --porcelain --untracked-files=all -- . "${skip[@]}"
}

set_version() {
    [[ $1 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $1 != "$current" &&
        $(printf '%s\n' "$current" "$1" | sort -V | tail -1) == "$1" ]] ||
        { echo "版本号格式应为 vX.Y.Z，且高于 $current" >&2; exit 2; }
    sed -E "s/$pattern/\1$1\"/" "$config" > "$config.new"
    mv "$config.new" "$config"
    [[ -n $sync ]] || return 0
    local before
    before=$(others)
    bash $sync
    [[ $(others) == "$before" ]] || { echo "$sync 改了 sync_files 以外的文件：" >&2; others >&2; exit 1; }
}

case "${1:-}" in
    next)
        IFS=. read -r major minor patch <<< "${current#v}"
        patch=$((patch + 1))
        if ((patch == 1000)); then patch=0 minor=$((minor + 1)); fi
        if ((minor == 1000)); then minor=0 major=$((major + 1)); fi
        echo "v$major.$minor.$patch" ;;
    set) set_version "${2:-}" ;;
    v*)
        set_version "$1"
        mkdir -p changelog
        since=$(git for-each-ref --format='%(refname)..' refs/tags/latest) # 从上次发版算起，没有就取全部
        {
            printf '## %s ChangeLog\n\n' "$1"
            git log --reverse --format='- %as %h %s' "${since}HEAD"
        } > "changelog/$1.md"
        git add -- "$config" $sync_files "changelog/$1.md"
        git commit -q -m "Release:--: $1_$(date -u +%Y-%m-%d_%H:%M:%S)_UTC"
        git tag "$1"
        git tag -f latest
        # 版本提交和标签要么都写入，要么都不写入；main 有新提交时会被拒绝
        git push --atomic origin HEAD:main "refs/tags/$1" +refs/tags/latest ||
            { echo "推送没有成功。如果 $1 构建期间 main 有新提交，请重新发版，只重跑失败的任务没有用" >&2; exit 1; } ;;
    *) echo 'Usage: git_tag.sh vX.Y.Z | next | set vX.Y.Z' >&2; exit 2 ;;
esac
