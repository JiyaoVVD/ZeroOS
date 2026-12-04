# ZeroStack (ZS-32 v11.0) & ZeroOS 20.0 — 零拷贝共享库 `.zso` + POSIX 信号/`Ctrl+C` + `ZeroStore` 软件商店 + `ZeroBrowser 2.0` + 四核 SMP + ZLang 4.5 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v11.0：**4 个独立 CPU/MMU/中断核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **系统级零拷贝只读共享库 `/lib/libzero.zso` + POSIX 信号与 `Ctrl+C` 中断 + `ZeroStore`/`zpkg` 联网软件商店 + `ZeroBrowser 2.0`（图文 `<img>`/历史栈/滚动）+ 四核对称 SMP 调度 + 3 核并行 FPU 3D 光追 + 4 核 `PROCMON` + 实时主题/壁纸与 `/home/init.sh` 自启 + 共享页表多线程/互斥锁 + `ZIDE 4.0` + `640×400` ZeroVNC** 的完整操作系统 **ZeroOS 20.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v11.0 四核 SMP 硬件虚拟机 (4 Cores + 640x400 + Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 20.0 SDK (共享库 libzero_so.z + PLT 跳板 + POSIX 信号 + 4 核 SMP 遥测 + 双分辨率 gfx + TCP Client)
├── kernel/                 # Layer 5: ZeroOS 20.0 四核对称 SMP 类 UNIX 微内核 (~171 KB, 64 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW 缺页恢复
│   └── zeroos.z            #   全局对称 SMP + /lib/libzero.zso 零拷贝映射 + POSIX 信号/Ctrl+C + 3 主题/init.sh + [OS20] 18 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/商店/浏览器 2.0/设置/多线程/IDE/3 核光追/跑分/Web/音频/共享内存生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     zstore(ZeroStore 联网软件商店: TCP 拉取清单 -> ZLang 4.5 机内编译安装 -> 一键运行/卸载 + .zso 渲染),
│   │                       #     zbrowser(ZeroBrowser 2.0: 历史前进/后退 + 滚动条 + 经 .zso 实时渲染内联 <img src=".zspr">),
│   │                       #     wshell(支持 Ctrl+C SIGINT/spin/sig/zso/zpkg/theme/zget/clip/zip/|管道),
│   │                       #     wprocmon(4 核实时负载柱状图 C0..C3 + 每进程/线程实时 Core ID),
│   │                       #     zray(3 核真并行 FPU 3D 光追 + 分形), zbench(ZLang 4.5 跑分仪 ~2933),
│   │                       #     zsettings(主题/壁纸/init.sh 设置中心), wthread(3+1 跨核并行多线程 + 互斥锁),
│   │                       #     zide(ZIDE 4.0), zhttpd(640x400 ZeroVNC), wvmm, wshm, zsynth, zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 20.0 共 15 套 47 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/.zso/POSIX 信号/4 核 SMP/ZLang 4.5/Blitter/640x400/16MB/FPU/TCP Client/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 20.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 20.0 核心里程碑

1. **系统级零拷贝只读共享库 `/lib/libzero.zso`（[zso_crt0.s](sdk/crt/zso_crt0.s)、[libzero_so.z](sdk/libzero_so.z)、[zeroos.z](kernel/zeroos.z)）**
   - 编译为独立 5.4 KB 共享二进制（位于 ZeroFS `/lib/libzero.zso`），带 `ZSO\x01` 头与 8 项 4 字节 PLT 跳板表（`zso_version`、`zso_crc16`、`zso_fnv1a`、`zso_lz77_compress/decompress`、`zso_lerp_rgb`、`zso_draw_grad_rect`、`zso_draw_zspr`），100% 无状态可重入。
   - 内核 `SYS_ZSO_MAP (63)` 惰性加载一次进 PMM 物理帧，并将**完全相同的物理帧以 W^X 只读页（`PTE_V | PTE_U`）零拷贝映射**到所有调用进程的 `0x002A0000` 地址空间，自动维护硬件引用计数（Shell `zso` 命令可实时查验 VA/PA/RefCount 与 PLT CRC-16）。
2. **真 POSIX 信号机制与 `Ctrl+C` 中断（[zeroos.z](kernel/zeroos.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - 内核新增 `SYS_SIGNAL (61)` 与 `SYS_KILL_SIG (62)`（支持 `SIGINT=2`、`SIGKILL=9`、`SIGUSR1=10`、`SIGTERM=15` 及 `SIG_DFL/SIG_IGN/SIG_CATCH`），Core 0 键盘环实时拦截 `Ctrl+C`（`0x03`）向焦点窗口投递 `SIGINT`。
   - `SHELL [USR]` 注册 `SIGINT`/`SIGUSR1` 捕获，支持 `spin` 阻塞循环被真实 `Ctrl+C` 即时打断（输出 `^C SIGINT CAUGHT!`）以及 `sig <pid> <num>` 向任意进程发送 POSIX 信号。
3. **`ZeroStore` 联网软件商店（`STORE [USR]` + Shell `zpkg`）与 `ZeroBrowser 2.0`（[win_store.z](apps/win_apps/win_store.z)、[win_browser.z](apps/win_apps/win_browser.z)）**
   - **`STORE [USR]`（`/bin/zstore.app`）**：从 `[OS20]` 菜单打开，动态映射 `/lib/libzero.zso` 绘制渐变顶栏与图标；经真实 TCP Client `[SYNC]` 同步在线包列表，一键 `[INST]` 下载 `.z` 源码并用 ZLang 4.5 机内编译安装到 `/bin/`，一键 `[RUN]` 在 4 核桌面上直接启动或 `[DEL]` 卸载。
   - **`ZeroBrowser 2.0`**：新增 8 级访问历史栈（`[<]` 后退 / `[>]` 前进）、右侧带比例滑块的页面滚动条 + 方向键滚屏，以及通过 `/lib/libzero.zso` 实时渲染网页内联 **`<img src="...zspr">`** 像素图，实现真正的图文混排浏览！
4. **47/47 全代际端到端自动化验收全绿**
   - 覆盖 OS 20.0（`.zso` 零拷贝共享库 + `Ctrl+C` `SIGINT`/`SIGKILL`、`ZeroStore` TCP 拉包机内编译运行、`ZeroBrowser 2.0` 图文 `<img>` + 历史栈 + 滚动条）及 OS 19.0 ~ 6.0 全部 14 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 20.0 4 核高清桌面（点 [OS20] -> STORE PKG，或 +BRW/+SHL 体验 zso/spin+Ctrl+C！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 20.0 ~ 6.0 全套 15 组 47 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os20.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os19.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os18.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os17.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os16.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os15.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os14.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os13.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os12.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os11.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os10.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v11.0 / ZeroOS 20.0 共享库 .zso、POSIX 信号、四核对称 SMP、ZLang 4.5、主题壁纸、640×400 高清显示、Blitter DMA、TCP Client、16MB RAM、IEEE-754 FPU 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
