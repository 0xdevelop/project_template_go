#!/bin/bash
# 在临时目录里检查安装脚本：保留已有配置，新版起不来时恢复旧版，成功后只清理安装包自带的文件。
# 只替换安装路径，systemctl、ss 和 dpkg-query 用假的，不碰本机服务。
set -euo pipefail
cd "$(dirname "$0")/.."
name=project_template_go
mkdir -p tmp
work=$(mktemp -d "$PWD/tmp/install-check.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
export PATH="$work/bin:$PATH" WORK="$work"

printf '#!/bin/bash\nexit 1\n' > "$work/bin/dpkg-query"
printf '#!/bin/bash\necho "LISTEN users:((\\"app\\",pid=42,fd=3))"\n' > "$work/bin/ss"
# 和真实的 systemctl 一样，restart 拉起进程就返回成功；内容为 broken 的程序随后退出。
cat > "$work/bin/systemctl" <<'CTL'
#!/bin/bash
case "$1" in
    is-active) ! grep -q broken "$WORK/app/project_template_go" ;;
    show) echo 42 ;;
    *) echo "$*" >> "$WORK/systemctl.log" ;;
esac
CTL
chmod +x "$work/bin/"*

# 每次重新准备。别处的同名程序和数据、ZIP 与解压目录放在一起，模拟解压到主目录。
prepare() {
    case_name=$1
    package="$work/home/$name"
    rm -rf "$work/app" "$work/systemd" "$work/home"
    mkdir -p "$work/app/conf" "$work/app/data" "$work/systemd" "$work/home/other/data" "$package/conf"
    echo old > "$work/app/$name"
    echo mine > "$work/app/conf/config.yaml"
    echo data | tee "$work/app/data/$name.db" "$work/home/other/$name" "$work/home/$name.zip" > "$work/home/other/data/$name.db"
    echo old > "$work/systemd/$name.service"
    echo new > "$package/$name"
    echo new > "$package/$name.service"
    echo example > "$package/conf/config.yaml"
    sed -e "s|^APP_DIR=.*|APP_DIR=$work/app|" -e "s|^SYSTEMD_PATH=.*|SYSTEMD_PATH=$work/systemd|" \
        "example_files/install_$name.sh" > "$package/install_$name.sh"
    : > "$work/systemctl.log"
}
# 用法：run <菜单输入>。配置、数据和别处的文件在任何情况下都不能变。
run() {
    status=0
    printf "$1" | bash "$package/install_$name.sh" > "$work/output.log" 2>&1 || status=$?
    expect app/conf/config.yaml mine
    expect "app/data/$name.db" data
    expect "home/other/$name" data
    expect "home/other/data/$name.db" data
    expect "home/$name.zip" data
}
fail() {
    echo "${case_name}：$1" >&2
    cat "$work/output.log" >&2
    exit 1
}
# 用法：expect <文件> <内容>
expect() { [[ $(cat "$work/$1" 2>/dev/null) == "$2" ]] || fail "$1 应为 $2"; }
succeeded() { [[ $status == 0 ]] || fail '应成功'; expect "app/$name" new; expect "systemd/$name.service" new; }
# 没有成功更换程序时，安装包要原样留着。
kept() {
    [[ -s "$package/$name" && -s "$package/$name.service" && -s "$package/install_$name.sh" && -s "$package/conf/config.yaml" ]] ||
        fail '安装包应保留'
}

prepare '重复安装'; run '1\n'; succeeded
[[ ! -e "$package" ]] || fail '应清理安装包自带的文件和空目录'

prepare '升级，解压目录里有其他文件'
mkdir "$package/mine"; echo data | tee "$package/conf/mine.yaml" > "$package/mine/$name"
run '2\nyes\n'; succeeded
[[ $(cd "$package" && find . -type f | sort | xargs) == "./conf/mine.yaml ./mine/$name" ]] || fail '应只删除安装包自带的文件'

prepare '解压目录的 conf 是链接'
rm -rf "$package/conf"; ln -s "$work/app/conf" "$package/conf"
run '2\nyes\n'; succeeded

prepare '取消升级'; run '2\nno\n'; kept; expect "app/$name" old

prepare '卸载'
printf '3\nyes\n' | bash "$package/install_$name.sh" > "$work/output.log" 2>&1 || fail '应成功'
kept; [[ ! -e "$work/app" ]] || fail '应移除安装目录'; expect "home/other/data/$name.db" data

prepare '安装后启动失败'; echo broken > "$package/$name"
run '1\n'; kept; [[ $status != 0 ]] || fail '应报错'

prepare '新版启动后退出'; echo broken > "$package/$name"
run '2\nyes\n'; kept; expect "app/$name" old; expect "systemd/$name.service" old
[[ $status != 0 && $(tail -n1 "$work/systemctl.log") == "restart $name.service" ]] || fail '应报错并重新启动旧版'

prepare '解压目录就是安装目录'
cp "$package/$name.service" "$package/install_$name.sh" "$work/app/"; package="$work/app"
for choice in '1\n' '2\nyes\n'; do run "$choice"; kept; expect "app/$name" old; [[ $status != 0 ]] || fail '应拒绝执行'; done

echo '安装脚本检查通过'
