#!/usr/bin/env bash
# 发版：前置 → 构建 → 收尾。收尾由 git_tag.sh 完成，只在前面全部通过后执行。
# 用法：./release.sh [vX.Y.Z]，触发 Actions 的 Release_Build，本机不改文件。不写版本号就自动加一。
# 其余参数由流水线使用。
set -euo pipefail
cd "$(dirname "$0")"

# 本仓配置，没有的步骤留空
prebuild=''                    # 前置，每个平台执行一次
prebuild_files=''              # 前置产物，有变化才提交
check=''                       # 各平台前置都完成后核对一次
build='build.sh release test'  # 预检、打包、验包，每个平台执行一次
keep=2                         # 保留最近几个版本，留空或 0 表示全部保留

case "${1:-}" in
    '' | auto | v*)
        version=${1:-}
        repo=$(git remote get-url origin | sed -E 's#^.*[:/]([^/:]+/[^/]+)$#\1#; s#\.git$##')
        gh workflow run release.yml -R "$repo" --ref main -f "version=${version#auto}"
        echo "已触发发版，进度见 https://github.com/$repo/actions/workflows/release.yml" ;;
    prebuild)
        [[ -n $prebuild ]] || exit 0
        bash $prebuild
        git add -- $prebuild_files
        git diff --exit-code --stat || { echo '前置步骤改动了 prebuild_files 以外的文件' >&2; exit 1; }
        git diff --cached --stat
        if git diff --cached --quiet || [[ ${DRY_RUN:-} == true ]]; then exit 0; fi
        git commit -q -m "build: 更新 $TARGET_OS/$TARGET_ARCH 前置产物"
        # 各平台同时提交，被抢先就接在后面再推
        for delay in 0 3 10 20; do
            sleep "$delay"
            git fetch -q origin main
            git rebase -q FETCH_HEAD || { git rebase --abort; echo '和 main 上的前置产物冲突' >&2; exit 1; }
            if git push -q origin HEAD:main; then exit 0; fi
        done
        exit 1 ;;
    pin)
        [[ -z $check ]] || bash $check
        version=${VERSION:-$(./git_tag.sh next)}
        ./git_tag.sh set "$version"
        [[ -z $(git ls-remote origin "refs/tags/$version") ]] || { echo "远端已有标签 ${version}，请先核对或换一个版本号" >&2; exit 1; }
        printf 'sha=%s\nversion=%s\n' "$(git rev-parse HEAD)" "$version" >> "$GITHUB_OUTPUT" ;;
    build)
        ./git_tag.sh set "$VERSION"
        [[ -z $build ]] || bash $build ;;
    publish)
        # 标签没推送过：重建草稿并传完安装包，再由 git_tag.sh 写入版本。推送过：接着公开
        if git show-ref -q --verify "refs/tags/$VERSION"; then
            git checkout -q "$VERSION"
        else
            shopt -s nullglob
            gh release delete "$VERSION" --yes 2>/dev/null || true
            gh release create "$VERSION" --draft --title "$VERSION" --notes '' dist/*
            ./git_tag.sh "$VERSION"
        fi
        gh release edit "$VERSION" --draft=false --latest --notes-file "changelog/$VERSION.md" ;;
    cleanup)
        ((keep > 0)) || exit 0
        gh release list --exclude-drafts --exclude-pre-releases --limit 100 --json tagName --jq '.[].tagName' |
            sort -rV | tail -n "+$((keep + 1))" | while read -r old; do gh release delete "$old" --yes --cleanup-tag; done ;;
    *) echo 'Usage: ./release.sh [vX.Y.Z]' >&2; exit 2 ;;
esac
