#!/bin/bash

# ================= 配置区域 =================
TARGET_DOMAIN="aaa.com"
CHANGE_IP_API="https://你的换IP_API完整网址"           # 替换为你的实际 API 地址
LOG_FILE="/var/log/ip_check.log"
# ===========================================

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

log "开始检测域名: $TARGET_DOMAIN"

# 1. 强制通过公共 DNS 解析最新 IP，避免本地 DNS 缓存
CURRENT_IP=$(dig +short @223.5.5.5 "$TARGET_DOMAIN" | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1)

if [ -z "$CURRENT_IP" ]; then
    log "警告：无法解析域名 $TARGET_DOMAIN，跳过本次检测。"
    exit 1
fi

log "当前解析 IP 为: $CURRENT_IP"

# 2. 仅进行 Ping 连通性检测（发送 4 个包，单包超时 3 秒）
if ping -c 4 -W 3 "$CURRENT_IP" > /dev/null 2>&1; then
    log "检测正常：IP ($CURRENT_IP) 连通正常。"
else
    log "检测异常：IP ($CURRENT_IP) 无法 Ping 通，正在调用 API 更换 IP..."
    
    # 调用换 IP 的 API（设置 15 秒超时）
    API_RESPONSE=$(curl -s -m 15 "$CHANGE_IP_API")
    
    if [ $? -eq 0 ]; then
        log "API 调用成功！返回内容: $API_RESPONSE"
    else
        log "API 调用失败！请检查网络或 API 网址是否有效。"
    fi
fi
