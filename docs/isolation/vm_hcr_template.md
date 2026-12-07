# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-001
- **Title**: <Short name, e.g., Hardware RTC Clock / ZeroDNS Resolver / Async HTTPS>
- **Category**: [ ] New ISA Opcode  |  [ ] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
<Explain clearly why ZeroOS kernel/compiler/app code cannot implement this without VM support.>

## 2. Proposed Hardware Interface
- **MMIO Registers** (choose free range >= `0x003F0200`) or **ISA Opcode** (>= `0x35`):
  - `0x003F02xx` (`MMIO_...`): R/W — <exact bit layout & semantics>
- **Thread-Safety / Async Behavior**:
  - <Does this block Core 0? Should it run on a background worker thread?>

## 3. Host C Implementation Contract (`vm/zsvm.c`)
```c
// Concise C implementation sketch for the Host VM Engineer
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_001.z`
- Expected PASS output: `<exact string>`
