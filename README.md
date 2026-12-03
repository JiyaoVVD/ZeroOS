# ZeroStack (ZS-32 v9.0) & ZeroOS 14.0 — ZLang 4.0 深度优化编译器（浮点字面量 + 4 行窥孔优化）+ 硬件基准跑分仪 + IEEE-754 FPU 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 硬件 IEEE-754 FPU + 4 通道复音音频 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v9.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 `FADD/FSUB/FMUL/FDIV/FSQRT/ITOF/FTOI/FLT` + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 硬件分页 MMU/W^X + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道复音合成器与示波器 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.0 深度优化编译器 `zsc3`（原生浮点字面量 `3.14f` + 4 行滑动窗口窥孔优化 + Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **机内硬件基准跑分 + 硬件 FPU 实时 3D 光线追踪/分形 + ZeroVNC 浏览器键鼠远程桌面 + POSIX 零拷贝共享内存 + LZ77 无损压缩 + 4 轨复音音频工作站 + 8 并发纯用户态 W^X 窗口** 的操作系统 **ZeroOS 14.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v9.0 双核 SMP + IEEE-754 FPU + 4 通道音频 + UDP/TCP 网卡 (纯 C + Win32)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.0 全链路支持 IEEE-754 FPU 与浮点字面量)
│   ├── compiler/           #   ZLang 4.0 深度优化编译器 zsc3.z (浮点字面量 + 4 行窥孔栈消除 + 常量折叠)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 14.0 SDK (sys/gfx/gfx3d/audio 4轨BGM/lz77/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 14.0 8 并发纯用户态类 UNIX 微内核 (~118 KB, 逆势缩减 3.3%)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8 窗口合成器 + [OS14] 13 应用菜单 + PMM/COW/SHM/UNIX/Pipe/VNC/Audio
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/光追/跑分/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程:
│   │                       #     zbench(硬件基准跑分仪 INT/FPU/PMM/LZ77), zray(硬件 FPU 3D 光追 + 分形缩放),
│   │                       #     zhttpd(ZeroVNC 浏览器实时键鼠远程桌面与编译中心), wshm(POSIX 零拷贝共享画布),
│   │                       #     zsynth(4 轨复音合成器工作站+实时示波器+.zmod), zfiles(图形文件管理器+.zspr预览),
│   │                       #     zscript(ZeroScript REPL + 画布), wpipe + exec_worker, wfork(硬件 COW fork),
│   │                       #     wvmm(PMM 1024 帧位图), wprocmon, wshell(|管道+LZ77 zip/unzip), wnet(双机 UDP),
│   │                       #     w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 4.0 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 14.0 共 29 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/FPU/ZLang 4.0/MMU/PMM/COW/SHM/LZ77/ZeroVNC/4ChAudio/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 14.0 桌面
```

## ZeroOS 14.0 核心里程碑

1. **ZLang 4.0 深度优化自托管编译器（[zsc3.z](toolchain/compiler/zsc3.z)）**
   - **原生 IEEE-754 单精度浮点字面量**：内置纯整数精确小数→IEEE-754 编码器 `dec_to_ieee754`，支持在表达式、`const`、全局变量与一元负号中直接书写 `3.141593f`、`-0.5f`、`0.001f`、`10000000.0f`（编译期比特精确编码，无需更改 Stage 0–3 纯整数自举链，继续通过 **Gen2 == Gen3 SHA-256 定点自举** 与 `zsasm2` 位级一致校验）。
   - **4 行滑动窗口窥孔优化器 + 编译期常量折叠**：新增 4 行 `PUSH R1 / <load> / <R1-only op> / POP R2 → MOV R2, R1 / ...` 融合（消除全局变量读取、数组索引移位、`itof`/`fsqrt` 等高频路径上的栈内存读写），以及一元负号/位取反、`ADDI`/`SHLI` 链式常量折叠与冗余解引用消除。
   - **实测全系统无损瘦身 3.3%–6.3%**：`zeroos.rom` 在新增功能下仍从 `121,985 B → 117,994 B (-3.3%)`，`vanguard.app` `54,072 B → 50,836 B (-6.0%)`，`zray.app` `21,515 B → 20,375 B (-5.3%)`，`star_vanguard.rom` `51,427 B → 48,171 B (-6.3%)`。
2. **机内硬件基准跑分套件（`ZBENCH [USR]` / `/bin/zbench.app`，[win_bench.z](apps/win_apps/win_bench.z)）**
   - 直接使用 ZLang 4.0 浮点字面量与 Core 1 精确硬件周期计数器（`SYS_SYS_STATS`），现场运行并实时绘制 4 项硬件基准与综合 `SCORE`：`INT ALU`（40K 整型运算）、`FPU 754`（15K 硬件 `FADD/FMUL/FSQRT`）、`MEM PMM`（128 KB 按需分页堆读写校验）、`LZ77 IO`（1 KB 压缩+CRC16 解压验证）。
3. **29/29 全代际端到端自动化验收全绿**
   - 覆盖 OS 14.0（ZLang 4.0 三代 SHA-256 定点 + 浮点字面量 + 318 次栈融合检验 + `zbench.app` 4/4 OK + `[OS14]` 13 应用启动菜单）及 OS 13.0 ~ 6.0 全部 8 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 14.0 桌面（点 [OS14] -> BENCH 4.0 跑分，或 FPU RAY3D 看 3D 光追！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 14.0 ~ 6.0 全套 29 项端到端自动化验收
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
- [ZS-32 v9.0 / ZeroOS 14.0 双核 SMP、IEEE-754 FPU、ZLang 4.0、ZeroVNC、POSIX SHM、LZ77 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
