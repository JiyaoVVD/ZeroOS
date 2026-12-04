# ZeroStack (ZS-32 v12.0) & ZeroOS 23.0 — `STRATA` 嵌入式关系型 SQL 数据库 + `CHRONO` SHA-256/LZ77 内容寻址版本控制系统 + `ZeroDBG` + `ZeroAuth` 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码（100% 净室第一性原理独立实现，见 [工程与命名规范](docs/ENGINEERING.md)）的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 硬件调试单元（单步/断点陷阱）+ 640×400 双模式高清显示 + 硬件 2D Alpha 混合 Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v12.0：**4 个独立 CPU/MMU/中断/调试核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Alpha Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`**（960 KB 源码缓冲）与 **自托管链接器 `zld`**（512 KB 源码缓冲），最终构建出拥有 **`STRATA` 原生嵌入式关系型 SQL 引擎与图形工作室（`/var/strata/*.sdb` + `GET /api/sql`）+ `CHRONO` SHA-256/LZ77 内容寻址版本控制系统（`/var/chrono/`，支持快照/行级 Diff/时光倒流）+ 硬件级实时符号调试器 `ZeroDBG` + `ZeroAuth` 多用户安全体系（FIPS 180-4 SHA-256 + UNIX `rwx` + 毛玻璃锁屏）+ 多库零拷贝共享库（`/lib/libzero.zso` + `/lib/libgl.zso` 3D 引擎）+ `ZeroWM 2.0`** 的完整操作系统 **ZeroOS 23.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v12.0 四核 SMP + 硬件单步/断点调试单元 + 640x400 + Alpha Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，960 KB 源码缓冲，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (512 KB 源码缓冲 + 4000 符号 + DCE + .zexe + 嵌入式符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 23.0 SDK (strata_db.z SQL 引擎 + chrono_vcs.z SHA-256/LZ77 VCS + libzero_so.z + libgl_so.z + ZeroFS rwx + SYS_PTRACE)
├── kernel/                 # Layer 5: ZeroOS 23.0 四核对称 SMP 类 UNIX 微内核 (~208 KB, 68 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW/硬件调试陷阱恢复
│   └── zeroos.z            #   SYS_PTRACE 调试 + ZeroAuth SHA-256/rwx/毛玻璃锁屏 + 多库 .zso + ZeroWM 2.0 + [OS23] 21 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 SQL/VCS/调试/3D/商店/浏览器/设置/多线程/IDE/光追/跑分/Web/音频生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     strata(STRATA 关系型 SQL 数据库工作室: 实时 SQL 栏/数据表网格/聚合指标卡/一键查询与写入),
│   │                       #     zdbg(ZeroDBG: 实时冻结/硬件单步/硬件断点/寄存器变化高亮/53 指令反汇编/真 .zexe 符号调用栈/崩溃事后回溯),
│   │                       #     zgl3d(ZeroGL 3D: 双 .zso 共享库 + 3 核并行分块光栅化 + 32-bit Z-Buffer + 飞船/山脉地形 + Gouraud/纹理/线框),
│   │                       #     zstore(ZeroStore 联网软件商店), zbrowser(ZeroBrowser 2.0 图文/历史/滚动),
│   │                       #     wshell(支持 strata/chrono/write/whoami/id/su/chmod/stat/passwd/lock/sha256/bt/zso/Ctrl+C/zpkg/theme/zget/clip/zip/|管道),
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
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 23.0 共 18 套 56 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 工程与独立命名规范 (ENGINEERING.md) + 完整 ISA/STRATA/CHRONO/HW-DBG/ZeroAuth/多 .zso/ZeroFS 2.0 规范 (ISA_SPEC.md)
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 23.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 23.0 核心里程碑

1. **`STRATA` — 原生嵌入式关系型 SQL 数据库引擎与图形工作室（[strata_db.z](sdk/strata_db.z)、[win_strata.z](apps/win_apps/win_strata.z)、[win_httpd.z](apps/win_apps/win_httpd.z)）**
   - **纯 ZLang SQL 引擎 + `SDB1` 二进制持久化格式（`/var/strata/<table>.sdb`）**：从词法/递归下降解析到存储引擎 100% 独立编写，支持 `INT`/`TEXT` 列类型、`CREATE TABLE`、`INSERT INTO`、`SELECT ... WHERE (=, !=, <, <=, >, >=) ORDER BY ... ASC|DESC LIMIT`、原生聚合函数 `COUNT(*)` / `SUM(col)` / `AVG(col)`、`UPDATE ... SET ... WHERE`、`DELETE FROM ... WHERE`、`TABLES`。
   - **图形化 `STRATA [USR]` 工作室（`/bin/strata.app`，`[OS23]` 第 21 项）**：支持键盘交互式实时 SQL 查询栏、彩色数据表网格渲染、聚合统计卡片（`CNT / SUM / AVG`）以及 `[ALL]` / `[TOP]` / `[AGG]` / `[+RW]` / `[RUN]` 快捷工具按钮；同时内置于 Shell `strata <SQL>` 与 Web 控制台 `GET /api/sql?q=...` 实时 JSON 端点。
2. **`CHRONO` — 原生 SHA-256 + LZ77 内容寻址版本控制系统（[chrono_vcs.z](sdk/chrono_vcs.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - **内容寻址对象仓库（`/var/chrono/`）**：直接复用 `/lib/libzero.zso` 的 `zso_sha256`（FIPS 180-4）与 `zso_lz77_compress` / `zso_lz77_decompress`，以内容 SHA-256 哈希去重压缩存储每一个文件快照（`o_<blob8>`）与不可变提交记录（`HEAD` + `log`）。
   - **完整命令行工作流**：Shell 原生支持 `chrono init`、`chrono add <path>`、`chrono snap <msg>`（兼容 `commit`）、`chrono log`、`chrono status`、`chrono diff`（红/绿行级差异对比）、`chrono rewind <hash>`（时光倒流 + 解压后 SHA-256 完整性实时校验，兼容 `checkout`），并附带 `write <path> <text>` 快捷写文件命令。
3. **工程与独立原创命名规范（[ENGINEERING.md](docs/ENGINEERING.md)）+ 56/56 全代际回归全绿**
   - 正式将「100% 净室第一性原理独立实现」与「独立意象命名原则（以 `STRATA`、`CHRONO` 等原创名称取代 `z*`/`Zero*` 机械前缀）」写入工程规范；OS 23.0 ~ 6.0 全部 18 套 56 项端到端自动化验收全绿。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 23.0 4 核高清桌面（点 [OS23] -> STRATA DB 体验 SQL 工作室，或在 Shell 输入 chrono/strata 命令！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 23.0 ~ 6.0 全套 18 组 56 项端到端自动化验收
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
- [ZS-32 v12.0 / ZeroOS 23.0 完整规范（STRATA SQL、CHRONO VCS、硬件调试单元、SYS_PTRACE、ZeroAuth SHA-256、UNIX rwx、多 .zso、libgl、ZeroWM 2.0、四核 SMP 与 ZeroFS 2.0）](docs/ISA_SPEC.md)
