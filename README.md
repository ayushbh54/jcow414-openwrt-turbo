# Sercomm JioFiber JCOW414 — High-Performance OpenWrt Dual-Band Extender & GPON Lab

![OpenWrt](https://img.shields.io/badge/OpenWrt-23.05--jcow414-blue)
![Kernel](https://img.shields.io/badge/Linux-6.18.55-brightgreen)
![SoC](https://img.shields.io/badge/SoC-EcoNet%20EN7528HU%20(4%20VPE)-orange)
![Dual--Bank](https://img.shields.io/badge/Safety-Dual--Bank%20Protected-success)
![AdBlock](https://img.shields.io/badge/AdBlock-401K%2B%20Domains-red)
![SQM](https://img.shields.io/badge/SQM-CAKE%20diffserv4%20rtt%2020ms-purple)
![License](https://img.shields.io/badge/License-MIT-yellow)

A complete, reproducible, research-backed **OpenWrt lab kit** for the **Sercomm JioFiber JCOW414** router covering:

1. **Task 1 — Dual-Band Simultaneous `AP + STA` Extender** (`2.4G → 2.4G` + `5G → 5G`, `metric 10/20` automatic failover, full legal EEPROM power, zero bloat).
2. **Task 2 — Native GPON / OMCI Configuration** (`/usr/sbin/jiofiber-config`, ITU-T G.984/G.988, `VLAN 1015`).
3. **Task 3 — Legal, Cyber, ISP & Hardware Risk Analysis** ([`docs/RISK_AND_COMPLIANCE.md`](docs/RISK_AND_COMPLIANCE.md)).
4. **Bonus Engineering:**
   - **Verified `boot_flag = 0` Dual-Bank Safety Procedure** (prevents overwriting the active stock bank!).
   - **1-Line Upstream `ucode` `hostap/common.uc` Bugfix** (fixes `Failed to bring up device phy0-sta0: Could not set the interface flags` on OpenWrt `AP + STA` builds!).
   - **Stock-Style Jio Front Status LED Daemon** (Solid Red boot → Blinking Red no-internet → Solid Green online).
   - **Research-Backed Latency & Throughput Tuning** (`layer_cake.qos` `diffserv4` `rtt 20ms`, `AQL`, `mt76` threaded NAPI, `SCS`, `packet_steering`, `10K` `dnsmasq` RAM cache, `401K+` domain `adblock-fast`, `sysctl` turbo tuning).

> [!CAUTION]
> **Educational & Authorized Hardware Only.** Only flash or test devices you own or have explicit written authorization to administer. No passwords, serial numbers, MAC addresses, or proprietary vendor firmware binaries are included in this repository. Read [`docs/RISK_AND_COMPLIANCE.md`](docs/RISK_AND_COMPLIANCE.md) before proceeding.

---

## Architecture Overview

```mermaid
flowchart LR
    ISP["Upstream Router<br/>(5 GHz Ch 161 + 2.4 GHz Ch 11)<br/>192.168.1.0/24"]
    STA5["phy1-sta0 (wwan5)<br/>VHT80 • 28 dBm • metric 10<br/>PRIMARY + CAKE diffserv4"]
    STA2["phy0-sta0 (wwan)<br/>HT20 • 27 dBm • metric 20<br/>AUTO-FAILOVER"]
    CORE["JCOW414 OpenWrt (EN7528HU)<br/>LAN: 192.168.10.1/24 (No Clash)<br/>flowtable • AQL • NAPI • DoH<br/>AdBlock 401K • LED Monitor"]
    AP5["1082_5G (phy1-ap0)<br/>VHT80 • Peak Speed"]
    AP2["1082_2.4G (phy0-ap0)<br/>HT20 • Max Range"]
    GPON["pon0.1015 (xPON / OMCI)<br/>jiofiber-config native<br/>metric 30 (Task 2)"]

    ISP <-->|"Primary Backhaul"| STA5
    ISP <-.->|"Failover Backup"| STA2
    STA5 --> CORE
    STA2 --> CORE
    GPON -.->|"Optical Fiber Line"| CORE
    CORE --> AP5
    CORE --> AP2
```

---

## Hardware Specifications

| Component | Specification |
| :--- | :--- |
| **Model** | Sercomm JioFiber JCOW414 |
| **SoC** | EcoNet / Airoha EN7528HU (Dual-Core MIPS 1004Kc, **4 VPEs**, `mipsel_24kc`) |
| **RAM** | 512 MB DDR3 (**431 MB usable** in OpenWrt) |
| **Flash** | 256 MB SPI-NAND (Dual-bank: `mtd4` `tclinux` + `mtd7` `tclinux_slave`) |
| **LAN Switch** | 4× Gigabit Ethernet via MediaTek MT7530 DSA (`lan1`–`lan4` → `br-lan`) |
| **2.4 GHz Radio** | MediaTek MT7603E (802.11b/g/n 2×2 MIMO, **max `27.0 dBm`** EEPROM) |
| **5 GHz Radio** | MediaTek MT7613BE / MT7615E (802.11a/n/ac VHT80, **max `28.0 dBm`** non-DFS EEPROM) |
| **Optical WAN** | EcoNet GPON MAC (`pon0`, VLAN `1015`, `/usr/sbin/jiofiber-config`) |
| **USB** | 2× USB Host ports (USB 2.0 / USB 3.0) |

---

## Key Discoveries & Fixes Included

### 1. Upstream `hostap/common.uc` Bugfix (`AP + STA` Client Mode)
On this OpenWrt build (`LuCI Master 26.307` / Linux `6.18.55`), `wpa_supplicant` fails to start any `sta` interface with:
```text
Failed to bring up device phy0-sta0: Could not set the interface flags
```
**Root Cause:** In `/usr/share/hostap/common.uc`, `rtnl.request(rtnl.const.RTM_SETLINK, ...)` returns `null` (with `rtnl.error() == null`) on success, so `if (!ret)` falsely aborts and removes the interface!  
**Fix:** [`patches/hostap-common-uc-wdev-set-up.patch`](patches/hostap-common-uc-wdev-set-up.patch) switches to checking `rtnl.error()` (matching line 142 of the same file) — verified both success (`phy0-sta0` / `phy1-sta0` connect immediately) and error cases (`nosuchdev99` returns proper error text).

### 2. Dual-Bank `boot_flag = 0` Safety Catch
Stock JCOW414 firmware (`R2.52.1`) often arrives booted from **`boot_flag = 0` (`tclinux` / `mtd4`)**. Flashing `tclinux` and immediately swapping `boot_flag` (`0 → 1`) would overwrite the live running OS and boot into the old stock bank instead of OpenWrt!

**Always verify first inside stock root shell:**
```sh
cat /proc/mtd
/usr/bin/sys bootflag read
/usr/bin/sys bootflag checksum
```
If `current boot_flag = 0` and `image[1] checksum=[...] is ok`:
1. Swap to verified backup bank **`image[1]`** first: `/usr/bin/sys bootflag swap && reboot`
2. Reconnect, confirm **`current boot_flag = 1`**
3. Download OpenWrt `.trx` to `/tmp/fw.trx` and verify checksum:
   - **Source:** [UdayKhare09/jcow414-openwrt v1.0.0](https://github.com/UdayKhare09/jcow414-openwrt/releases/tag/v1.0.0) (`openwrt-jcow414-squashfs-tclinux.trx`, `12,320,768` bytes)
   - **SHA-256:** `a4bd6d395eef67c12b66aa09f15def240ce4c9fdae5aadda159d286a04c317a4`
   - **MD5:** `0ba557f1e374c249b687c9585f712661`
4. Flash **ONLY** idle `tclinux` (`mtd4`), verify `boot_flag = 0`, and reboot:
   ```sh
   mtd -f write /tmp/fw.trx tclinux
   /usr/bin/sys bootflag swap
   /usr/bin/sys bootflag read   # must show: current boot_flag = 0
   reboot
   ```
> Never touch `mtd0` (`bootloader`), `mtd1` (`romfile`), `mtd7` (`tclinux_slave`), or `mtd13` (`reservearea`).

### 3. Stock-Style Jio Front Status LED Daemon
Installed via [`scripts/jio-led-monitor`](scripts/jio-led-monitor) + [`init.d/jio-led-monitor`](init.d/jio-led-monitor):

| Router State | Front LED Behavior |
| :--- | :--- |
| Booting / loading services | **Solid RED** (`default-on`) |
| Loaded, no internet (2-fail anti-flicker debounce) | **Blinking RED** (kernel `timer`, 500 ms ON / 500 ms OFF) |
| Loaded + internet reachable (`1.1.1.1` / `8.8.8.8`) | **Solid GREEN** |

### 4. Research-Backed Performance & Latency Stack
* **SQM / `layer_cake.qos`** (*Bufferbloat.net / CAKE, IEEE LANMAN 2018*): `diffserv4` (4 priority tins: Gaming/Voice > Video > Best Effort > Bulk), `dual-dsthost` / `dual-srchost` (per-device fairness), `ECN`, `overhead 18`, **`rtt 20ms`** (5× faster congestion reaction vs default `100ms`). See [`configs/sqm-layer-cake.example.conf`](configs/sqm-layer-cake.example.conf).
* **AQL — Airtime Queue Limits** (*Toke Høiland-Jørgensen et al., "Ending the Anomaly", USENIX ATC 2017*): `aql_threshold=12000`, `VO 1500/4000`, `VI 2000/6000`, `BE 3000/8000`, `BK 2000/5000 us` via [`scripts/jcow414-turbo-tune`](scripts/jcow414-turbo-tune).
* **Multi-Core `mt76` Tuning**: `napi_threaded=1` (dedicated `[napi/phy0-0]×2`, `[napi/phy1-0]×2`, `[mt76-tx phy0]`, `[mt76-tx phy1]`), `AIRTIME_TX`/`AIRTIME_RX` fairness ON, `scs=1` (Smart Carrier Sense), `runtime-pm=0`, `power_save=off` on all 4 interfaces.
* **Kernel & Offload**: `flow_offloading='1'`, `packet_steering='1'`, `netdev_max_backlog=4096`, `tcp_fastopen=3`, `tcp_tw_reuse=1` ([`configs/99-jcow414-perf.conf`](configs/99-jcow414-perf.conf)).
* **DNS + AdBlock**: Cloudflare + Google DoH (`https-dns-proxy`), `dnsmasq` `cachesize=10000` (`min_cache_ttl=300`), `adblock-fast` blocking **401,906 domains** (`Hagezi Pro` + `AdAway` + `CERT Polska` + `NoCoin`, `force_dns=1`).
* **Zero Bloat**: Unused `ksmbd` (port 445), `wsdd2` (ports 3702/5355), and `upnpd` disabled.

---

## Verified Benchmark Summary

Full methodology & tables: [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md)

| Metric | Result |
| :--- | :--- |
| **5 GHz Uplink (`phy1-sta0`, VHT80)** | **`41.1 Mbps` down / `43.0 Mbps` up** *(100% of ISP plan)* |
| **2.4 GHz Uplink Only (`phy0-sta0`, HT20)** | `16.0 Mbps` down *(2.5× slower than 5 GHz)* |
| **Ping to `1.1.1.1` (after tuning)** | **`5.22 / 5.53 / 5.79 ms`** (`0.28 ms` jitter, `0%` loss) |
| **End-to-End Client (`1082_5G` → `1.1.1.1`)** | **`12.2 ms`** (`0%` loss, 2 wireless hops) |
| **Free RAM (all features ON)** | **`287.7 MB / 431.2 MB` (67% free)** |
| **AdBlock Verification** | `doubleclick.net` → `NXDOMAIN`, `google.com` → resolved OK |

---

## One-Command Automated Setup (After OpenWrt First Boot)

1. Connect to OpenWrt (`OpenWrt-JCOW414-5G` or Ethernet) and copy this repo to `/tmp/jcow414-openwrt-turbo` on the router:
   ```bash
   scp -r . root@192.168.1.1:/tmp/jcow414-openwrt-turbo
   ```
2. Run the interactive setup script on the router (prompts cleanly for SSIDs & passwords — zero hardcoded secrets!):
   ```sh
   ssh root@192.168.1.1
   cd /tmp/jcow414-openwrt-turbo
   SQM_DOWN_KBPS=40000 SQM_UP_KBPS=41000 sh scripts/setup-jcow414-extender.sh
   ```
   *(Set `SQM_DOWN_KBPS=0 SQM_UP_KBPS=0` if you want unshaped throughput on a faster/unmeasured plan, or tune to ~92–96% of your measured line rate.)*
3. After reboot (~60 s), connect to your new 5 GHz or 2.4 GHz Wi-Fi and open **`http://192.168.10.1`**!

---

## Task 2 — GPON / `jiofiber-config` Reference

The OpenWrt build ships `/usr/sbin/jiofiber-config` for live optical fiber lines (`pon0.1015`, VLAN `1015`):

```sh
# Inspect current xPON / OMCI and WAN configuration
jiofiber-config status

# Mode A: Use this physical router's native factory MAC and GPON serial (safe default)
jiofiber-config native

# Mode B: Authorized clone only (requires explicit ownership / ISP authorization!)
jiofiber-config clone <SUBSCRIBED_GPON_SN> <SUBSCRIBED_WAN_MAC> [PLOAM_PASS]
```
> See [`docs/RISK_AND_COMPLIANCE.md`](docs/RISK_AND_COMPLIANCE.md) before using `clone` mode on any live OLT.

---

## Revert to Stock Jio OS (Unbrickable Fallback)

Because Bank 2 (`tclinux_slave` / `boot_flag = 1`) remains untouched:
```sh
fw_setenv bootflag 1
reboot
```

---

## Competition / Viva FAQ (Key Technical Explanations)

* **Why NOT ECMP bonding across `phy1-sta0` (5G) + `phy0-sta0` (2.4G)?** Both connect to the *same* upstream router sharing one 40 Mbps ISP line. ECMP pushes half of all flows onto the 2.5× slower 2.4 GHz radio (`16 Mbps`). True ECMP / `mwan3` aggregation requires **two separate ISP links** (e.g., JioFiber `pon0.1015` + Airtel `phy1-sta0`).
* **Why NOT `Airtel 2.4G → Jio 5G`?** That bottlenecks every client to Airtel's 2.4 GHz speed (`16 Mbps` measured vs `41.1 Mbps` on 5 GHz). Keeping **5 GHz as primary backhaul** feeds both `5G` and `2.4G` APs at full line rate.
* **Why stay at `27 dBm` / `28 dBm` TX power?** That is the verified **hardware EEPROM + India WPC legal ceiling** (using non-DFS Ch 161 gives +4 dBm / 2.5× power over DFS channels capped at 24 dBm). Overdriving beyond PA limits induces clipping and EVM distortion, reducing throughput.
* **Why not TCP BBR?** The precompiled `6.18.55` kernel ships `reno` and `cubic` only; for a packet-forwarding router, `nftables flowtable` + `CAKE rtt 20ms` + `AQL` have a far larger latency/throughput impact than host TCP congestion control.

---

## Repository Structure

```text
jcow414-openwrt-turbo/
├── README.md                                  # Complete guide, architecture, benchmarks & FAQ
├── LICENSE                                    # MIT License
├── .gitignore                                 # Blocks firmware blobs, backups, and secrets
├── scripts/
│   ├── setup-jcow414-extender.sh              # Prompt/env-driven one-shot OpenWrt setup script
│   ├── jio-led-monitor                        # Stock-style Red/Green front status LED daemon
│   └── jcow414-turbo-tune                     # Persistent AQL, mt76 NAPI, SCS & power-save tuner
├── init.d/
│   └── jio-led-monitor                        # procd service definition (START=99)
├── configs/
│   ├── 99-jcow414-perf.conf                   # Persistent kernel sysctl tuning
│   └── sqm-layer-cake.example.conf            # SQM/CAKE diffserv4 rtt 20ms template
├── patches/
│   └── hostap-common-uc-wdev-set-up.patch     # Verified AP+STA ucode rtnl bugfix
└── docs/
    ├── BENCHMARKS.md                          # Live measured throughput, latency & RAM tables
    └── RISK_AND_COMPLIANCE.md                 # Legal, cyber, ISP, privacy & dual-bank risks
```

---

## Credits & References

* **[UdayKhare09/jcow414-openwrt](https://github.com/UdayKhare09/jcow414-openwrt)** — OpenWrt v23.05 port with GPON/OMCI stack for Sercomm JCOW414.
* **[Asjohn720/jiofiber-jcow414-openwrt](https://github.com/Asjohn720/jiofiber-jcow414-openwrt)** — Initial JCOW414 Device Tree & dual-bank bring-up.
* **[JFC-Group/JFxploit](https://github.com/JFC-Group/JFxploit)** — Stock web UI security research toolkit.
* **Toke Høiland-Jørgensen et al.** — *Ending the Anomaly: Achieving Low Latency and Airtime Fairness in WiFi* (USENIX ATC 2017) & *Piece of CAKE: A Comprehensive Queue Management Solution for Home Gateways* (LANMAN 2018).
* **[OpenWrt Project](https://openwrt.org/)** & **[Bufferbloat.net](https://www.bufferbloat.net/)**.
