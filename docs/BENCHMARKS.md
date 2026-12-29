# Verified Live Benchmark Results — Sercomm JCOW414 (OpenWrt)

> Measured live on a Sercomm JCOW414 running OpenWrt `23.05-jcow414` (Linux `6.18.55`, EcoNet EN7528HU 4-VPE MIPS 1004Kc, MT7603E + MT7613BE) in dual-band AP+STA extender mode over a symmetrical ~40/40 Mbps FTTH upstream link. All identifiers, passwords, and MACs are redacted.

---

## 1. Upstream Band Comparison (Proves Why 5 GHz Must Stay Primary)

| Test Case | Payload | Measured Throughput | Link Rate / Signal | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| **5 GHz Uplink (`phy1-sta0`, VHT80, Ch 161)** | 25 MB single stream | **`41.1 Mbps`** (`5.13 MB/s`) | 351–585 Mbit/s @ `-70 to -72 dBm` | **100% of ISP plan rate** |
| **5 GHz Uplink (4x Parallel Streams)** | 4 × 10 MB = 40 MB | **`40.5 Mbps`** (`5.06 MB/s`) | 390 Mbit/s @ `-70 dBm` | Line saturated, zero router bottleneck |
| **5 GHz Upload (`phy1-sta0`, VHT80)** | 5 MB POST | **`43.0 Mbps`** (`5.37 MB/s`) | 585 Mbit/s @ `-72 dBm` | **100% of ISP upload rate** |
| **2.4 GHz Uplink Only (`phy0-sta0`, HT20, Ch 11)** | 10 MB single stream | **`16.0 Mbps`** (`2.01 MB/s`) | 104 / 78 Mbit/s @ `-48 dBm` | **2.5× slower than 5 GHz** |

> **Key Engineering Finding:** Connecting upstream 2.4 GHz to downstream 5 GHz (`2.4G → 5G`) or using equal-cost multi-path (`ECMP`) across both radios on the *same* upstream ISP router **reduces** effective speed from ~41 Mbps to ~16 Mbps on flows placed on 2.4 GHz. Using **5 GHz as primary (`metric 10`)** and **2.4 GHz strictly as failover (`metric 20`)** achieves full line rate on **both** extender APs (`5G` and `2.4G`) simultaneously.

---

## 2. Latency & Bufferbloat (Before vs After Tuning)

| Test Condition | `1.1.1.1` Ping (min / avg / max) | Packet Loss | Active Queue / Tuning |
| :--- | :--- | :--- | :--- |
| **Baseline (before AQL + `layer_cake` `rtt 20ms`)** | `5.48 / 6.58 / 7.53 ms` | 0% | `flow_offloading='1'` only |
| **Under 25 MB Download (`piece_of_cake`, 38/39 Mbps)** | `5.52 / 9.51 / 7.70 ms` *(1 spike 57.5 ms)* | — | `rtt 100ms`, `besteffort`, `dropped 28` |
| **After `layer_cake` (`diffserv4`, `dual-host`, `rtt 20ms`) + AQL + 10K DNS Cache** | **`5.22 / 5.53 / 5.79 ms`** *(0.28 ms jitter!)* | **0%** | `40/41 Mbps`, `ECN`, `overhead 18`, AQL `12000` |
| **End-to-End Client via `1082_5G` (2 wireless hops, weak `-84 dBm` client)** | **`12.11 / 12.21 / 12.31 ms`** | **0%** | Client ↔ Jio ↔ Upstream ↔ `1.1.1.1` |

---

## 3. Resource Footprint (All Features Enabled Simultaneously)

| Metric | Measured Value |
| :--- | :--- |
| **RAM Available** | **`287.7 MB / 431.2 MB` (67% free)** with `adblock-fast` (401,908 entries), `CAKE`, `collectd`, `nlbwmon`, `https-dns-proxy`, `jio-led-monitor`, and dual-band AP+STA active |
| **Overlay Storage Used** | `~0%` (`28 MB` free of `29.7 MB`) |
| **CPU Utilization (idle)** | `93% idle` (4 MIPS 1004Kc VPEs, threaded NAPI enabled) |
| **Active TX Power (Legal EEPROM Max)** | `2.4 GHz`: **`27.0 dBm`** (Ch 11) \| `5 GHz`: **`28.0 dBm`** (Ch 161 non-DFS) |
| **Wireless Power Save** | `off` on all 4 interfaces (`phy0-ap0`, `phy0-sta0`, `phy1-ap0`, `phy1-sta0`) |
| **AdBlock Live Verification** | `doubleclick.net` → `NXDOMAIN` (blocked); `google.com` → resolved normally via DoH |
| **Unused Daemons Disabled** | `ksmbd` (port 445), `wsdd2` (ports 3702/5355), `upnpd` |
