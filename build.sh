#!/bin/bash
set -e
cd "$(dirname "$0")"

# 桌面发布签名。身份或证书指纹留空时跳过，不在脚本中存放私钥或密码。
SIGN_MACOS_IDENTITY=""          # 钥匙串中的 Developer ID Application 身份
SIGN_WINDOWS_CERT_SHA1=""       # Windows 证书存储中的代码签名证书指纹
SIGN_WINDOWS_TIMESTAMP_URL=""   # 启用 Windows 签名时填写 RFC 3161 时间戳地址

product_name=$(sed -nE 's/^[[:space:]]*ProjectName[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' ./config/config.go | head -n1)
Product_version_key="ProjectVersion"
VersionFile=./config/config.go
CURRENT_VERSION=$(sed -nE "s/^[[:space:]]*${Product_version_key}[[:space:]]*=[[:space:]]*\"([^\"]+)\".*/\\1/p" "$VersionFile" | head -n1)

if [[ ! "$product_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ || ! "$CURRENT_VERSION" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]]; then
    echo "failed to read ProjectName or ProjectVersion from ${VersionFile}" >&2
    exit 1
fi

build_path=./build
UPLOAD_TMP_DIR=upload_tmp_dir
source ./scripts/package_release.sh

extend_app_names=()

OS_TYPE="Unknown"
GetOSType(){
    uNames=`uname -s`
    osName=${uNames: 0: 4}
    if [ "$osName" == "Darw" ] # Darwin
    then
        OS_TYPE="Darwin"
    elif [ "$osName" == "Linu" ] # Linux
    then
        OS_TYPE="Linux"
    elif [ "$osName" == "MING" ] # MINGW, windows, git-bash
    then
        OS_TYPE="Windows"
    else
        OS_TYPE="Unknown"
    fi
}
GetOSType

function warn_unsigned() {
    printf '\033[1;31m[未签名] %s %s。%s\033[0m\n' "$RUN_MODE" "$1" "$2" >&2
}

function toBuild() {
    local target_os package_os="$OS_TYPE"
    target_os=$(go env GOOS)
    go_version=$(go version | awk '{print $3}')
    # 新项目第一次提交前也要能在本机验收。
    if commit_hash=$(git rev-parse --verify --quiet HEAD); then
        commit_date=$(git show -s --format=%ct HEAD)
        if [[ "$OS_TYPE" == "Darwin" ]]; then
            formatted_time=$(date -u -r "$commit_date" "+%Y-%m-%d_%H:%M:%S")
        else
            formatted_time=$(date -u -d "@$commit_date" "+%Y-%m-%d_%H:%M:%S")
        fi
    else
        commit_hash=uncommitted
        formatted_time=unknown
    fi

    build_time=$(date -u +"%Y-%m-%d_%H:%M:%S")

    case "$target_os" in
        darwin) package_os=Darwin ;;
        windows) package_os=Windows ;;
        linux) package_os=Linux ;;
        *)
            if [[ "$BUILD_TARGET" == "gui" ]]; then
                echo "unsupported GUI target: $target_os" >&2
                return 1
            fi
            ;;
    esac

    ld_flag_master="-X main.mGitCommitHash=${commit_hash} -X main.mGitCommitTime=${formatted_time} -X main.mGoVersion=${go_version} -X main.mPackageOS=${package_os} -X main.mPackageTime=${build_time} -X main.mRunMode=${RUN_MODE} -s -w"

    echo "build ${product_name}"
    if [[ "$BUILD_TARGET" == "gui" ]]; then
        build_gui "$target_os"
        return
    fi

    rm -rf "${build_path}/${RUN_MODE}"
    mkdir -p "${build_path}/${RUN_MODE}"
    go build -o "${build_path}/${RUN_MODE}/${product_name}/${product_name}" -trimpath -ldflags "${ld_flag_master}" main.go
    chmod a+x "${build_path}/${RUN_MODE}/${product_name}/${product_name}"
    [[ -f "./example_files/${product_name}.service" ]] && cp "./example_files/${product_name}.service" "${build_path}/${RUN_MODE}/${product_name}/"
    [[ -f "./example_files/install_${product_name}.sh" ]] && cp "./example_files/install_${product_name}.sh" "${build_path}/${RUN_MODE}/${product_name}/install_${product_name}.sh"
    mkdir -p "${build_path}/${RUN_MODE}/${product_name}/conf"
    [[ -f "./example_files/config_example.yaml" ]] && cp "./example_files/config_example.yaml" "${build_path}/${RUN_MODE}/${product_name}/conf/config.yaml"


    for extend_app in "${extend_app_names[@]}"; do
        go build -o ${build_path}/${RUN_MODE}/${product_name}_${extend_app}/${product_name}_${extend_app} -trimpath -ldflags "${ld_flag_master}" ./${product_name}_${extend_app}/main.go \
        && chmod a+x ${build_path}/${RUN_MODE}/${product_name}_${extend_app}/${product_name}_${extend_app} \
        && cp ./example_files/${product_name}_${extend_app}.service ${build_path}/${RUN_MODE}/${product_name}_${extend_app} \
        && cp ./example_files/install_${product_name}_${extend_app}.sh ${build_path}/${RUN_MODE}/${product_name}_${extend_app}/install_${product_name}_${extend_app}.sh \
        && mkdir -p ${build_path}/${RUN_MODE}/${product_name}_${extend_app}/conf \
        && cp ./example_files/config_${extend_app}_example.yaml ${build_path}/${RUN_MODE}/${product_name}_${extend_app}/conf/config_${extend_app}.yaml
    done

    package_files "$target_os"
    warn_unsigned "$package_os 服务包" "部署前请核对来源和发布方提供的校验值，切勿以管理员权限运行来源不明的安装脚本。"
}

function build_gui() (
    local platform="$1" name work
    local output="${build_path}/gui/${RUN_MODE}/${platform}"
    mkdir -p tmp "${output}" "${build_path}/${UPLOAD_TMP_DIR}"
    work=$(mktemp -d ./tmp/gui-build.XXXXXXXX)
    trap 'rm -rf "$work"' EXIT

    if [[ "$platform" == "darwin" ]]; then
        package_macos_app "$work" "$output"
        return
    fi

    name="${product_name}"
    if [[ "$platform" == "windows" ]]; then
        name+=".exe"
        build_windows_exe "$work" "$name"
        if [[ -n "$SIGN_WINDOWS_CERT_SHA1" ]]; then
            bash ./sign_windows.sh "$work/$name" "$SIGN_WINDOWS_CERT_SHA1" "$SIGN_WINDOWS_TIMESTAMP_URL"
        else
            warn_unsigned "Windows $name" "系统可能显示未知发布者或 SmartScreen 警告。请核对来源和文件完整性，无法确认时请勿运行。"
        fi
    else
        if [[ "$(go env GOARCH)" != "amd64" ]]; then
            echo "fltk2go requires linux/amd64" >&2
            return 1
        fi
        CGO_ENABLED=1 go build -tags gui -trimpath -ldflags "${ld_flag_master}" -o "$work/$name" .
        warn_unsigned "Linux $name" "运行前请核对来源和发布方提供的校验值，无法确认时请勿运行。"
    fi

    local archive="${product_name}_gui_${platform}_amd64_${RUN_MODE}_${CURRENT_VERSION}.zip"
    if [[ "$OS_TYPE" == "Windows" ]]; then
        (cd "$work" && 7z a "$archive" "$name")
    else
        (cd "$work" && zip "$archive" "$name")
    fi
    mv "$work/$name" "$output/"
    mv "$work/$archive" "${build_path}/${UPLOAD_TMP_DIR}/"
    if [[ "$RUN_MODE" == release && "$platform" == windows ]]; then
        package_windows_manifest "$archive"
    fi
)

function build_windows_exe() (
    local work="$1" name="$2" version="${CURRENT_VERSION#v}" windres=windres
    if [[ -e ./main.syso || -L ./main.syso ]]; then
        echo "refusing to overwrite existing main.syso" >&2
        return 1
    fi
    if [[ ! "$version" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)([-+].*)?$ ]]; then
        echo "invalid Windows resource version: $CURRENT_VERSION" >&2
        return 1
    fi
    local file_version="${BASH_REMATCH[1]},${BASH_REMATCH[2]},${BASH_REMATCH[3]},0"
    magick ./resources/imgs/Icon.png -define icon:auto-resize=256,128,64,48,32,16 "$work/favicon.ico"
    cat > "$work/main.rc" <<EOF
#include <winver.h>
1 ICON "favicon.ico"

VS_VERSION_INFO VERSIONINFO
FILEVERSION $file_version
PRODUCTVERSION $file_version
FILEOS VOS_NT_WINDOWS32
FILETYPE VFT_APP
BEGIN
    BLOCK "StringFileInfo"
    BEGIN
        BLOCK "040904B0"
        BEGIN
            VALUE "FileDescription", "$product_name Application"
            VALUE "FileVersion", "$CURRENT_VERSION"
            VALUE "InternalName", "$product_name"
            VALUE "OriginalFilename", "$name"
            VALUE "ProductName", "$product_name"
            VALUE "ProductVersion", "$CURRENT_VERSION"
        END
    END
    BLOCK "VarFileInfo"
    BEGIN
        VALUE "Translation", 0x409, 1200
    END
END
EOF
    command -v windres >/dev/null || windres=x86_64-w64-mingw32-windres
    (cd "$work" && "$windres" -i main.rc -o main.syso -O coff)
    # Go 只链接包目录里的 .syso。编译失败时也要清掉本次生成的资源。
    cp "$work/main.syso" ./main.syso
    trap 'rm -f ./main.syso' EXIT
    CC=x86_64-w64-mingw32-gcc CXX=x86_64-w64-mingw32-g++ GOARCH=amd64 CGO_ENABLED=1 \
        go build -tags gui -trimpath -ldflags "${ld_flag_master} -H windowsgui -extldflags=-static" -o "$work/$name" .
)

function package_macos_app() {
    local work="$1" output="$2" bundle_id arch size
    local app="${product_name}.app" version="${CURRENT_VERSION#v}"
    local contents="$work/universal/$app/Contents"
    local dmg="${product_name}_${RUN_MODE}_${CURRENT_VERSION}_darwin_universal.dmg"
    bundle_id=$(sed -nE 's/^[[:space:]]*ProjectBundleID[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$VersionFile" | head -n1)
    if [[ -z "$bundle_id" ]]; then
        echo "failed to read ProjectBundleID from ${VersionFile}" >&2
        return 1
    fi

    mkdir -p "$contents/MacOS" "$contents/Resources"
    for arch in amd64 arm64; do
        CGO_ENABLED=1 GOARCH="$arch" go build -tags gui -trimpath -ldflags "${ld_flag_master}" -o "$work/$arch" .
    done
    lipo -create "$work/amd64" "$work/arm64" -output "$contents/MacOS/$product_name"
    chmod +x "$contents/MacOS/$product_name"

    local plist="$contents/Info.plist"
    plutil -create xml1 "$plist"
    plutil -insert CFBundleExecutable -string "$product_name" "$plist"
    plutil -insert CFBundleName -string "$product_name" "$plist"
    plutil -insert CFBundleIdentifier -string "${bundle_id//_/-}" "$plist"
    plutil -insert CFBundlePackageType -string APPL "$plist"
    plutil -insert CFBundleVersion -string "$version" "$plist"
    plutil -insert CFBundleShortVersionString -string "$version" "$plist"
    plutil -insert NSHighResolutionCapable -bool YES "$plist"

    local dmg_options=()
    if [[ -f ./resources/imgs/Icon.png ]]; then
        local icons="$work/AppIcon.iconset" icon="$contents/Resources/AppIcon.icns"
        mkdir -p "$icons"
        for size in 16 32 128 256 512; do
            sips -z "$size" "$size" ./resources/imgs/Icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
            sips -z "$((size * 2))" "$((size * 2))" ./resources/imgs/Icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
        done
        iconutil -c icns "$icons" -o "$icon"
        plutil -insert CFBundleIconFile -string AppIcon.icns "$plist"
        dmg_options+=(--volicon "$icon")
    fi
    if [[ -f ./resources/imgs/dmg_bg.png ]]; then
        dmg_options+=(--background ./resources/imgs/dmg_bg.png --window-size 512 490 --icon-size 128)
    fi
    if [[ -n "$SIGN_MACOS_IDENTITY" ]]; then
        bash ./sign_macos.sh "$work/universal/$app" "$SIGN_MACOS_IDENTITY"
        dmg_options+=(--codesign "$SIGN_MACOS_IDENTITY")
    else
        codesign --force --sign - "$work/universal/$app"
        warn_unsigned "macOS $dmg" "$app 仅有本地临时签名，未使用 Developer ID。系统可能无法验证开发者或阻止打开，请核对来源，勿关闭系统安全保护。"
    fi
    create-dmg --skip-jenkins --no-internet-enable --volname "${product_name}_${version}" \
        "${dmg_options[@]}" --app-drop-link 382 128 "$work/$dmg" "$work/universal"
    rm -rf "$output/$app"
    mv "$work/universal/$app" "$output/"
    mv "$work/$dmg" "${build_path}/${UPLOAD_TMP_DIR}/"
    if [[ "$RUN_MODE" == release ]]; then
        package_macos_cask "$dmg"
    fi
}

function package_files(){
    local platform="$1" arch
    if [[ "$platform" == "linux" ]]; then
        arch=$(go env GOARCH)
        platform="linux_$arch"
        if [[ "$RUN_MODE" == release ]]; then
            if command -v dpkg-deb >/dev/null && { [[ "$OS_TYPE" != Linux ]] || command -v dpkg-shlibdeps >/dev/null; }; then
                package_linux_deb "$arch"
            else
                echo "缺少 Debian 打包工具，Linux 服务仅生成 ZIP。Ubuntu 请安装 dpkg-dev。" >&2
            fi
        fi
    fi
    cd "${build_path}/${RUN_MODE}"
    if [[ "$OS_TYPE" == "Windows" ]]; then
        7z a "./${product_name}_${platform}_${RUN_MODE}_${CURRENT_VERSION}.zip" "./${product_name}" >/dev/null 2>&1
    else
        zip -r "./${product_name}_${platform}_${RUN_MODE}_${CURRENT_VERSION}.zip" "./${product_name}"
        for extend_app in "${extend_app_names[@]}"; do
            zip -r "./${product_name}_${extend_app}_${platform}_${RUN_MODE}_${CURRENT_VERSION}.zip" "./${product_name}_${extend_app}"
        done
    fi
    mkdir -p "../${UPLOAD_TMP_DIR}"
    mv ./*.zip "../${UPLOAD_TMP_DIR}/"
}


# 多个模式共用一次验收，gui 仍是末尾的可选参数。
BUILD_TARGET=""
if [[ $# -gt 1 && ${!#} == gui ]]; then
    BUILD_TARGET=gui
    set -- "${@:1:$#-1}"
fi
if [[ $# == 0 ]]; then set -- release; fi
for mode in "$@"; do
    case "$mode" in
        release|test|debug) ;;
        *) echo 'Usage: ./build.sh [release|test|debug] ... [gui]' >&2; exit 2 ;;
    esac
done

# Actions 的 Build 依赖同一提交的 Test，新机器只需重建嵌入资源。
if [[ ${GITHUB_ACTIONS:-} == true && ${GITHUB_JOB:-} == Build ]]; then
    bash ./gen_test_ui.sh
    bash ./gen_frontend.sh
elif [[ $(go env GOOS) != "$(go env GOHOSTOS)" || $(go env GOARCH) != "$(go env GOHOSTARCH)" ]]; then
    # 交叉打包时在宿主机跑测试，目标平台由对应的 Actions runner 验收。
    (unset GOOS GOARCH CC CXX CGO_ENABLED; bash ./pre_build.sh)
else
    bash ./pre_build.sh "$BUILD_TARGET"
fi

for RUN_MODE in "$@"; do
    (toBuild)
done
