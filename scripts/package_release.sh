#!/bin/bash
# 构建和发布共用同一份项目标识与附件名。
product_name=$(sed -nE 's/^[[:space:]]*ProjectName[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' ./config/config.go | head -n1)
VersionFile=./config/config.go
CURRENT_VERSION=$(sed -nE "s/^[[:space:]]*ProjectVersion[[:space:]]*=[[:space:]]*\"([^\"]+)\".*/\\1/p" "$VersionFile" | head -n1)

if [[ ! "$product_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ || ! "$CURRENT_VERSION" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]]; then
    echo "failed to read ProjectName or ProjectVersion from ${VersionFile}" >&2
    exit 1
fi

build_path=./build
UPLOAD_TMP_DIR=upload_tmp_dir

package_dir="${build_path}/${UPLOAD_TMP_DIR}"
package_name=$(printf '%s' "$product_name" | tr '[:upper:]_' '[:lower:]-')
package_version=${CURRENT_VERSION#v}
# Actions 里使用实际发版仓库，派生项目的模块名可能仍指向上游。
package_repo=${GITHUB_REPOSITORY:-$(sed -nE 's|^module[[:space:]]+github\.com/([^[:space:]]+)[[:space:]]*$|\1|p' go.mod)}
if [[ ! "$package_repo" =~ ^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$ ]]; then
    package_repo=""
fi
package_publisher=${package_repo%%/*}
package_homepage="https://github.com/$package_repo"

# 按目标、架构、模式、桌面选项列出本次输出。正式版的安装清单随主包交付。
package_assets() {
    local os=$1 arch=$2 mode=$3 target=${4:-}
    case "$os:$target" in
        linux:)
            assets=("${product_name}_linux_${arch}_${mode}_${CURRENT_VERSION}.zip")
            if [[ $mode == release ]]; then assets+=("${package_name}_${package_version}_$arch.deb"); fi ;;
        darwin:gui)
            assets=("${product_name}_${mode}_${CURRENT_VERSION}_darwin_universal.dmg")
            if [[ $mode == release && -n $package_repo ]]; then assets+=("$package_name.rb"); fi ;;
        windows:gui|linux:gui)
            assets=("${product_name}_gui_${os}_${arch}_${mode}_${CURRENT_VERSION}.zip")
            if [[ $os == windows && $mode == release && -n $package_repo ]]; then
                assets+=("$package_publisher.$package_name.yaml")
            fi ;;
        *) assets=("${product_name}_${os}_${mode}_${CURRENT_VERSION}.zip") ;;
    esac
}

package_release_files() {
    local mode arch CURRENT_VERSION=${1:-$CURRENT_VERSION} package_version
    package_version=${CURRENT_VERSION#v}
    for mode in release test; do
        for arch in amd64 arm64; do
            package_assets linux "$arch" "$mode"; printf '%s\n' "${assets[@]}"
            package_assets linux "$arch" "$mode" gui; printf '%s\n' "${assets[@]}"
        done
        package_assets darwin arm64 "$mode" gui; printf '%s\n' "${assets[@]}"
        package_assets windows amd64 "$mode" gui; printf '%s\n' "${assets[@]}"
    done
}

package_sha256() {
    if command -v sha256sum >/dev/null; then sha256sum -b
    else shasum -a 256 -b; fi < "$1" | cut -d' ' -f1
}

function package_linux_deb() (
    local arch="$1" work root depends=libc6
    local source_dir="$build_path/$RUN_MODE/$product_name"
    local deb="${assets[1]}"
    mkdir -p tmp "$package_dir"
    work=$(mktemp -d ./tmp/deb-build.XXXXXXXX)
    trap 'rm -rf "$work"' EXIT
    root="$work/root"
    mkdir -p "$root/DEBIAN" "$root/$product_name/conf" "$root/usr/bin" "$root/usr/lib/systemd/system"
    install -m 755 "$source_dir/$product_name" "$root/$product_name/$product_name"
    install -m 600 "$source_dir/conf/config.yaml" "$root/$product_name/conf/config.yaml"
    install -m 644 "$source_dir/$product_name.service" "$root/usr/lib/systemd/system/"
    ln -s "/$product_name/$product_name" "$root/usr/bin/$product_name"
    printf '/%s/conf/config.yaml\n' "$product_name" > "$root/DEBIAN/conffiles"
    if [[ -f LICENSE ]]; then
        mkdir -p "$root/usr/share/doc/$package_name"
        install -m 644 LICENSE "$root/usr/share/doc/$package_name/copyright"
    fi

    # Ubuntu 在本机分析当前 CGO 可执行文件，按实际链接生成运行库版本约束。
    if [[ "$OS_TYPE" == Linux ]]; then
        mkdir -p "$work/debian"
        printf 'Source: %s\n\nPackage: %s\nArchitecture: %s\n' "$package_name" "$package_name" "$arch" > "$work/debian/control"
        depends=$(cd "$work" && dpkg-shlibdeps -O "root/$product_name/$product_name")
        depends=${depends#shlibs:Depends=}
    fi
    cat > "$root/DEBIAN/control" <<EOF
Package: $package_name
Version: $package_version
Architecture: $arch
Maintainer: ${package_publisher:-$product_name} <${package_publisher:-$product_name}@users.noreply.github.com>
Section: utils
Priority: optional
Depends: systemd${depends:+, $depends}
Description: $product_name service
EOF
    cat > "$root/DEBIAN/preinst" <<EOF
#!/bin/sh
set -e
if [ "\$1" = install ] && { [ -e /$product_name/$product_name ] || [ -e /etc/systemd/system/$product_name.service ]; }; then
    echo "已有 $product_name 手动安装，请先备份配置和数据并迁移旧安装。" >&2
    exit 1
fi
EOF
    cat > "$root/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
if [ "\$1" = configure ] && [ -d /run/systemd/system ]; then
    systemctl daemon-reload
    systemctl try-restart $product_name.service
fi
EOF
    cat > "$root/DEBIAN/prerm" <<EOF
#!/bin/sh
set -e
if [ "\$1" = remove ] && [ -d /run/systemd/system ]; then
    systemctl disable --now $product_name.service
fi
EOF
    chmod 755 "$root/DEBIAN/"{preinst,postinst,prerm}
    dpkg-deb --build --root-owner-group -Zgzip "$root" "$work/$deb"
    mv "$work/$deb" "$package_dir/"
)

function package_macos_cask() {
    local dmg="$1" digest
    [[ -n "$package_repo" ]] || { echo "go.mod 未指定 GitHub 发布仓库，跳过 Cask。" >&2; return; }
    digest=$(package_sha256 "$package_dir/$dmg")
    cat > "$package_dir/${assets[1]}" <<EOF
cask "$package_name" do
  version "$package_version"
  sha256 "$digest"

  url "$package_homepage/releases/download/$CURRENT_VERSION/$dmg"
  name "$product_name"
  homepage "$package_homepage"

  app "$product_name.app"
end
EOF
}

function package_windows_manifest() {
    local archive="$1" digest license="Unspecified"
    [[ -n "$package_repo" ]] || { echo "go.mod 未指定 GitHub 发布仓库，跳过 WinGet 清单。" >&2; return; }
    digest=$(package_sha256 "$package_dir/$archive")
    if [[ -f LICENSE ]] && grep -qi '^MIT License[[:space:]]*$' LICENSE; then
        license="MIT"
    elif [[ -f LICENSE ]]; then
        license="$package_homepage/blob/$CURRENT_VERSION/LICENSE"
    fi
    cat > "$package_dir/${assets[1]}" <<EOF
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.singleton.1.10.0.schema.json
PackageIdentifier: "$package_publisher.$package_name"
PackageVersion: "$package_version"
PackageLocale: en-US
Publisher: "$package_publisher"
PackageName: "$product_name"
License: "$license"
ShortDescription: "$product_name desktop application"
Installers:
  - Architecture: x64
    InstallerType: zip
    NestedInstallerType: portable
    NestedInstallerFiles:
      - RelativeFilePath: "$product_name.exe"
        PortableCommandAlias: "$product_name"
    InstallerUrl: "$package_homepage/releases/download/$CURRENT_VERSION/$archive"
    InstallerSha256: "$digest"
ManifestType: singleton
ManifestVersion: 1.10.0
EOF
}

# 比对本次构建的可执行文件，服务包不可链接 FLTK。
package_verify() {
    local os=$1 arch=$2 file main="$package_dir/${assets[0]}" binary member info manifest digest
    for file in "${assets[@]}"; do
        [[ -s "$package_dir/$file" ]] || { echo "缺少产物 $file" >&2; return 1; }
    done
    if [[ $BUILD_TARGET == gui ]]; then
        binary="$build_path/gui/$RUN_MODE/$os/$product_name"
        case "$os" in
            darwin)
                binary="$binary.app/Contents/MacOS/$product_name"
                [[ $(lipo -archs "$binary" | tr ' ' '\n' | sort | xargs) == "arm64 x86_64" ]]
                codesign --verify --strict "${binary%/Contents/MacOS/*}"
                hdiutil verify "$main" >/dev/null ;;
            windows)
                binary+=".exe"
                if [[ $OS_TYPE == Windows ]]; then
                    7z t "$main"
                    7z x -so "$main" "$product_name.exe" | cmp - "$binary"
                else
                    unzip -p "$main" "$product_name.exe" | cmp - "$binary"
                fi ;;
            linux) unzip -p "$main" "$product_name" | cmp - "$binary" ;;
        esac
        info=$(go version -m "$binary")
        grep -Fq 'github.com/0xdevelop/fltk2go' <<< "$info"
        if (( ${#assets[@]} > 1 )); then
            manifest="$package_dir/${assets[1]}"
            digest=$(package_sha256 "$main")
            grep -Fq "$package_homepage/releases/download/$CURRENT_VERSION/${assets[0]}" "$manifest"
            if [[ $os == darwin ]]; then
                ruby -c "$manifest"
                grep -Fq "sha256 \"$digest\"" "$manifest"
            else
                grep -Fq "InstallerSha256: \"$digest\"" "$manifest"
            fi
        fi
    else
        binary="$build_path/$RUN_MODE/$product_name/$product_name"
        info=$(go version -m "$binary")
        if [[ $info == *github.com/0xdevelop/fltk2go* ]]; then echo "服务包引入了 FLTK" >&2; return 1; fi
        if [[ $OS_TYPE == Windows ]]; then
            7z t "$main"
        else
            unzip -tq "$main"
            unzip -p "$main" "$product_name/$product_name" | cmp - "$binary"
        fi
        if [[ $os == linux ]]; then
            for member in "$product_name.service" "install_$product_name.sh" conf/config.yaml; do
                [[ -s "$build_path/$RUN_MODE/$product_name/$member" ]]
                unzip -p "$main" "$product_name/$member" | cmp - "$build_path/$RUN_MODE/$product_name/$member"
            done
            if (( ${#assets[@]} > 1 )); then
                file="$package_dir/${assets[1]}"
                [[ $(dpkg-deb -f "$file" Architecture) == "$arch" ]]
                [[ $(dpkg-deb -f "$file" Package) == "$package_name" ]]
                [[ $(dpkg-deb -f "$file" Version) == "$package_version" ]]
                dpkg-deb --fsys-tarfile "$file" | tar -xOf - "./$product_name/$product_name" | cmp - "$binary"
            fi
        fi
    fi
    grep -Fq "GOOS=$os" <<< "$info"
    if [[ $os != darwin || $BUILD_TARGET != gui ]]; then grep -Fq "GOARCH=$arch" <<< "$info"; fi
    printf 'Verified %s\n' "${assets[@]}"
}
