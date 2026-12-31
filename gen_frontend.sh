#!/bin/bash
# 构建 frontend 下的所有页面，每个页面由各自的脚本构建。
set -e
cd "$(dirname "$0")"

bash ./gen_frontend_page.sh
bash ./gen_test_ui.sh
