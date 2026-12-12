# ZeroOS 26.0 内核与底层子系统实现设计（Host Design Doc）

> 面向 ZeroStack 底层开发者的实现级设计文档（对应分支 `exp/isolated-bootstrap`，截至 **Release 46**）。  
> 用户侧操作与接口速查请参见虚拟机镜像内的 `/docs/SYSTEM_GUIDE.md`。

---

## 1. 微内核 ROM 布局与 `HELIOS` 模块化瘦身

- **硬上限**：`262,144 B`（256 KB，`.org 0x00000000`）。
- **当前体积（Release 46）**：`239,145 B`（`91.2%`，保留 `22,999 B / 22.5 KB` 余量）。
- **源码拆分（5 核心模块）**：
  - `kernel/k_mm.z`：物理页帧管理器（PMM 位图 `0x00500000`，`114,688 × 4 KB = 448 MB` 池 @ `0x04000000..0x1FFFFFFF`）、COW 引用计数（`0x00510000`）、ZEXE W^X 加载器、`ZSO 2.0` 共享物理页映射与 `AEGIS` 进程能力数组。
  - `kernel/k_sched.z`：16 核对称 SMP 轮转调度（`Core 0` 专职桌面合成与内核服务，`Core 1..15` 抢占式调度 16 个用户态进程）、进程回收与 Release 33 声明式 `/etc/apps/<alias>.desktop` 启动器（原 35 行硬编码应用表已归零）。
  - `kernel/k_auth_ecall.z`：硬件 `ECALL` 统一分发入口、`BRIDGE` VFS 拦截钩子、`AEGIS` 能力与沙箱钩子、`SENTINEL` 64 槽环形追踪缓冲、`NEXUS` 服务总线与 `SYS_WIN_BLIT` 步幅安全提交（上限 `851,968 B` / 832 KB）。
  - `kernel/k_syscall.z`：`fork` / `exec` / `waitpid` / `pipe` / `ZSO 2.0` / `init` / `signal`。
  - `kernel/k_desktop.z`：`AURA 5.0` 1280×720×32bpp 合成器、动态 `.desktop` `HORIZON` 启动器、全 8 向等比例缩放与边缘贴靠预览。
- **A/B 内核安全晋升**：`tools/isolated_bridge.ps1 swap-kernel` 在晋升前对候选 `/home/zeroos_next.rom` 执行 30 帧 headless 多核健康检查，通过后备份 `zeroos_good.rom` 并原子切换，失败自动回滚。

---

## 2. 地址空间与 `ZSO 2.0` 多共享库内存映射

每个用户态进程拥有独立的 4 KB 硬件页表（`PT_BASE = 0x00190000`，每槽 `4 KB`）：

| 虚拟地址区间 | 用途 | 权限 | 物理页策略 |
| :--- | :--- | :--- | :--- |
| `0x00080000..` | `.text`（ZEXE 代码段） | `PTE_V \| PTE_U`（RO W^X） | 加载时分配 |
| `data_va..` | `.data` / `.bss` | `PTE_V \| PTE_W \| PTE_U` | 加载时分配 |
| `0x001C0000..0x002BFFFF` | 用户堆与窗口离屏帧缓冲 | `RW User` | 硬件缺页按需分页（Demand Paging） |
| `0x002C0000` | `/lib/libui.zso`（Slot 0） | `RO User`（W^X） | 跨进程零拷贝共享物理帧 |
| `0x002D0000` | `/lib/libcore.zso`（Slot 1） | `RO User`（W^X） | 跨进程零拷贝共享物理帧 |
| `0x002E0000` | `/lib/libmath.zso`（Slot 2） | `RO User`（W^X） | 跨进程零拷贝共享物理帧 |
| `0x00300000..0x0033FFFF` | 用户栈（顶页 `0x0033F000` 预映射） | `RW User` | 向下按需分页增长 |

Ring3 CRT（`sdk/crt/app_crt0.s`）同时提供 `_F_simd_vdot4` 封装，直接暴露 `HCR-003` 128-bit SSE2 `VDOT4` 硬件指令给所有用户态应用。

---

## 3. 新增核心系统调用（Syscall 68 ~ 73）

| Syscall 号 | 名称 | 定义位置 | 核心实现机制 |
| :---: | :--- | :--- | :--- |
| `68` | `SYS_RTC` | `k_auth_ecall.z` | 读取 `HCR-001` MMIO 硬件日历/时钟/Epoch |
| `69` | `SYS_GLYPH` | `k_auth_ecall.z` | Spinlock 保护调用 `HCR-006` 抗锯齿矢量字体渲染至用户帧缓冲 |
| `70` | `SYS_IMGDEC` | `k_auth_ecall.z` | 调用 `HCR-007` GDI+ 硬件解码 PNG/JPEG |
| `71` | `SYS_GPU3D` | `k_auth_ecall.z` | 调用 `HCR-008` 批量 Gouraud 三角形光栅化 + 32-bit Z-Buffer |
| `72` | `SYS_NEXUS` | `k_auth_ecall.z` | 服务注册表、按名查询与 Pub/Sub 主题事件投递（配套 `/etc/mime.cfg`） |
| `73` | `SYS_AEGIS` | `k_auth_ecall.z` | 6 位能力掩码单向降权、不可逆 `/var/sandbox/` 路径围栏与拦截统计 |

---

## 4. `AEGIS` 能力安全与沙箱拦截

- **数据结构**：`proc_cap[17]`（6 位掩码：`R=1, W=2, N=4, X=8, A=16, M=32`，默认 `0x3F`，非 `CAP_ADMIN` 仅允许单向收紧）、`proc_jail[17]`（置 1 后不可逆，限定路径前缀 `/var/sandbox/`）与 `aegis_stats[4]`（总拦截次数、最近 PID、被拒 Syscall 号、原因码）。
- **拦截点**：植入 `SYS_FS_READ`、`SYS_FS_WRITE` 与 `SYS_NEXUS` 入口；越权或沙箱逃逸直接返回 `-13 (EACCES)`，不进入底层 I/O 路径。
- **`AEGIS 2.0` 可信启动与代码签名（Release 49，`apps/aegis/mod_trust.z`）**：建立信任根密钥环 `/etc/aegis.keys`、3 级 SHA-256 级联 PCR 度量链（`PCR0=Kernel`, `PCR1=ZSO 2.0`, `PCR2=Apps`，落盘 `/var/log/aegis_pcr.log`）以及 HMAC-SHA256 二进制验签门禁（`/etc/aegis.sigs`，1-bit 篡改拦截返回 `-14 ERR_BAD_SIG`）。

---

## 5. `BRIDGE` 统一内核 VFS 与 `SENTINEL` 追踪环

`BRIDGE` 零新增私有 syscall，直接在 `SYS_FS_READ` / `SYS_FS_WRITE` 入口按路径前缀透明路由：

```mermaid
flowchart LR
    APP["User App (os_fs_read / os_fs_write)"] --> ECALL["k_auth_ecall.z VFS Router"]
    ECALL -->|"/proc/*"| PROC["ProcFS 动态合成<br/>mounts, cpuinfo, meminfo, uptime, procs, modules, trace"]
    ECALL -->|"/tmp/*"| RAM["RamFS 零磁盘 I/O<br/>低内存 0x03900000 (8 x 4KB)"]
    ECALL -->|"/dev/*"| DEV["DevFS 设备节点<br/>null, zero, random(LCG熵), rtc"]
    ECALL -->|"其他路径"| ZFS["ZeroFS 2.5 持久化磁盘 (128 MB)"]
```

- **`SENTINEL` 追踪环（`/proc/trace`）**：在 `kernel_syscall()` 入口/出口读取硬件周期计数器 `MMIO_CYCLES_LO`，零侵入写入 64 槽环形缓冲（`pid, core, sys, cycles, rc`）、16 核计数 `tr_core_cnt[16]` 与 4 档延迟直方图 `tr_bkt[4]`（`<500c`, `500..2K`, `2K..8K`, `>8K`），由 `/proc/trace` 格式化输出。

---

## 6. `AURA 5.0` 桌面合成与窗口管理器设计

- **动态 `.desktop` 启动器**：`hor_scan_desktops()` 枚举 `/etc/apps/*.desktop`（最多 32 槽，缓存 `title/exec/alias/accent`），支持实时关键字过滤与 `3×4` 分页。
- **全 8 向等比例缩放**：`rmask` 4 位掩码（`1=R, 2=L, 4=B, 8=T`），左/顶边拖拽保持右/底边缘锚定；`win_apply_resize_locked()` 采用 720p `max_px = 212,000` 与**等比例面积钳制**（`nw = nw*31>>5; nh = nh*31>>5;`），根除宽高无法同时增大的问题。
- **边缘贴靠（Edge Snap）**：标题栏拖拽至左/右/顶边缘时渲染半透明青色预览框，释放即自动左半屏、右半屏或最大化贴靠。
- **硬件外设映射**：全部 8 项 HCR（`HCR-001` RTC ~ `HCR-008` GPU3D）MMIO 寄存器定义详见 [VM_MMIO_MAP.md](file:///D:/ZeroStack/docs/isolation/VM_MMIO_MAP.md)。


---

## 九、AURA 5.1 桌面基础设施（Release 71 · `242,594 B`，余量 `19.1 KB`）

- **统一 1024 B 系统剪贴板 `/dev/clip`**：`k_mm.z` `k_clip_buf` 扩容至 `1024 B`，并在 `k_auth_ecall.z` `vfs_read_hook` / `vfs_write_hook` 映射为 `/dev/clip`，与 `SYS_CLIP_SET`/`SYS_CLIP_GET` 共享同一内核缓冲区，实现 GUI 应用与 Shell 管道互通。
- **硬件滚轮事件转发与 `Ctrl+C` 路由**：`k_desktop.z` `sys_mouse_wheel()` 写入 `win_ev_wheel[12]`，`SYS_WIN_POLL` 打包至 `ev[2]` bit 8..15（读后自动清零，向后兼容 bit 0..5）；`Ctrl+C` 在 `wshell` 触发 `SIGINT`，在其余 GUI 应用中透传至键盘队列。
- **强类型 `ZLang 12.0` 输入 SDK（`sdk/os_api.z`）**：提供 `struct UiEvent`（`32 B`）、`ui_poll_event(struct UiEvent* ev)`（成功返回 `1`）与 `clip_set`/`clip_get`，已率先接入 `CODEX IDE 3.0`（`Ctrl+C` / `Ctrl+V` / 滚轮滚动）。


---

## 十、AURA 5.2 窗口焦点自愈与 Spotlight 2.0（Release 73 · `245,785 B`，余量 `16.0 KB`）

- **窗口焦点自动交接与任务栏切换**：`k_desktop.z` 新增 `focus_top_visible_win()`，在标题栏关闭、最小化、任务栏胶囊切换最小化/恢复、工作区切换（`WS 1`/`WS 2`）及合成器守卫中自动将键盘焦点移交给当前工作区最顶层可见窗口，杜绝焦点悬空。
- **`Ctrl+K` Spotlight 2.0**：保持默认 24 应用清爽 2 页浏览，输入搜索词时联合检索 6 个核心系统文档与源码（`[DOC]`/`[SRC]`），点击后自动将路径写入 `/tmp/open_file.txt` 与 `/dev/clip` 并拉起 `CODEX IDE 3.0`。


---

## 十一、内核 `ZLang 12.5` 优化重编与 `512 KB` 内存上限正式化（Release 78 · `242,685 B`）

- **真实物理边界正式化**：`k_mm.z` 正式声明 `KERNEL_CEILING = 0x00080000`（`512 KB` / `524,288 B`），`k_auth_ecall.z` `/proc/meminfo` 透出 `KernelCeiling: 512 KB (0x00080000)`，左侧 Dock 更新为 `Code IDE / ZLang 12.5`。
- **`ZLang 12.5` 实编体积缩减**：零功能削减下，内核 ROM 从 `248,633 B` 降至 **`242,685 B`**（**`-5,948 B / -2.39%`**，末地址 `0x0003B3FD < 0x00080000`，仅占 `512 KB` 上限 **`46.29%`**，剩余 **`275.0 KB`** 余量），通过 30 帧 `[A/B PASS]` 晋升；同步重编 `strata2.app`（`-3.98%`）与 `symphony.app`（`-3.95%`）。


---

## 十二、内核 `SIGSTOP`/`SIGCONT` 与 System Monitor 2.0（Release 82 · `243,869 B`）

- **内核挂起/恢复信号**：`k_auth_ecall.z` `SYS_KILL` / `SYS_KILL_SIG` 支持 `SIGSTOP (19)`（置 `PROC_STOPPED` 并摘除活跃核，SMP 调度器自动跳过）与 `SIGCONT (18)`（恢复 `PROC_READY`），严格保护 `PID 0 (desktop)` 与调用者自身；`sdk/os_api.z` 补充 `SIGCONT`/`SIGSTOP` 常量；内核由 `ZLang 13.0` 重编为 `243,869 B`（`46.51%` of `512 KB`），`[A/B PASS]`。
- **`System Monitor 2.0`（`apps/procmon/main.z` → `/bin/wprocmon.app`，`20,211 B`）**：实时每进程 `CPU%` 增量采样，支持点击/滚轮选中目标进程，底部提供 `PAUSE`、`RESUME`、`KILL`、`COPY` 交互控制栏。


---

## 十三、多主题持久化引擎 `/etc/aura.cfg` 与 Settings 2.0（Release 84 · `245,447 B`）

- **内核配置与热切**：`k_desktop.z` 新增 `aura_load_cfg()` 开机自动加载 `/etc/aura.cfg`（支持 `0: Cyber Neon`、`1: Emerald Matrix`、`2: Amber Retro`、`3: Frost Slate` 四套全局调色板与默认音频开关）；`k_auth_ecall.z` 扩展 `SYS_THEME_CFG (59)` 支持 `theme 0..3` 实时热切与 `op=3` 静音切换；内核由 `ZLang 13.0` 重编为 `245,447 B`（`46.82%` of `512 KB`），`[A/B PASS]`。
- **`Settings 2.0`（`apps/settings/main.z` → `/bin/zsettings.app`，`18,980 B`）**：基于 `ZLang 13.0` + `ui_poll_event(&uev)` + `libui.zso` + `SYS_GLYPH` 重写（较旧版净瘦身 `-6,355 B`），提供 2×2 带色板实时预览主题卡片、`SOUND: ON/OFF` 开关、`APPLY & SAVE` 持久化落盘与 `RESET`。


---

## 十四、AURA 5.3 原生机内截屏与键盘窗口平铺（Release 90 · `248,398 B`）

- **原生机内截屏 `aura_take_snapshot()`**：`k_desktop.z` 顶栏新增金色 `SNAP` 按钮（亦支持 `F12` / `Alt+S`），直接将 1280×720 实时后缓冲 `gfx_back` 下采样编码为标准 24-bit 无压缩 BMP（`320×180`，`172,854 B`，使用物理暂存区 `SPEC_KRAW = 0x03500000`），写入 ZeroFS `/home/shot.bmp`、复制路径至 `/dev/clip` 并弹出桌面通知与底栏 Toast。
- **键盘窗口平铺快捷键**：复用 `win_apply_resize_locked()`，支持 `Alt+Left`（左半屏）、`Alt+Right`（右半屏）、`Alt+Up`（最大化当前焦点窗口）；内核由 `ZLang 13.0` 重编为 `248,398 B`（`47.38%` of `512 KB`），通过 30 帧 `[A/B PASS]`。


---

## 十五、AURA 5.4 桌面右键快捷菜单与系统通知中心（Release 103 · `257,808 B`）

- **桌面右键菜单（`k_desktop.z` `draw_ctx_menu()`）**：桌面空白处右键呼出边界防裁剪毛玻璃菜单（`156×136`），支持 `New Terminal`、`Open Files`、`Take SNAP`、`Cycle Theme` 与 `Lock Screen` 5 项一键操作，左键外部点击或 `Esc` 关闭。
- **系统通知中心（`draw_notif_center()`）**：`aura_notify()` 自动记录最近 8 条系统通知并累计未读数，顶栏新增 `[N:<cnt>]` / `[LOG]` 徽章按钮一键展开/收起 `310×236` 历史通知抽屉（附 `CLEAR` 清空）。
- **编译与验证**：由 `ZLang 14.0` 编译为 `257,808 B`（占真实 `512 KB` 上限 `49.17%`，余量 `260.2 KB`），通过 30 帧 `[A/B PASS]`、`zverify_all.rom` `8/8 PASS` 与 720p `F: 0` 验真。
