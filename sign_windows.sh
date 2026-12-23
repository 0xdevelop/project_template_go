#!/bin/bash
set -e

if [[ $# -ne 3 || ! -f "$1" || ! "$2" =~ ^[[:xdigit:]]{40}$ || -z "$3" ]]; then
    echo '用法：bash ./sign_windows.sh <程序.exe> <证书 SHA-1 指纹> <RFC 3161 时间戳地址>' >&2
    exit 1
fi

# 保留 SignTool 的斜杠参数，避免 MSYS2 将它们转换为文件路径。
export MSYS2_ARG_CONV_EXCL='/'
signtool.exe sign /sha1 "$2" /fd SHA256 /tr "$3" /td SHA256 "$1"
signtool.exe verify /pa /v "$1"
