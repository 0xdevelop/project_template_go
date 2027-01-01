#!/bin/bash
# 在临时目录里检查安装脚本：保留已有配置，不删安装目录以外的文件，新版起不来时恢复旧版。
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

# 用法：run <新程序内容> <菜单输入>。别处的同名数据和解压目录放在一起，模拟解压到主目录。
run() {
    rm -rf "$work/app" "$work/systemd" "$work/home"
    mkdir -p "$work/app/conf" "$work/app/data" "$work/systemd" "$work/home/other/data" "$work/home/$name/conf"
    echo old > "$work/app/$name"
    echo mine > "$work/app/conf/config.yaml"
    echo data | tee "$work/app/data/$name.db" > "$work/home/other/data/$name.db"
    echo old > "$work/systemd/$name.service"
    echo "$1" > "$work/home/$name/$name"
    echo new > "$work/home/$name/$name.service"
    echo example > "$work/home/$name/conf/config.yaml"
    sed -e "s|^APP_DIR=.*|APP_DIR=$work/app|" -e "s|^SYSTEMD_PATH=.*|SYSTEMD_PATH=$work/systemd|" \
        "example_files/install_$name.sh" > "$work/home/$name/install.sh"
    : > "$work/systemctl.log"
    status=0
    printf "$2" | bash "$work/home/$name/install.sh" > "$work/output.log" 2>&1 || status=$?
}
# 用法：expect <文件> <内容>
expect() {
    if [[ $(cat "$work/$1" 2>/dev/null) != "$2" ]]; then
        echo "${case_name}：$1 应为 $2" >&2
        cat "$work/output.log" >&2
        exit 1
    fi
}
unchanged() {
    expect app/conf/config.yaml mine
    expect "app/data/$name.db" data
    expect "home/other/data/$name.db" data
    expect "home/$name/conf/config.yaml" example
}

case_name='重复安装'; run new '1\n'
unchanged; expect "app/$name" new; [[ $status == 0 ]]

case_name='升级'; run new '2\nyes\n'
unchanged; expect "app/$name" new; expect "systemd/$name.service" new; [[ $status == 0 ]]

case_name='新版启动后退出'; run broken '2\nyes\n'
unchanged; expect "app/$name" old; expect "systemd/$name.service" old
[[ $status != 0 && $(tail -n1 "$work/systemctl.log") == "restart $name.service" ]] || { echo "${case_name}：应报错并重新启动旧版" >&2; exit 1; }

echo '安装脚本检查通过'
