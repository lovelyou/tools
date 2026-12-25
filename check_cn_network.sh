#!/bin/bash

# ================= 配置区域 =================
CN_VPS_IP="116.62.136.134"                         # 你的国内 VPS IP 地址
CHANGE_IP_API="https://bytevirt.com/modules/addons/varioushook/doit.php?type=68Nib28UQ5sFVV3j&pass=AAC7vQAAFUnebP_xJcRBguq4SqH1gTZZ"           # 替换为你的实际换 IP API 网址
LOG_FILE="/var/log/cn_network_check.log"
# ===========================================

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

# 连通性检测函数（向国内 VPS 发送 5 个 Ping 包，单包超时 3 秒）
check_connectivity() {
    ping -c 5 -W 3 "$CN_VPS_IP" > /dev/null 2>&1
    return $?
}

log "开始检测与国内节点 ($CN_VPS_IP) 的连通性..."

# 第一次检测
if check_connectivity; then
    log "检测正常：与国内节点 ($CN_VPS_IP) 连通顺畅。"
    exit 0
fi

# 第一次不通，等待 10 秒后进行二次复检（防止跨境网络瞬时波动导致误判）
log "警告：首次 Ping $CN_VPS_IP 失败，10 秒后进行二次复检..."
sleep 10

if check_connectivity; then
    log "复检正常：网络已恢复连通，无需更换 IP。"
    exit 0
fi

# 确认中断，调用换 IP API
log "确认异常：连续两次无法连通国内节点 ($CN_VPS_IP)，正在访问 API 更换 IP..."

API_RESPONSE=$(curl -s -m 15 "$CHANGE_IP_API")

if [ $? -eq 0 ]; then
    log "API 调用成功！返回内容: $API_RESPONSE"
else
    log "API 调用失败！请检查网络或 API 网址是否有效。"
fi
