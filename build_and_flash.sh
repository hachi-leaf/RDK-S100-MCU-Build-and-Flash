#!/bin/bash

# 编译变量
PYTHON_CMD=$(which python3 || which python)
BUILD_PY_SCRIPT="build_freertos.py"

# 固件与远程变量
FIRMWARE_FILE=""
REMOTE_USER="root"                  # 远程用户名
REMOTE_DEST_DIR="/lib/firmware"         # 远程目标目录

# 初始化标志变量
FLASH_ENABLED=false
DEBUG_ENABLED=false
RESET_ENABLED=false
TARGET_IP=""
PROJECT_NAME=""

# 颜色输出函数
print_info() {
    echo -e "\033[32m[INFO]\033[0m $1"
}

print_warning() {
    echo -e "\033[33m[WARNING]\033[0m $1"
}

print_error() {
    echo -e "\033[31m[ERROR]\033[0m $1"
}

# 显示用法信息
usage() {
    echo "说明:"
    echo "  一键编译MCU1固件并烧录到指定IP的S100设备上。"
    echo ""
    echo "用法: $0 [-name <项目名称>]"
    echo "         [-flash <目标IP>]"
    echo "         [-reset]"
    echo "         [-debug]"
    echo "         [-h|--help]"
    echo ""
    echo "选项:"
    echo "  -name       指定项目名称"
    echo "  -flash      启用烧录功能并指定ip"
    echo "  -reset      启用复位功能"
    echo "  -debug      启动debug版本，否则编译release版本"
    echo "  -h, --help  显示此帮助信息"
    echo ""
    echo "示例:"
    echo "  $0 -name sample                               # 仅编译release版本"
    echo "  $0 -name sample -debug                        # 仅编译debug版本"
    echo "  $0 -name sample -flash 192.168.1.110          # 编译release版本并烧录到指定设备"
    echo "  $0 -name sample -flash 192.168.1.110 -debug   # 编译debug版本并烧录到指定设备"
    echo "  $0 -name sample -flash 192.168.1.110 -reset   # 编译release版本并烧录到指定设备，然后复位"
    exit 0
}

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -name)
            PROJECT_NAME="$2"
            shift 2
            ;;
        -flash)
            FLASH_ENABLED=true
            TARGET_IP="$2"
            shift 2
            ;;
        -debug)
            DEBUG_ENABLED=true
            shift
            ;;
        -reset)
            RESET_ENABLED=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            print_error "未知参数: $1"
            usage
            ;;
    esac
done

# 检查项目名称是否正确指定
if [[ -z "$PROJECT_NAME" ]]; then
    print_error "项目名称未指定。请使用 -name 参数指定项目名称。"
    usage
fi

# 编译固件
# 编译release或debug版本
if $DEBUG_ENABLED; then
    print_info "正在编译debug版本..."
    rm -f "../output/debug/S100_MCU_SIP_V2.0/S100_MCU_DEBUG.elf"
    cd ./FreeRtos* && $PYTHON_CMD $BUILD_PY_SCRIPT s100_sip_B debug && cd ..
    print_info "检查debug版本是否编译成功..."
    if [ ! -f "../output/debug/S100_MCU_SIP_V2.0/S100_MCU_DEBUG.elf" ]; then
        print_error "编译失败"
        exit 1
    fi
else
    print_info "正在编译release版本..."
    rm -f "../output/release/S100_MCU_SIP_V2.0/S100_MCU_RELEASE.elf"
    cd ./FreeRtos* && $PYTHON_CMD $BUILD_PY_SCRIPT s100_sip_B release && cd ..
    print_info "检查release版本是否编译成功..."
    if [ ! -f "../output/release/S100_MCU_SIP_V2.0/S100_MCU_RELEASE.elf" ]; then
        print_error "编译失败"
        exit 1
    fi
fi

print_info "编译成功"

# 烧录固件并复位MCU1设备
if $FLASH_ENABLED; then
    if [[ -z "$TARGET_IP" ]]; then
        print_error "目标IP未指定。请使用 -flash 参数指定目标IP。"
        usage
    fi

    print_info "正在上传固件到设备 $TARGET_IP ...请输入ssh密码（如果需要）"
    if [[ $DEBUG_ENABLED == true ]]; then
        cp ../output/debug/S100_MCU_SIP_V2.0/S100_MCU_DEBUG.elf ./S100_MCU_DEBUG_$PROJECT_NAME.elf
        FIRMWARE_FILE="S100_MCU_DEBUG_$PROJECT_NAME.elf"
    else 
        cp ../output/release/S100_MCU_SIP_V2.0/S100_MCU_RELEASE.elf ./S100_MCU_RELEASE_$PROJECT_NAME.elf
        FIRMWARE_FILE="S100_MCU_RELEASE_$PROJECT_NAME.elf"
    fi
    sshpass -p 'root' scp $FIRMWARE_FILE $REMOTE_USER@$TARGET_IP:$REMOTE_DEST_DIR/
    rm $FIRMWARE_FILE

    # 复位MCU1设备
    if $RESET_ENABLED; then
        print_info "正在复位mcu1... 请输入ssh密码（如果需要）"

        sshpass -p 'root' ssh $REMOTE_USER@$TARGET_IP "cd /sys/class/remoteproc/remoteproc_mcu0 && echo stop > state"
        sleep 1
        sshpass -p 'root' ssh $REMOTE_USER@$TARGET_IP "cd /sys/class/remoteproc/remoteproc_mcu0 && echo $FIRMWARE_FILE > firmware"
        sshpass -p 'root' ssh $REMOTE_USER@$TARGET_IP "cd /sys/class/remoteproc/remoteproc_mcu0 && echo start > state"
            

        print_info "mcu1已复位"
    fi
fi
