#!/bin/bash

set -e

APP_NAME=project_template_go
configFIleName=config.yaml
APP_DIR="/${APP_NAME}"

SYSTEMD_PATH="/etc/systemd/system"

if dpkg-query --search "${APP_DIR}/${APP_NAME}" >/dev/null 2>&1; then
    echo "${APP_NAME} 由 dpkg 管理，请使用 APT 升级或卸载。" >&2
    exit 1
fi

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

function install() {

    if [[ -f ${SCRIPT_DIR}/${APP_NAME} ]] && [[ -f ${SCRIPT_DIR}/${APP_NAME}.service ]] && [[ -f ${SCRIPT_DIR}/conf/${configFIleName} ]]; then
        if [ ! -d "${APP_DIR}" ]; then
            mkdir -p ${APP_DIR}
            mkdir -p ${APP_DIR}/logs
            mkdir -p ${APP_DIR}/conf
        fi

        # install binary
        TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")
        if [[ -f "${APP_DIR}/${APP_NAME}" ]]; then
            mv "${APP_DIR}/${APP_NAME}" "${APP_DIR}/${APP_NAME}.bak_${TIMESTAMP}"
        fi
        cp -f "${SCRIPT_DIR}/${APP_NAME}" "${APP_DIR}/${APP_NAME}"

        # configure file，已有配置保留不动
        if [[ ! -f "${APP_DIR}/conf/${configFIleName}" ]]; then
            cp -f ${SCRIPT_DIR}/conf/${configFIleName} ${APP_DIR}/conf/${configFIleName}
        fi

        # install systemd file to SYSTEMD_PATH and restart service
        service_file=${SCRIPT_DIR}/${APP_NAME}.service
        if [[ -f "${service_file}" ]]; then
            cp -f "${service_file}" "${SYSTEMD_PATH}"
            service_name=$(basename "${service_file}" .service)
            systemctl enable "${service_name}"
            systemctl daemon-reload
            if ! systemctl restart "${service_name}.service" || ! wait_service; then
                echo "${APP_NAME} 没有启动成功，安装包已保留。原因见 journalctl -u ${APP_NAME}" >&2
                exit 1
            fi
        fi
        clean_package_files || true
    else
        echo "installation file error"
        exit 1
    fi
}

# systemctl restart 在进程拉起后就返回，等到进程开始监听端口才算启动成功，最多等 60 秒。
function wait_service() {
    local i pid
    for ((i = 0; i < 60; i++)); do
        systemctl is-active --quiet "${APP_NAME}.service" || return 1
        pid=$(systemctl show -p MainPID --value "${APP_NAME}.service")
        if ss -Hltnp | grep -q "pid=${pid},"; then return 0; fi
        sleep 1
    done
    return 1
}

# 安装或更新成功后，按固定文件名删除安装包自带的文件。不递归，目录里还有其他文件就保留。
function clean_package_files() {
    # conf 是链接时，里面的配置不属于安装包。
    if [[ ! -L "${SCRIPT_DIR}/conf" ]]; then
        rm -f "${SCRIPT_DIR}/conf/${configFIleName}"
        rmdir "${SCRIPT_DIR}/conf" 2>/dev/null
    fi
    rm -f "${SCRIPT_DIR}/${APP_NAME}" "${SCRIPT_DIR}/${APP_NAME}.service" "${SCRIPT_DIR}/install_${APP_NAME}.sh"
    if rmdir "${SCRIPT_DIR}" 2>/dev/null; then
        echo "已清理解压目录 ${SCRIPT_DIR}"
    else
        echo "已清理安装包自带的文件，解压目录里还有其他文件，已保留 ${SCRIPT_DIR}"
    fi
    echo "下载的 ZIP 没有删除，不需要时请自行删除"
}

# 换回本次替换掉的程序和 systemd 单元，并重新启动旧版。
function restore_previous_update() {
    if [[ -n "${BINARY_BAK:-}" && -f "${BINARY_BAK}" ]]; then
        mv -f "${BINARY_BAK}" "${APP_DIR}/${APP_NAME}"
        BINARY_BAK=""
    fi
    if [[ -n "${UNIT_BAK:-}" && -f "${UNIT_BAK}" ]]; then
        mv -f "${UNIT_BAK}" "${SYSTEMD_PATH}/${APP_NAME}.service"
        UNIT_BAK=""
        systemctl daemon-reload
    fi
    systemctl restart "${APP_NAME}.service"
}

function updateBinary() {
    read -p "sure want to update ${APP_NAME} [yes/no]：" flag
    if [ -z $flag ]; then
        echo "input error" && exit 1
    elif [ "$flag" = "yes" -o "$flag" = "ye" -o "$flag" = "y" ]; then
        service_file=${SCRIPT_DIR}/${APP_NAME}.service
        if [[ ! -f "${SCRIPT_DIR}/${APP_NAME}" || ! -f "${service_file}" ]]; then
            echo "installation file error"
            exit 1
        fi

        # backup binary and systemd service
        TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")
        BINARY_BAK=""
        UNIT_BAK=""
        systemctl stop "${APP_NAME}.service"
        if [[ -f "${SYSTEMD_PATH}/${APP_NAME}.service" ]]; then
            UNIT_BAK="${SYSTEMD_PATH}/${APP_NAME}.service.bak_${TIMESTAMP}"
            cp -f "${SYSTEMD_PATH}/${APP_NAME}.service" "${UNIT_BAK}"
        fi
        if [[ -f "${APP_DIR}/${APP_NAME}" ]]; then
            BINARY_BAK="${APP_DIR}/${APP_NAME}.bak_${TIMESTAMP}"
            mv "${APP_DIR}/${APP_NAME}" "${BINARY_BAK}"
        fi

        # update binary and systemd service
        if ! { cp -f "${SCRIPT_DIR}/${APP_NAME}" "${APP_DIR}/${APP_NAME}" &&
            cp -f "${service_file}" "${SYSTEMD_PATH}" &&
            systemctl daemon-reload &&
            systemctl restart "${APP_NAME}.service" &&
            wait_service; }; then
            echo "${APP_NAME} 新版没有启动成功，正在恢复旧版。原因见 journalctl -u ${APP_NAME}" >&2
            if restore_previous_update && wait_service; then
                echo "已恢复旧版并正常运行" >&2
            else
                echo "旧版也没有启动成功，请检查日志" >&2
            fi
            exit 1
        fi
        clean_package_files || true
    fi
}

function uninstall() {
    read -p "sure want to uninstall ${APP_NAME} [yes/no]：" flag
    if [ -z "$flag" ]; then
        echo "input error" && exit 1
    elif [ "$flag" = "yes" ] || [ "$flag" = "ye" ] || [ "$flag" = "y" ]; then
        for service_file in ${SYSTEMD_PATH}/${APP_NAME}*.service; do
            if [[ -f ${service_file} ]]; then
                service_name=$(basename ${service_file} .service)
                systemctl disable --now ${service_name}
                rm -f ${service_file}
            fi
        done

        rm -rf ${APP_DIR}
        echo "uninstall ${APP_NAME} success"
    fi
}


echo "============================ ${APP_NAME} ============================"
echo "  1、install ${APP_NAME}"
echo "  2、update ${APP_NAME}"
echo "  3、uninstall ${APP_NAME}"
echo "======================================================================"
read -p "$(echo -e "place choose [1-3]：")" choose
if [[ "${choose}" == [12] && "${SCRIPT_DIR}" -ef "${APP_DIR}" ]]; then
    echo "请把安装包解压到 ${APP_DIR} 以外的目录再执行" >&2
    exit 1
fi
case $choose in
1)
    install
    ;;
2)
    updateBinary
    ;;
3)
    uninstall
    ;;
*)
    echo "Input error, please try again!"
    ;;
esac