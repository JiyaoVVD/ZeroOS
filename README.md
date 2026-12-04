# ZeroStack (ZS-32 v12.0) & ZeroOS 24.0 — `SYNAPSE` 3 核 FPU 神经网络引擎与 AI 实验室 + `STRATA` SQL 数据库 + `CHRONO` SHA-256/LZ77 版本控制全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码（100% 净室第一性原理独立实现，见 [工程与命名规范](docs/ENGINEERING.md)）的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 硬件调试单元（单步/断点陷阱）+ 640×400 双模式高清显示 + 硬件 2D Alpha 混合 Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v12.0：**4 个独立 CPU/MMU/中断/调试核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Alpha Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`**（960 KB 源码缓冲）与 **自托管链接器 `zld`**（512 KB 源码缓冲），最终构建出拥有 **`SYNAPSE` 3 核并行 IEEE-754 FPU 神经网络引擎与图形 AI 实验室（手写数字 `64-24-10` MLP + 2D 双螺旋 `2-12-8-2` 非线性决策边界 + `SYN1` 权重持久化）+ `STRATA` 原生嵌入式关系型 SQL 引擎与工作室 + `CHRONO` SHA-256/LZ77 内容寻址版本控制系统 + `ZeroDBG` 硬件调试器 + `ZeroAuth` 安全体系 + 多库 `.zso` + `ZeroWM 2.0`** 的完整操作系统 **ZeroOS 24.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v12.0 四核 SMP + 硬件单步/断点调试单元 + 640x400 + Alpha Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，960 KB 源码缓冲，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (512 KB 源码缓冲 + 4000 符号 + DCE + .zexe + 嵌入式符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 24.0 SDK (synapse_nn.z 3 核 FPU 神经网络 + strata_db.z SQL + chrono_vcs.z VCS + libzero_so.z + libgl_so.z + SYS_PTRACE)
├── kernel/                 # Layer 5: ZeroOS 24.0 四核对称 SMP 类 UNIX 微内核 (~210 KB, 68 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW/硬件调试陷阱恢复
│   └── zeroos.z            #   SYS_PTRACE 调试 + ZeroAuth SHA-256/rwx/毛玻璃锁屏 + 多库 .zso + ZeroWM 2.0 + [OS24] 22 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 AI/SQL/VCS/调试/3D/商店/浏览器/设置/多线程/IDE/光追/跑分/Web/音频生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     synapse(SYNAPSE 3 核 FPU 神经网络工作室: 8x8 手写数字识别/神经元拓扑/Softmax 柱图 + 2D 双螺旋/同心圆/XOR 非线性决策面 + SYN1 权重存取),
│   │                       #     strata(STRATA 关系型 SQL 数据库工作室: 实时 SQL 栏/数据表网格/聚合指标卡/一键查询与写入),
│   │                       #     zdbg(ZeroDBG: 实时冻结/硬件单步/硬件断点/寄存器变化高亮/53 指令反汇编/真 .zexe 符号调用栈/崩溃事后回溯),
│   │                       #     zgl3d(ZeroGL 3D: 双 .zso 共享库 + 3 核并行分块光栅化 + 32-bit Z-Buffer + 飞船/山脉地形 + Gouraud/纹理/线框),
│   │                       #     zstore(ZeroStore 联网软件商店), zbrowser(ZeroBrowser 2.0 图文/历史/滚动),
│   │                       #     wshell(支持 synapse/strata/chrono/write/whoami/id/su/chmod/stat/passwd/lock/sha256/bt/zso/Ctrl+C/zpkg/theme/zget/clip/zip/|管道),
│   │                       #     wprocmon(4 核实时负载柱状图 C0..C3 + 每进程/线程实时 Core ID),
│   │                       #     zray(3 核真并行 FPU 3D 光追 + 分形), zbench(ZLang 4.5 跑分仪 ~2933),
│   │                       #     zsettings(主题/壁纸/init.sh 设置中心), wthread(3+1 跨核并行多线程 + 互斥锁),
│   │                       #     zide(ZIDE 4.0), zhttpd(640x400 ZeroVNC + /api/sql 实时 SQL JSON 接口), wvmm, wshm, zsynth, zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/权限设定/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 24.0 共 19 套 59 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 工程与独立命名规范 (ENGINEERING.md) + 完整 ISA/SYNAPSE/STRATA/CHRONO/HW-DBG/ZeroAuth/多 .zso/ZeroFS 2.0 规范 (ISA_SPEC.md)
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 24.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 24.0 核心里程碑

1. **`SYNAPSE` — 原生 3 核 IEEE-754 FPU 神经网络引擎与图形 AI 实验室（[synapse_nn.z](sdk/synapse_nn.z)、[win_synapse.z](apps/win_apps/win_synapse.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - **纯 ZLang 硬件 FPU 深度学习引擎**：100% 第一性原理独立手写 `exp`（范围归约 + IEEE-754 指数位直接缩放）、`tanh`、`ln`、数值稳定 `Softmax`、交叉熵反向传播、动量 SGD 与零锁 **3 核数据并行梯度归约**（3 个线程分别在独立梯度缓冲 `SYN_G0..G2` 计算样本切片后汇合更新），并内置稀疏零跳过加速与二进制 `SYN1` 模型持久化格式（`/var/synapse/*.syn`）。
   - **图形化 `SYNAPSE [USR]` 工作室（`/bin/synapse.app`，`[OS24]` 第 22 项）**：
     - **模式 A（手写数字识别 `64 → 24 → 10`，1,810 参数）**：交互式 8×8 柔光手绘板 + `0..9` 快捷样本条 + `[+ADD]` 现场增量教学 + 实时神经元拓扑激活连线与 `H1[24]` 热力矩阵 + 10 类 Softmax 置信度柱图，实测 14 Epoch 即达 **100% 准确率 / Loss 0.219**；
     - **模式 B（2D 非线性决策边界实验室 `2 → 12 → 8 → 2`，158 参数）**：3 核并行实时渲染双螺旋 / 同心圆 / XOR 决策面热力图 + 鼠标左/右键加点 + 实时 Loss 收敛曲线，实测双螺旋 72 Epoch 达 **100% 准确率 / Loss 0.000**。
   - **Shell CLI 联动**：新增 `synapse train [ep]`、`synapse spiral [ep]`、`synapse test [0..9]`（10/10 基准测试）与 `synapse info` 命令，且支持一键 `[SAV]` / `[LOD]` 跨重启加载权重。
2. **59/59 全代际端到端自动化验收全绿**
   - 覆盖 OS 24.0（`SYNAPSE` 3 核手写数字训练与持久化推理、2D 双螺旋非线性决策边界收敛、Shell CLI 10/10 基准）及 OS 23.0 ~ 6.0 全部 18 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 24.0 4 核高清桌面（点 [OS24] -> SYNAPSE AI 体验 3 核神经网络实验室！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 24.0 ~ 6.0 全套 19 组 59 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os24.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os23.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os22.ps1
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
- [ZeroStack 工程规范与独立原创命名原则（净室第一性原理要求 + 新模块命名准则）](docs/ENGINEERING.md)
- [ZS-32 v12.0 / ZeroOS 24.0 完整规范（SYNAPSE AI、STRATA SQL、CHRONO VCS、硬件调试单元、SYS_PTRACE、ZeroAuth SHA-256、UNIX rwx、多 .zso、libgl、ZeroWM 2.0、四核 SMP 与 ZeroFS 2.0）](docs/ISA_SPEC.md)
