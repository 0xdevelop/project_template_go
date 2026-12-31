#!/bin/bash
# 构建 frontend 下的所有页面：每个带 package.json 的目录各执行一次 bun run build。
set -e

project_path=$(cd "$(dirname "$0")" && pwd)
bun_tmp_path="${project_path}/tmp/frontend-bun-tmp"
bun_cache_path="${project_path}/tmp/frontend-bun-cache"

if ! command -v bun >/dev/null 2>&1; then
    echo "bun is required to build frontend"
    exit 1
fi

mkdir -p "${bun_tmp_path}" "${bun_cache_path}"

cd "${project_path}"
web_paths=$(find frontend \( -name node_modules -o -name dist \) -prune -o -name package.json -exec dirname {} \; | sort)
for web_path in ${web_paths}; do
    echo "build ${web_path}"
    (
        cd "${web_path}"
        TMPDIR="${bun_tmp_path}" \
        BUN_INSTALL_CACHE_DIR="${bun_cache_path}" \
        XDG_CACHE_HOME="${bun_cache_path}" \
        bun run build
    )
done
