#!/bin/sh
# ==============================================================================
# Sercomm JioFiber JCOW414 (OpenWrt) — Full-Performance Dual-Band Extender Setup
# ==============================================================================
# Run this script ON the OpenWrt router as root (e.g. via SSH) after flashing
# UdayKhare09/jcow414-openwrt v1.0.0.
#
# All credentials are supplied via environment variables or interactive prompts.
# Zero secrets or hardcoded passwords exist in this script.
#
# Example:
#   UPSTREAM_2G_SSID="MyMainWiFi" \
#   UPSTREAM_5G_SSID="MyMainWiFi_5G" \
#   UPSTREAM_PASS="<password>" \
#   AP_2G_SSID="Extender_2.4G" \
#   AP_5G_SSID="Extender_5G" \
#   AP_PASS="<strong-password>" \
#   ADMIN_PASS="<strong-admin-password>" \
#   LAN_IP="192.168.10.1" \
#   SQM_DOWN_KBPS="40000" \
#   SQM_UP_KBPS="41000" \
#   sh setup-jcow414-extender.sh
# ==============================================================================

set -eu

prompt_required() {
    var_name="$1"
    label="$2"
    hidden="${3:-0}"
    eval "current=\${$var_name:-}"
    if [ -n "$current" ]; then
        return 0
    fi
    if [ "$hidden" = "1" ]; then
        printf "%s: " "$label"
        stty -echo 2>/dev/null || true
        read -r val
        stty echo 2>/dev/null || true
        echo ""
    else
        printf "%s: " "$label"
        read -r val
    fi
    if [ -z "$val" ]; then
        echo "[-] Error: $var_name is required and cannot be empty." >&2
        exit 1
    fi
    eval "$var_name=\$val"
}

prompt_required UPSTREAM_2G_SSID "Upstream 2.4 GHz SSID"
prompt_required UPSTREAM_5G_SSID "Upstream 5 GHz SSID"
prompt_required UPSTREAM_PASS    "Upstream Wi-Fi Password" 1
prompt_required AP_2G_SSID       "Jio Extender 2.4 GHz SSID"
prompt_required AP_5G_SSID       "Jio Extender 5 GHz SSID"
prompt_required AP_PASS          "Jio Extender Wi-Fi Password (min 8 chars)" 1
prompt_required ADMIN_PASS       "OpenWrt root Admin Password" 1

LAN_IP="${LAN_IP:-192.168.10.1}"
CH_2G="${CH_2G:-11}"
CH_5G="${CH_5G:-161}"
SQM_DOWN_KBPS="${SQM_DOWN_KBPS:-0}"
SQM_UP_KBPS="${SQM_UP_KBPS:-0}"
TIMEZONE_NAME="${TIMEZONE_NAME:-Asia/Kolkata}"
TIMEZONE_SPEC="${TIMEZONE_SPEC:-IST-5:30}"
ENABLE_ADBLOCK="${ENABLE_ADBLOCK:-1}"
ENABLE_LED_DAEMON="${ENABLE_LED_DAEMON:-1}"

if [ "${#AP_PASS}" -lt 8 ]; then
    echo "[-] Error: AP_PASS must be at least 8 characters for WPA2-PSK." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[*] 1/9 Backing up original configs to /root/config_backup_orig/..."
mkdir -p /root/config_backup_orig
for f in wireless network firewall dhcp system adblock-fast sqm; do
    [ -f "/etc/config/$f" ] && cp "/etc/config/$f" "/root/config_backup_orig/$f"
done
[ -f /usr/share/hostap/common.uc ] && cp /usr/share/hostap/common.uc /root/config_backup_orig/common.uc.orig

echo "[*] 2/9 Applying hostap/common.uc wdev_set_up() AP+STA fix..."
if grep -q 'Could not set the interface flags' /usr/share/hostap/common.uc 2>/dev/null; then
    sed -i 's|if (!ret)|let err = rtnl.error(); if (err) return err;|; /Could not set the interface flags/d' /usr/share/hostap/common.uc
    echo "[+] Patched /usr/share/hostap/common.uc"
else
    echo "[*] /usr/share/hostap/common.uc already patched or differs; skipping."
fi

echo "[*] 3/9 Configuring LAN ($LAN_IP), dual uplinks (wwan5 metric 10, wwan metric 20), and packet steering..."
uci set network.lan.ipaddr="$LAN_IP"
uci set network.globals.packet_steering='1'
uci set network.wan.metric='30'

uci set network.wwan=interface
uci set network.wwan.proto='dhcp'
uci set network.wwan.metric='20'
uci set network.wwan.hostname='*'

uci set network.wwan5=interface
uci set network.wwan5.proto='dhcp'
uci set network.wwan5.metric='10'
uci set network.wwan5.hostname='*'
uci commit network

uci del_list firewall.@zone[1].network='wwan' 2>/dev/null || true
uci del_list firewall.@zone[1].network='wwan5' 2>/dev/null || true
uci add_list firewall.@zone[1].network='wwan'
uci add_list firewall.@zone[1].network='wwan5'
uci set firewall.@defaults[0].flow_offloading='1'
uci commit firewall

echo "[*] 4/9 Configuring dual-band AP+STA (2.4G Ch $CH_2G + 5G Ch $CH_5G VHT80)..."
# Derive locally-administered unicast MACs for STA interfaces from AP MACs
AP_MAC_2G="$(iw dev phy0-ap0 info 2>/dev/null | awk '/addr /{print $2}' || true)"
AP_MAC_5G="$(iw dev phy1-ap0 info 2>/dev/null | awk '/addr /{print $2}' || true)"
make_la_mac() {
    mac="$1"
    [ -z "$mac" ] && return 1
    first="$(echo "$mac" | cut -d: -f1)"
    rest="$(echo "$mac" | cut -d: -f2-)"
    printf "%02x:%s\n" $(( 0x$first | 0x02 )) "$rest"
}
STA_MAC_2G="$(make_la_mac "$AP_MAC_2G" || echo "")"
STA_MAC_5G="$(make_la_mac "$AP_MAC_5G" || echo "")"

uci set wireless.radio0.channel="$CH_2G"
uci set wireless.radio0.htmode='HT20'
uci set wireless.radio0.country='IN'
uci set wireless.radio0.noscan='1'
uci set wireless.radio0.disabled='0'

uci set wireless.default_radio0.ssid="$AP_2G_SSID"
uci set wireless.default_radio0.key="$AP_PASS"
uci set wireless.default_radio0.encryption='psk2'
uci set wireless.default_radio0.ieee80211w='0'
uci set wireless.default_radio0.disassoc_low_ack='0'
uci set wireless.default_radio0.max_inactivity='1800'
uci set wireless.default_radio0.wpa_group_rekey='86400'
uci set wireless.default_radio0.skip_inactivity_poll='0'
uci set wireless.default_radio0.uapsd='0'
uci set wireless.default_radio0.network='lan'
uci set wireless.default_radio0.disabled='0'

uci set wireless.wwan_sta=wifi-iface
uci set wireless.wwan_sta.device='radio0'
uci set wireless.wwan_sta.mode='sta'
uci set wireless.wwan_sta.network='wwan'
uci set wireless.wwan_sta.ssid="$UPSTREAM_2G_SSID"
uci set wireless.wwan_sta.encryption='psk-mixed'
uci set wireless.wwan_sta.key="$UPSTREAM_PASS"
[ -n "$STA_MAC_2G" ] && uci set wireless.wwan_sta.macaddr="$STA_MAC_2G"
uci set wireless.wwan_sta.disabled='0'

uci set wireless.radio1.channel="$CH_5G"
uci set wireless.radio1.htmode='VHT80'
uci set wireless.radio1.country='IN'
uci set wireless.radio1.noscan='1'
uci set wireless.radio1.disabled='0'

uci set wireless.default_radio1.ssid="$AP_5G_SSID"
uci set wireless.default_radio1.key="$AP_PASS"
uci set wireless.default_radio1.encryption='psk2'
uci set wireless.default_radio1.ieee80211w='0'
uci set wireless.default_radio1.disassoc_low_ack='0'
uci set wireless.default_radio1.max_inactivity='1800'
uci set wireless.default_radio1.wpa_group_rekey='86400'
uci set wireless.default_radio1.skip_inactivity_poll='0'
uci set wireless.default_radio1.uapsd='0'
uci set wireless.default_radio1.network='lan'
uci set wireless.default_radio1.disabled='0'

uci set wireless.wwan5_sta=wifi-iface
uci set wireless.wwan5_sta.device='radio1'
uci set wireless.wwan5_sta.mode='sta'
uci set wireless.wwan5_sta.network='wwan5'
uci set wireless.wwan5_sta.ssid="$UPSTREAM_5G_SSID"
uci set wireless.wwan5_sta.encryption='psk-mixed'
uci set wireless.wwan5_sta.key="$UPSTREAM_PASS"
[ -n "$STA_MAC_5G" ] && uci set wireless.wwan5_sta.macaddr="$STA_MAC_5G"
uci set wireless.wwan5_sta.disabled='0'
uci commit wireless

echo "[*] 5/9 Applying kernel sysctl tuning, AQL tuning script, and 10K DNS cache..."
if [ -f "$REPO_ROOT/configs/99-jcow414-perf.conf" ]; then
    cp "$REPO_ROOT/configs/99-jcow414-perf.conf" /etc/sysctl.d/99-jcow414-perf.conf
    sysctl -p /etc/sysctl.d/99-jcow414-perf.conf
fi
if [ -f "$REPO_ROOT/scripts/jcow414-turbo-tune" ]; then
    cp "$REPO_ROOT/scripts/jcow414-turbo-tune" /usr/sbin/jcow414-turbo-tune
    chmod +x /usr/sbin/jcow414-turbo-tune
    if ! grep -q jcow414-turbo-tune /etc/rc.local 2>/dev/null; then
        sed -i '/^exit 0/i /usr/sbin/jcow414-turbo-tune &' /etc/rc.local
    fi
fi

uci set dhcp.@dnsmasq[0].cachesize='10000'
uci set dhcp.@dnsmasq[0].min_cache_ttl='300'
# Silence odhcpd 'No default route present' spam when using IPv4-only Wi-Fi uplinks.
# Re-enable with ra='server' dhcpv6='server' if using live IPv6 GPON fiber.
uci set dhcp.lan.ra='disabled'
uci set dhcp.lan.dhcpv6='disabled'
uci commit dhcp

echo "[*] 6/9 Configuring SQM/CAKE (only if SQM_DOWN_KBPS and SQM_UP_KBPS > 0)..."
if [ "$SQM_DOWN_KBPS" -gt 0 ] && [ "$SQM_UP_KBPS" -gt 0 ]; then
    uci -q delete sqm.eth1 || true
    uci set sqm.wwan5=queue
    uci set sqm.wwan5.enabled='1'
    uci set sqm.wwan5.interface='phy1-sta0'
    uci set sqm.wwan5.download="$SQM_DOWN_KBPS"
    uci set sqm.wwan5.upload="$SQM_UP_KBPS"
    uci set sqm.wwan5.qdisc='cake'
    uci set sqm.wwan5.script='layer_cake.qos'
    uci set sqm.wwan5.qdisc_advanced='1'
    uci set sqm.wwan5.qdisc_really_really_advanced='1'
    uci set sqm.wwan5.squash_dscp='1'
    uci set sqm.wwan5.squash_ingress='1'
    uci set sqm.wwan5.ingress_ecn='ECN'
    uci set sqm.wwan5.egress_ecn='ECN'
    uci set sqm.wwan5.linklayer='ethernet'
    uci set sqm.wwan5.overhead='18'
    uci set sqm.wwan5.use_mq='0'
    uci set sqm.wwan5.iqdisc_opts='nat dual-dsthost ingress besteffort wash rtt 40ms'
    uci set sqm.wwan5.eqdisc_opts='nat dual-srchost diffserv4 rtt 40ms'
    uci commit sqm
    /etc/init.d/sqm enable
fi

echo "[*] 7/9 Configuring timezone, disabling unused idle SMB/WSDD daemons, enabling monitors..."
uci set system.@system[0].zonename="$TIMEZONE_NAME"
uci set system.@system[0].timezone="$TIMEZONE_SPEC"
if [ "$ENABLE_LED_DAEMON" = "1" ] && [ -f "$REPO_ROOT/scripts/jio-led-monitor" ]; then
    uci -q delete system.led_boot_red || true
    uci -q delete system.led_boot_green || true
    uci -q delete system.led_boot_blue || true
    uci set system.led_boot_red=led
    uci set system.led_boot_red.name='Boot Red'
    uci set system.led_boot_red.sysfs='red:status'
    uci set system.led_boot_red.trigger='default-on'
    uci set system.led_boot_green=led
    uci set system.led_boot_green.name='Boot Green'
    uci set system.led_boot_green.sysfs='green:status'
    uci set system.led_boot_green.trigger='none'
    uci set system.led_boot_green.default='0'
    uci set system.led_boot_blue=led
    uci set system.led_boot_blue.name='Boot Blue'
    uci set system.led_boot_blue.sysfs='blue:status'
    uci set system.led_boot_blue.trigger='none'
    uci set system.led_boot_blue.default='0'
    cp "$REPO_ROOT/scripts/jio-led-monitor" /usr/sbin/jio-led-monitor
    chmod +x /usr/sbin/jio-led-monitor
    cp "$REPO_ROOT/init.d/jio-led-monitor" /etc/init.d/jio-led-monitor
    chmod +x /etc/init.d/jio-led-monitor
    /etc/init.d/jio-led-monitor enable
fi
uci commit system

for svc in ksmbd wsdd2; do
    if [ -x "/etc/init.d/$svc" ]; then
        "/etc/init.d/$svc" stop 2>/dev/null || true
        "/etc/init.d/$svc" disable 2>/dev/null || true
    fi
done
for svc in collectd nlbwmon; do
    [ -x "/etc/init.d/$svc" ] && "/etc/init.d/$svc" enable 2>/dev/null || true
done

echo "[*] 8/9 Setting root password..."
printf '%s\n%s\n' "$ADMIN_PASS" "$ADMIN_PASS" | passwd root

if [ "$ENABLE_ADBLOCK" = "1" ] && [ -x /etc/init.d/adblock-fast ]; then
    echo "[*] Enabling adblock-fast (Hagezi Pro, AdAway, CERT Polska, NoCoin)..."
    uci set adblock-fast.config.enabled='1'
    # Leave force_dns='0' here so https-dns-proxy remains the single firewall redirector for ports 53/853
    uci set adblock-fast.config.force_dns='0'
    uci set adblock-fast.config.compressed_cache='1'
    uci set adblock-fast.config.compressed_cache_dir='/etc'
    uci set adblock-fast.config.dns='dnsmasq.servers'
    i=0
    while uci -q get "adblock-fast.@file_url[$i]" >/dev/null; do
        name="$(uci -q get "adblock-fast.@file_url[$i].name")"
        case "$name" in
            "Hagezi - Pro"|"CERT Polska - Dangerous Websites"|"AdAway - Hosts"|"Hoshsadiq - NoCoin Adblock List")
                uci set "adblock-fast.@file_url[$i].enabled=1"
                ;;
            *)
                uci set "adblock-fast.@file_url[$i].enabled=0"
                ;;
        esac
        i=$((i + 1))
    done
    uci commit adblock-fast
    /etc/init.d/adblock-fast enable
fi

echo "[*] 9/9 Complete! Rebooting router in 3 seconds to apply everything cleanly..."
echo "    After reboot (~60s), connect to '$AP_5G_SSID' or '$AP_2G_SSID' and open http://$LAN_IP"
sleep 3
reboot
