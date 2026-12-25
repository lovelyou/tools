#!/bin/bash

# ================= 配置区域 =================
# 格式: "Lightsail实例名称|区域代码"
# 一行一个，支持不同区域的多个实例
# 0 */3 * * * /root/check_lightsail_direct.sh > /dev/null 2>&1

INSTANCES=(
    "Ubuntu-1|ap-southeast-1"
)

LOG_FILE="/var/log/lightsail_direct.log"
# ===========================================

export PATH=/usr/local/bin:/usr/bin:/bin:$PATH

# 同时输出到屏幕（人工运行时可见）并写入日志文件
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

check_ping() {
    ping -c 5 -W 3 "$1" > /dev/null 2>&1
    return $?
}

process_instance() {
    local INSTANCE_NAME="$1"
    local REGION="$2"

    log "----------------------------------------"
    log "开始检测 [$REGION] 实例: $INSTANCE_NAME"

    # 1. 直接从 AWS API 获取实例当前状态和公网 IP
    INSTANCE_INFO=$(aws lightsail get-instance --instance-name "$INSTANCE_NAME" --region "$REGION" --query "instance.[state.name, publicIpAddress]" --output text 2>/dev/null)

    if [ $? -ne 0 ] || [ -z "$INSTANCE_INFO" ]; then
        log "❌ 错误：无法从 AWS 获取 $INSTANCE_NAME 的信息，请检查实例名称或区域代码。"
        return
    fi

    STATE=$(echo "$INSTANCE_INFO" | awk '{print $1}')
    CURRENT_IP=$(echo "$INSTANCE_INFO" | awk '{print $2}')

    # 如果实例当前不是 running 状态（例如处于 stopped），直接尝试启动它
    if [ "$STATE" != "running" ]; then
        log "⚠️ 注意：实例 $INSTANCE_NAME 当前状态为 $STATE（非运行中），正在执行启动..."
        aws lightsail start-instance --instance-name "$INSTANCE_NAME" --region "$REGION" > /dev/null 2>&1
        return
    fi

    if [ -z "$CURRENT_IP" ] || [ "$CURRENT_IP" == "None" ]; then
        log "⚠️ 警告：实例 $INSTANCE_NAME 正在运行但未获取到公网 IP，跳过本次检测。"
        return
    fi

    log "🔍 读取到当前公网 IP: $CURRENT_IP，正在执行 Ping 检测..."

    # 2. 首次 Ping 检测
    if check_ping "$CURRENT_IP"; then
        log "✅ 检测正常：$INSTANCE_NAME ($CURRENT_IP) 连通顺畅。"
        return
    fi

    # 二次复检（防抖动）
    log "⚠️ 警告：首次 Ping $CURRENT_IP 失败，10 秒后进行二次复检..."
    sleep 10

    if check_ping "$CURRENT_IP"; then
        log "✅ 复检正常：$INSTANCE_NAME 网络已恢复，无需更换 IP。"
        return
    fi

    # 3. 确认无法连通，发送停机指令
    log "🚨 确认异常：$INSTANCE_NAME ($CURRENT_IP) 无法 Ping 通，正在发送停机指令..."
    aws lightsail stop-instance --instance-name "$INSTANCE_NAME" --region "$REGION" > /dev/null 2>&1

    if [ $? -ne 0 ]; then
        log "❌ 错误：$INSTANCE_NAME 停机指令发送失败。"
        return
    fi

    log "⏳ 已发送停机指令，正在等待实例完全停止..."

    # 4. 循环检测直到实例状态变为 stopped（每 5 秒检查一次，最多等待 3 分钟）
    for i in {1..36}; do
        sleep 5
        CURR_STATE=$(aws lightsail get-instance-state --instance-name "$INSTANCE_NAME" --region "$REGION" --query "state.name" --output text 2>/dev/null)
        if [ "$CURR_STATE" == "stopped" ]; then
            log "🛑 确认状态：实例 $INSTANCE_NAME 已完全停止。"
            break
        fi
        log "   ...当前状态: $CURR_STATE (已等待 $((i*5)) 秒)"
        if [ $i -eq 36 ]; then
            log "⚠️ 超时警告：等待 3 分钟后实例状态仍为 $CURR_STATE，尝试直接启动..."
        fi
    done

    # 5. 发送开机指令
    sleep 5
    log "🚀 正在发送开机指令..."
    aws lightsail start-instance --instance-name "$INSTANCE_NAME" --region "$REGION" > /dev/null 2>&1

    if [ $? -eq 0 ]; then
        log "✅ 开机指令发送成功！实例正在启动并分配新 IP（开机后本机 DDNS 将自动更新解析）。"
    else
        log "❌ 错误：$INSTANCE_NAME 开机指令发送失败，请检查 AWS 控制台。"
    fi
}

log "========== 开始执行 Lightsail 批量检测任务 =========="

# 遍历所有配置的实例
for ITEM in "${INSTANCES[@]}"; do
    IFS='|' read -r INSTANCE_NAME REGION <<< "$ITEM"
    process_instance "$INSTANCE_NAME" "$REGION"
done

log "========== 本轮检测任务全部完成 =========="
