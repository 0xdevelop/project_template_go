#!/bin/bash
set -e

if [[ $# -ne 2 || ! -d "$1" || "$1" != *.app || -z "$2" || "$2" == "-" ]]; then
    echo '用法：bash ./sign_macos.sh <应用.app> <Developer ID Application 签名身份>' >&2
    exit 1
fi

codesign --force --options runtime --timestamp --sign "$2" "$1"
codesign --verify --strict --verbose=2 "$1"
