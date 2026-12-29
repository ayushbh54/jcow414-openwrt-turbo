# Risk, Legal, Cyber & Hardware Compliance Matrix

> **Purpose:** Reference documentation for academic lab reporting and safe operation of the Sercomm JioFiber JCOW414 under OpenWrt.

---

## 1. Legal & ISP Compliance

| Activity | Risk Level | Guidance |
| :--- | :--- | :--- |
| Flashing open-source OpenWrt onto owned/lab-authorized JCOW414 | **Low** | Permitted for educational interoperability research on owned hardware (e.g., Section 52(1)(ab), Indian Copyright Act, 1957). Always verify ownership/written lab authorization. |
| Extending an authorized Wi-Fi network (with owner's password) | **Low** | Standard networking lab operation. Never connect to unauthorized networks. |
| Running remote root-unlock tools (`JFxploit` / config patchers) | **Low (owned) / High (unauthorized)** | Legal only on hardware you own or have explicit written lab authorization to administer. Running against another person's router or network is unauthorized access (IT Act 2000, Sections 43 / 66). |
| `jiofiber-config native` on an authorized line provisioned to that router | **Low** | Uses the hardware's factory-assigned MAC and GPON serial without spoofing. |
| `jiofiber-config clone <SN> <MAC>` | **HIGH** | Copying another subscriber's GPON SN / WAN MAC violates ISP Terms of Service, causes **duplicate / rogue ONT conflicts** on the OLT (dropping the original subscriber's line and triggering automated alarms), and risks account suspension or telecom/cyber complaints. Never use without explicit ISP/owner authorization. |
| Exceeding legal RF TX power / modifying EEPROM calibration | **HIGH** | Violates WPC India wireless regulations, risks hardware damage, and causes power-amplifier clipping / EVM distortion that **reduces** real throughput. Always stay at legal EEPROM limits (`27 dBm` 2.4 GHz, `28 dBm` 5 GHz). |

---

## 2. Cybersecurity & Privacy Hygiene

1. **Change Default Credentials Immediately:** Fresh OpenWrt boots with an empty `root` password and default Wi-Fi key `openwrt123`. Set strong unique passwords for both `root` and all Wi-Fi APs before exposing the device.
2. **Keep `wan` / `wwan` / `wwan5` Firewalled:** Verify `input='REJECT'` and `forward='DROP'` on the firewall `wan` zone so no device on the upstream Wi-Fi network can access SSH (`22`) or LuCI (`80`).
3. **Never Leave Old Stock Firmware (`R2.15`) Online:** Older stock builds carry known command-injection and config-decryption flaws; use only offline during provisioning if required, then move immediately to OpenWrt.
4. **Verify Firmware Checksums:** Always check `SHA-256` (and `MD5` after transferring to `/tmp`) before writing to NAND flash.
5. **Sanitize Lab Reports & Public Repositories:** Always blur or remove:
   - Router serial numbers (`RSVO...`) and GPON serials (`SCOM...`)
   - WAN / LAN MAC addresses and BSSIDs
   - Public IPv6 prefixes (`2405:...`)
   - Admin, Wi-Fi, and PLOAM passwords

---

## 3. Hardware & Dual-Bank Flashing Safety

1. **Always Check `boot_flag` BEFORE Writing:**
   - Run `/usr/bin/sys bootflag read` and `/usr/bin/sys bootflag checksum` before running `mtd -f write`.
   - On some JCOW414 units, stock firmware ships booted from **`boot_flag = 0` (`tclinux` / `mtd4`)**. Writing directly to `tclinux` and swapping would overwrite the active OS and boot into the old stock bank instead of OpenWrt!
   - Correct flow when `current boot_flag = 0`: swap to verified `image[1]` (`boot_flag = 1`) first → reboot → verify `current boot_flag = 1` → flash OpenWrt to idle `tclinux` (`mtd4`) → swap (`1 -> 0`) → reboot.
2. **Protected Partitions (NEVER Erase or Overwrite):**
   - `mtd0` (`bootloader` / TcBoot)
   - `mtd1` (`romfile` / factory calibration)
   - `mtd7` (`tclinux_slave` / Bank 2 untouched stock recovery image)
   - `mtd13` (`reservearea`)
3. **Never Connect Mac USB-C to Router USB-A as LAN:** Both ports are USB Hosts; use Ethernet (or Wi-Fi with strict MD5 verification prior to `mtd`).
4. **Avoid Subnet Clashes:** Default OpenWrt LAN (`192.168.1.1`) clashes with Airtel / TP-Link (`192.168.1.x`). Change OpenWrt LAN to `192.168.10.1/24`.
5. **Never Distribute Vendor Firmware Blobs:** Do not commit `.img`, `.sig`, or `.trx` files to version control; reference official upstream release links and checksums instead.
