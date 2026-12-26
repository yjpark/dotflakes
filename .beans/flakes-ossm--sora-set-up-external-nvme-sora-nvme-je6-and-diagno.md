---
# flakes-ossm
title: 'sora: set up external NVMe sora-nvme-je6 and diagnose USB4 dock'
status: completed
type: task
created_at: 2026-12-26T14:14:25Z
updated_at: 2026-12-26T14:14:25Z
---

## State
_as of 2026-12-26 22:13 CST_
state:       wrapped — sora-nvme-je6 formatted APFS and verified stable in Ugreen USB case
what:        Bring up Seagate FireCuda 510 1TB external NVMe on sora for future Kura storage
where:       Mounted as `/Volumes/sora-nvme-je6` (APFS/GPT, 931 GiB) in Ugreen RTL9220 case; dock M.2 bay left empty
decided:     Keep FireCuda 510 in Ugreen RTL9220 (10 Gb/s, bus-powered, silicone thermal pad) → passes 4 GiB uncached R/W cleanly and stays cool
decided:     Do not use FireCuda 510 in sora's ASMedia ASM246x USB4 dock → drops with Loss of MMIO space on >1 GiB writes; defer new low-power 2TB SSD due to 2026 NAND prices
next_action: none
aliases:     sora-nvme-je6, USB_1T, FireCuda 510

## Stages

### 2026-12-26 22:13 CST · wrapup
done:      Diagnosed FireCuda 510 (serial 7MY00JE6, fw STES1024, SMART PASSED, 4% wear, 0 media errors, PS0 10.73W); added thermal pad, formatted APFS as `sora-nvme-je6`, verified 4 GiB uncached write 972.9 MiB/s / read 817.5 MiB/s in Ugreen RTL9220 with zero kernel errors.
decided:   Run `sora-nvme-je6` in Ugreen RTL9220 case (bus-powered, cool) for Kura; leave ASM246x (0x174c:0x2463, fw 54.17) dock M.2 bay empty until adding a low-power (~3–4 W) SSD like WD SN5000 or ZhiTai TiPlus7100.
ruled out: Running FireCuda 510 without thermal pad (thermal lockup in 1–7 min); using FireCuda 510 in ASM246x USB4 dock (repeatable `Loss of MMIO space. Write. CSTS=0xffffffff` after ~1 GiB write even cooled + dual-cable powered); ASM246x firmware flash (54.17 is already 2025 build).
where:     `/Volumes/sora-nvme-je6` (host `sora`), Kura design at `~/agents/edger/kura`

## Summary of Changes

- Verified SMART health of Seagate FireCuda 510 1 TB (`7MY00JE6`, `STES1024`): `PASSED`, 100% spare, 4% used (26 TBW), 0 media errors, PS0 max `10.73W`.
- Isolated two distinct issues: missing thermal coupling (fixed with silicone thermal pad) and sustained-write drops (`Loss of MMIO space. Write. CSTS=0xffffffff`) specifically inside the `ASMedia ASM246x` (`fw 54.17`) dock.
- Erased NTFS `USB_1T` and formatted as APFS (GPT) volume `sora-nvme-je6` (931 GiB).
- Confirmed 4 GiB uncached write (`972.9 MiB/s`) and read (`817.5 MiB/s`) in the Ugreen `RTL9220` (`0x0bda:0x9220`) USB case with zero errors and cool operation on bus power alone.
