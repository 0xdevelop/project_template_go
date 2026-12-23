#!/usr/bin/env bash
# 在当前平台验证嵌入资源、接口文档、测试和编译，不制作安装包。
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# -gt 1 || ( -n ${1:-} && $1 != gui ) ]]; then
    echo 'Usage: ./pre_build.sh [gui]' >&2
    exit 2
fi

bash ./gen_test_ui.sh
bash ./gen_frontend.sh
bash ./gen_api_docs.sh --check

if [[ ${1:-} == gui ]]; then set -- -tags=gui; else set --; fi
go test -mod=readonly -count=1 "$@" ./...
go vet -mod=readonly "$@" ./...
go build -mod=readonly "$@" ./...
