# ZeroStack (ZS-32 v11.0) & ZeroOS 21.0 — 多动态库 `/lib/libgl.zso` 3D 光栅化引擎 + `ZeroWM 2.0` Alpha 透明合成桌面 + 零拷贝 `.zso` + POSIX 信号 + 四核 SMP 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 640×400 双模式高清显示 + 硬件 2D Alpha 混合 Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v11.0：**4 个独立 CPU/MMU/中断核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Alpha Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **多库零拷贝只读共享库（`/lib/libzero.zso` + `/lib/libgl.zso` FPU 3D Z-Buffer 光栅化引擎）+ 3 核并行 `ZeroGL 3D` + `ZeroWM 2.0`（真 Alpha 磨砂任务栏/菜单 + 窗口柔和投影 + `Alt+Tab` 视觉切换浮层 + 系统托盘）+ POSIX 信号/`Ctrl+C` + `ZeroStore` 软件商店 + `ZeroBrowser 2.0` + 四核对称 SMP + 3 核 FPU 光追 + `ZIDE 4.0` + `640×400` ZeroVNC** 的完整操作系统 **ZeroOS 21.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v11.0 四核 SMP 硬件虚拟机 (4 Cores + 640x400 + Alpha Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 21.0 SDK (多共享库 libzero_so.z + libgl_so.z 3D 引擎 + Alpha Blitter + POSIX 信号 + 4 核 SMP 遥测)
├── kernel/                 # Layer 5: ZeroOS 21.0 四核对称 SMP 类 UNIX 微内核 (~182 KB, 64 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW 缺页恢复
│   └── zeroos.z            #   多库 .zso 零拷贝加载器 + ZeroWM 2.0 Alpha 合成/投影/Alt+Tab/系统托盘 + POSIX 信号 + [OS21] 19 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/ZeroGL/商店/浏览器 2.0/设置/多线程/IDE/3 核光追/跑分/Web/音频生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     zgl3d(ZeroGL 3D: 双 .zso 共享库 + 3 核并行分块光栅化 + 32-bit Z-Buffer + 飞船/山脉地形 + Gouraud/纹理/线框),
│   │                       #     zstore(ZeroStore 联网软件商店), zbrowser(ZeroBrowser 2.0 图文/历史/滚动),
│   │                       #     wshell(支持双 .zso 检视/Ctrl+C SIGINT/spin/sig/zpkg/theme/zget/clip/zip/|管道),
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
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 21.0 共 16 套 50 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/多 .zso/libgl/ZeroWM 2.0/Alpha Blitter/POSIX 信号/4 核 SMP/ZLang 4.5/FPU/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 21.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 21.0 核心里程碑

1. **多动态共享库加载器 + `/lib/libgl.zso` 3D Z-Buffer 光栅化引擎（[gl_crt0.s](sdk/crt/gl_crt0.s)、[libgl_so.z](sdk/libgl_so.z)、[zeroos.z](kernel/zeroos.z)）**
   - 内核 `SYS_ZSO_MAP (63)` 升级为多库零拷贝加载器（支持最多 4 个 64 KB 共享库槽位，`0x002A0000` `/lib/libzero.zso` 与 `0x002B0000` `/lib/libgl.zso` 可在同一进程内同时以 W^X 只读页零拷贝共享映射并独立维护硬件 `pmm_refcnt`）。
   - `/lib/libgl.zso`（12.7 KB，10 槽 PLT）实现 100% 无状态可重入的 **IEEE-754 硬件 FPU 3D 管线**：4×4 矩阵乘法与旋转/透视投影、屏幕空间背面剔除、支持 SMP 分块裁剪的扫描线三角形光栅化器、真 **32-bit Z-Buffer 深度遮挡**，以及 **Gouraud 光滑着色 / 32×32 光照纹理映射 / 霓虹线框叠加**三种渲染模式。
2. **3 核并行 `ZeroGL 3D` 实机场景（[win_zgl3d.z](apps/win_apps/win_zgl3d.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - **`ZEROGL 3D [USR]`（`/bin/zgl3d.app`）**：同时映射 `/lib/libzero.zso`（渲染渐变 HUD 顶栏）与 `/lib/libgl.zso`（3 个共享页表线程在 Core 1/2/3 上并行执行同一组只读物理帧分块光栅化 3D 画面），支持 **星际巡洋舰 + 环绕卫星立方体（真 Z-Buffer 交叉遮挡 + 背面剔除）** 与 **7×7 过程山脉地形（72 三角形）** 一键切换、`[GRD]`/`[TEX]`/`[WIR]` 实时切换及鼠标拖拽旋转。
   - Shell `zso` 命令同步检视并调用两个共享库（`VA:2A0000` 与 `VA:2B0000`，`R:3` 跨进程零拷贝实证）。
3. **ZeroWM 2.0 现代 Alpha 透明桌面合成器（[zsvm.c](vm/zsvm.c)、[gfx.z](sdk/gfx.z)、[zeroos.z](kernel/zeroos.z)）**
   - **硬件 Alpha 混合 2D Blitter DMA（`MMIO_BLIT_CMD = 3`）**：为 640×400 桌面带来全速硬件 Alpha 混合——**半透明磨砂任务栏、左侧 Dock 与 `[OS21]` 19 项开始菜单**、**聚焦窗口双层柔和投影与标题栏高光/按钮悬停反馈**。
   - **`Alt+Tab`（或 `F6` / `Ctrl+Tab`）视觉窗口切换浮层**：居中毛玻璃卡片预览当前工作区所有窗口（PID/标题/高亮选中框），支持键盘循环与鼠标点击直达。
   - **实时系统托盘**：顶栏右侧集成 **4 核实时迷你 CPU 负载条（C0..C3）**、**可点击音频静音开关 `[SND]`/`[MUT]`**（实时控制内核 4 通道硬件音频）、**网络状态指示灯 `NET`** 与 **实时运行时间时钟 `MM:SS`**。
4. **50/50 全代际端到端自动化验收全绿**
   - 覆盖 OS 21.0（多 `.zso` + 3 核 `ZeroGL 3D` 飞船/纹理山脉、`ZeroWM 2.0` Alpha 合成/`Alt+Tab` 浮层/系统托盘静音与 4 核迷你柱状图）及 OS 20.0 ~ 6.0 全部 15 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 21.0 4 核高清桌面（点 [OS21] -> ZEROGL 3D，或按 Alt+Tab / F6 体验毛玻璃切换器与托盘静音！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 21.0 ~ 6.0 全套 16 组 50 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os21.ps1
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
- [ZS-32 v11.0 / ZeroOS 21.0 多共享库 .zso、libgl 3D 引擎、ZeroWM 2.0、Alpha Blitter DMA、POSIX 信号、四核对称 SMP、ZLang 4.5、640×400 高清显示、16MB RAM、IEEE-754 FPU 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
