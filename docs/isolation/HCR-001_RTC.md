# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-001
- **Title**: Hardware Real-Time Wall Clock (RTC Date, Time & UNIX Epoch)
- **Category**: [ ] New ISA Opcode  |  [x] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
ZeroOS currently only has `MMIO_TIMER_MS` (`0x003F0008`), which reports relative milliseconds since VM cold boot (starting from `0`). No existing MMIO register (`0x003F0000..0x003F01FC`) or ZS-32 ISA instruction can query the host operating system's real wall-clock calendar date, local time-of-day, or UNIX Epoch timestamp. Therefore, the AURA 720p desktop top-right clock can only show uptime (`00:01`), and kernel syscalls / EPOCH VCS commits cannot attach real wall-clock timestamps without a virtual RTC MMIO peripheral in `vm/zsvm.c`.

## 2. Proposed Hardware Interface
- **MMIO Registers** (assigned in FREE range `>= 0x003F0200`):
  - `0x003F0200` (`MMIO_RTC_DATE`): **R** — Packed local calendar date:
    - `bits [31:16]`: `year` (full Gregorian year, e.g., `2026`)
    - `bits [15:8]` : `month` (`1..12`)
    - `bits [7:0]`  : `day` (`1..31`)
  - `0x003F0204` (`MMIO_RTC_TIME`): **R** — Packed local wall-clock time & weekday:
    - `bits [27:24]`: `wday` (`0=Sun .. 6=Sat`)
    - `bits [23:16]`: `hour` (`0..23`)
    - `bits [15:8]` : `minute` (`0..59`)
    - `bits [7:0]`  : `second` (`0..59`)
  - `0x003F0208` (`MMIO_RTC_EPOCH`): **R** — 32-bit unsigned UNIX Epoch seconds `(uint32_t)time(NULL)`.
- **Thread-Safety / Async Behavior**:
  - Synchronous, non-blocking, read-only query (`time()` + `localtime_s`/`localtime_r`). Completes in < 1 microsecond and is completely safe to call from Core 0 (60 FPS compositor) or any SMP worker core without blocking.

## 3. Host C Implementation Contract (`vm/zsvm.c`)
```c
// Include <time.h> in vm/zsvm.c (already standard C)
// Inside mmio_read(uint32_t addr):
case 0x003F0200: { // MMIO_RTC_DATE: [31:16]=year, [15:8]=month(1..12), [7:0]=day(1..31)
    time_t now = time(NULL);
    struct tm lt;
#ifdef _WIN32
    localtime_s(&lt, &now);
#else
    localtime_r(&now, &lt);
#endif
    uint32_t y = (uint32_t)(lt.tm_year + 1900);
    uint32_t m = (uint32_t)(lt.tm_mon + 1);
    uint32_t d = (uint32_t)(lt.tm_mday);
    return (y << 16) | (m << 8) | d;
}
case 0x003F0204: { // MMIO_RTC_TIME: [27:24]=wday, [23:16]=hour, [15:8]=min, [7:0]=sec
    time_t now = time(NULL);
    struct tm lt;
#ifdef _WIN32
    localtime_s(&lt, &now);
#else
    localtime_r(&now, &lt);
#endif
    return (((uint32_t)lt.tm_wday & 7u) << 24)
         | (((uint32_t)lt.tm_hour & 0xFFu) << 16)
         | (((uint32_t)lt.tm_min  & 0xFFu) << 8)
         |  ((uint32_t)lt.tm_sec  & 0xFFu);
}
case 0x003F0208: { // MMIO_RTC_EPOCH: 32-bit UNIX timestamp seconds
    return (uint32_t)time(NULL);
}
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_001.z` (pre-compiled binary: `/home/test_hcr_001.rom`)
- Expected PASS output: `HCR-001 RTC HARDWARE TEST PASS!`
