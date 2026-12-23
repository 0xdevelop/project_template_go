#!/bin/bash
# 由 build.sh 加载，直接使用本轮正式版文件。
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

function package_linux_deb() (
    local arch="$1" work root depends=libc6
    local source_dir="$build_path/$RUN_MODE/$product_name"
    local deb="${package_name}_${package_version}_${arch}.deb"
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
    digest=$(shasum -a 256 "$package_dir/$dmg")
    cat > "$package_dir/$package_name.rb" <<EOF
cask "$package_name" do
  version "$package_version"
  sha256 "${digest%% *}"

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
    digest=$(sha256sum "$package_dir/$archive")
    if [[ -f LICENSE ]] && grep -qi '^MIT License[[:space:]]*$' LICENSE; then
        license="MIT"
    elif [[ -f LICENSE ]]; then
        license="$package_homepage/blob/$CURRENT_VERSION/LICENSE"
    fi
    cat > "$package_dir/$package_publisher.$package_name.yaml" <<EOF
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
    InstallerSha256: "${digest%% *}"
ManifestType: singleton
ManifestVersion: 1.10.0
EOF
}
