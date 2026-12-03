# ZeroStack (ZS-32 v6.0) & ZeroOS 8.0 — 硬件写时复制 `fork()`（Copy-on-Write）+ 按需分页 PMM + ZLang 3.5 优化编译器全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP 虚拟硬件**（ZS-32 v6.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 单级硬件分页 MMU + W^X 代码写保护 + Kernel/User 双特权级 + 虚拟网卡 MMIO + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（3 行滑动窗口窥孔优化 + 强度削弱 + `#define`/`#include` + `struct`/`switch`/函数指针，Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（调用图 DCE + `.zexe` 分节封装 + 符号表）**，最终构建出具备 **物理页引用计数 + 硬件写时复制 `fork()`（Copy-on-Write）+ 硬件按需分页（Demand Paging）+ 双核 SMP + ZeroNet 双机 UDP + Zero3D 定点 3D 引擎** 的微内核操作系统 **ZeroOS 8.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v6.0 双核 SMP + 虚拟网卡硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 8.0 SDK (sys/gfx/gfx3d/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 8.0 PMM + 按需分页 + COW fork() 微内核 (~94 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需缺页与 COW 缺页恢复 (ERET)
│   └── zeroos.z            #   1024 页帧 PMM + 引用计数 + COW fork() + 按需分页 + #include + ZNET
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D 原生应用生态
│   ├── win_apps/           #   全部桌面窗口均运行在 Core 1 PRIV_USER W^X + Demand Paging 沙箱:
│   │                       #     wfork(实时双窗口硬件 COW fork() PTE 演示), wvmm(PMM 1024 帧位图),
│   │                       #     wprocmon(双核+PMM+DP), wshell(pmm/netstat/ping/netput/build),
│   │                       #     wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D 射线投射 FPS 游戏
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/demo_inc.z + /src/inc_math.z 多文件 #include 示例等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ/MMU/SMP/NIC/ZLang 3.5/COW/PMM+DP/ZeroNet/Zero3D)
├── docs/                   # 完整 ISA/MMU/PMM/COW/Demand Paging/ZeroNet/.zexe/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 8.0 桌面
```

## ZeroOS 8.0 核心架构亮点

1. **硬件写时复制 `fork()`（Copy-on-Write）+ 物理页引用计数（`kernel/zeroos.z`）**
   - 为 1024 个物理页帧维护逐页引用计数（`pmm_refcnt[1024]`）并启用 PTE 软件位 `PTE_COW = 8`。
   - **`SYS_FORK (27)`**：零物理拷贝克隆父进程 1024 项硬件页表与精确 `ECALL` 寄存器现场（父进程返回 `child_pid`，子进程返回 `0`）：
     - 只读 `.text` W^X 页直接共享（`refcnt++`），永不拷贝；
     - 可写 `.data`/堆/栈页在父子双方同步降级为 `PTE_V | PTE_U | PTE_COW`（`PTE_W = 0`）并 `refcnt++`。
   - **硬件写保护透明分裂（`try_cow_fault_locked`）**：任一方写入 COW 页触发硬件写保护缺页（`cause = 3`）→ 若 `refcnt >= 2` 则分配新 4 KB 帧并拷贝、递减原页引用、恢复可写后 `ERET` 重执行原指令；若已是唯一持有者（`refcnt == 1`）则走零拷贝原地升级快路径！同时 `copy_to_user`（`mmu_xlat_cur_write`）在内核写入前同样自动触发 COW 分裂并拦截对只读 `.text` 的非法系统调用写入。
   - **可视化演示 `COW PARENT` / `COW CHILD`（[win_fork.z](apps/win_apps/win_fork.z)）**：实测 `os_fork()` 后父子进程 `VA 0x1E0000` 指向**完全相同的物理地址 `PA:409000 [COW]`**（`SH:19` = 16 数据页 + 3 只读代码页）；子进程写入 64 KB 后精确触发 `+16` 次硬件 COW 分裂并迁至新物理地址 `PA:45A000 [RW]`，父进程保持 `PA:409000` 与原始数据 `0XAA` 不变（`ISO:OK`）；两者退出后所有共享与分裂页帧 100% 回收（`SH:0` 零泄漏）。
2. **动态 1024 页帧 PMM + 硬件按需分页（Demand Paging）+ ZLang 3.5 窥孔优化器**
   - 启动仅映射 `.text`/`.data` 与 1 页初始栈，堆与下层栈均由硬件 MMU 按需缺页分配（开机节省 93% 物理内存）；ZLang 3.5 3 行滑动窗口窥孔优化器缩减全生态 `.text` 体积 **13%–18%** 并支持机内多文件 `#include` / `#define`。
3. **ZeroNet 双虚拟机 UDP + Zero3D 定点 3D 引擎 + 双核 SMP 全生态兼容**
   - OS 8.0 / OS 7.0 / OS 6.0 全部 10 项端到端自动化验收测试一次性通过。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 8.0 图形桌面（在 SHELL 中输入 kill 2 -> spawn fork -> 按 f 再按 w 体验实时 COW 分裂！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 8.0 / 7.0 / 6.0 全套自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v6.0 / ZeroOS 8.0 双核 SMP、PMM 引用计数、硬件 COW fork()、按需分页与 ZeroNet 完整规范](docs/ISA_SPEC.md)
