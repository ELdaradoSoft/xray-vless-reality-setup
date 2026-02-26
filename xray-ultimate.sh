cat > /tmp/xray_ultimate.sh <<'FINALSCRIPT' && chmod +x /tmp/xray_ultimate.sh && sudo /tmp/xray_ultimate.sh
#!/bin/bash
set -e
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
if [ "$EUID" -ne 0 ]; then echo -e "${RED}Запустите с правами root.${NC}"; exit 1; fi
if [ ! -f /etc/debian_version ]; then echo -e "${RED}Только Debian/Ubuntu.${NC}"; exit 1; fi
echo -e "${GREEN}Начинаем полную установку Xray VLESS Reality с поддержкой QUIC...${NC}"
apt update -y
apt install -y curl openssl iproute2 cron
bash <(curl -Ls https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh) install
UUID=$(cat /proc/sys/kernel/random/uuid)
KEYS=$(/usr/local/bin/xray x25519)
PRIVATE_KEY=$(echo "$KEYS" | awk '/PrivateKey/ {print $2}')
PUBLIC_KEY=$(echo "$KEYS" | awk '/Password/ {print $2}')
SHORTID=$(openssl rand -hex 8)
SNI_LIST=("www.cloudflare.com" "www.microsoft.com" "www.amazon.com" "www.google.com" "www.discord.com" "www.github.com" "www.zoom.us")
SNI=${SNI_LIST[$RANDOM % ${#SNI_LIST[@]}]}
echo -e "${GREEN}Выбран SNI: $SNI${NC}"
mkdir -p /usr/local/etc/xray
cat > /usr/local/etc/xray/config.json <<EOF
{
  "log": {"loglevel": "warning"},
  "inbounds": [{
    "port": 443,
    "protocol": "vless",
    "settings": {
      "clients": [{"id": "$UUID"}],
      "decryption": "none"
    },
    "streamSettings": {
      "network": "tcp",
      "security": "reality",
      "realitySettings": {
        "show": false,
        "dest": "$SNI:443",
        "xver": 0,
        "serverNames": ["$SNI"],
        "privateKey": "$PRIVATE_KEY",
        "shortIds": ["$SHORTID"]
      }
    },
    "sniffing": {
      "enabled": true,
      "destOverride": ["http", "tls", "quic"]
    }
  }],
  "outbounds": [{"protocol": "freedom"}]
}
EOF
KERNEL_VERSION=$(uname -r | cut -d. -f1-2)
if command -v bc &>/dev/null && (( $(echo "$KERNEL_VERSION >= 4.9" | bc -l) )); then
    echo -e "${GREEN}Включаем BBR...${NC}"
    cat >> /etc/sysctl.conf <<SYSCTL
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.ipv4.tcp_rmem = 4096 87380 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216
net.ipv4.tcp_slow_start_after_idle = 0
SYSCTL
    sysctl -p
fi
if command -v ufw &>/dev/null; then
    ufw allow 443/tcp
    ufw reload
fi
systemctl restart xray
systemctl enable xray
if systemctl is-active --quiet xray; then
    echo -e "${GREEN}Xray активен.${NC}"
else
    echo -e "${RED}Xray не запустился. Журнал: journalctl -u xray${NC}"
    exit 1
fi
SERVER_IP=$(curl -s -4 ifconfig.me || curl -s ifconfig.me)
VLESS_LINK="vless://$UUID@$SERVER_IP:443?encryption=none&security=reality&sni=$SNI&fp=chrome&pbk=$PUBLIC_KEY&sid=$SHORTID&type=tcp#VLESS-REALITY"
echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}        ГОТОВЫЙ VLESS КОНФИГ (с QUIC)          ${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""
echo -e "${YELLOW}$VLESS_LINK${NC}"
echo ""
echo "UUID:       $UUID"
echo "PublicKey:  $PUBLIC_KEY"
echo "ShortID:    $SHORTID"
echo "SNI:        $SNI"
echo "Fingerprint: chrome"
echo "Port:       443"
echo -e "${GREEN}===============================================${NC}"
FINALSCRIPT
