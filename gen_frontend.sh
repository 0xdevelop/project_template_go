#!/bin/bash
# 构建 frontend 和 frontend/test_ui 两个页面的嵌入资源。
set -e

project_path=$(cd "$(dirname "$0")" && pwd)
bun_tmp_path="${project_path}/tmp/frontend-bun-tmp"
bun_cache_path="${project_path}/tmp/frontend-bun-cache"

if ! command -v bun >/dev/null 2>&1; then
    echo "bun is required to build frontend"
    exit 1
fi

mkdir -p "${bun_tmp_path}" "${bun_cache_path}"

for web_path in frontend/test_ui/web frontend; do
    echo "build ${web_path}"
    (
        cd "${project_path}/${web_path}"
        TMPDIR="${bun_tmp_path}" \
        BUN_INSTALL_CACHE_DIR="${bun_cache_path}" \
        XDG_CACHE_HOME="${bun_cache_path}" \
        bun run build
    )
done
