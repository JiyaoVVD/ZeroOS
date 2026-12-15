# ZeroStack FPGA 上板前期准备指南（Release 144 `FPGA-READY`）

本文档记录将 **ZeroStack（ZS-32 + ZeroOS / AURA 7.1）** 移植到真实 FPGA 开发板前已落地的宿主机仿真工具链与内核裸机软件回退机制。

---

## 1. 宿主机 VM 裸机仿真与黄金轨迹工具（`vm/zsvm.c`）

### 1.1 `--fpga-mode`（纯裸机 FPGA 模拟模式）
禁用宿主机 C 侧的 4 项“魔法”图形协处理器能力寄存器（全部返回 `0`），模拟无外部 TrueType / PNG / 毛玻璃 / 3D 光栅化硬件的裸机 FPGA 环境：
- `MMIO_GFX2_CAPS` (`0x003F02B4`, HCR-005 毛玻璃) → `0`
- `MMIO_GLYPH_CAPS` (`0x003F02DC`, HCR-006 矢量字体) → `0`
- `MMIO_IMGDEC_CAPS` (`0x003F0304`, HCR-007 PNG/JPEG 解码) → `0`
- `MMIO_GPU3D_CAPS` (`0x003F0330`, HCR-008 3D Z-Buffer) → `0`

**用法示例**（720p 裸机桌面启动验证）：
```powershell
.\build\zsvm.exe --headless --hd --fpga-mode --max-frames 95 --dump-fb build\fpga_fb.bmp .\build\zeroos.rom --disk .\build\zeroos.img
```

### 1.2 `--trace-file <path>` & `--trace-max <N>`（Verilator 逐指令黄金轨迹比对）
自动关闭 JIT 并以确定性解释器运行，逐条指令导出标准文本轨迹（默认上限 `50,000` 条，传 `0` 不限），用于未来 Verilog/SystemVerilog CPU 在 Verilator 仿真中的逐周期 Lockstep Diff：
```powershell
.\build\zsvm.exe --headless --fpga-mode --trace-max 20000 --trace-file build\golden.trace .\build\fs_tool.rom --disk .\build\zeroos.img --in input.txt
```
**输出格式**：
```text
C0 PC=000000 INST=9FC01956 OP=27 W=1 RD=15 VAL=00000004 NEXT=006558
C0 PC=006558 INST=43B83FFC OP=10 W=1 RD=14 VAL=0037FFEC NEXT=00655C
```
字段含义：`C<core>` 核心号、`PC` 当前指令地址、`INST` 32-bit 机器码、`OP` 操作码、`W` 是否写回寄存器、`RD` 目标寄存器、`VAL` 写回后的寄存器值、`NEXT` 下一条指令地址。

---

## 2. 内核 HCR 协处理器裸机回退矩阵（`AURA 7.1`）

| HCR 编号 | 功能 | 宿主机 VM 模式 | `--fpga-mode` / 真实 FPGA 策略 |
| :--- | :--- | :--- | :--- |
| **HCR-001** | 硬件 RTC 墙钟 | 宿主机系统时间 | 极易硬件化（RTC 计数器寄存器）或默认静态起始时间 |
| **HCR-002** | WinHTTP TLS | Windows WinHTTP | 纯 FPGA 离线运行，或由 Zynq PS / ESP32 串口代理 |
| **HCR-004** | FM/DSP 音频 | Windows waveOut | 可裁剪静音，或用轻量化 PWM / I2S 音频发生器 |
| **HCR-005** | GFX2 毛玻璃 | 宿主机模糊算法 | **已实现纯软件回退**：`aura_frosted_glass()` 自动降级为半透明纯色面板 |
| **HCR-006** | GLYPH 矢量字体 | 宿主机 TrueType | **已实现纯软件回退**：`k_auth_ecall.z` `k_sw_glyph_draw()` + `k_desktop.z` `aura_glyph_draw()` 自动切至内核内置 `font8x8` 点阵字库（支持大时钟 4× 缩放与 `AURA 6.6` 物理双缓冲 `BACK` 零闪烁绘制），全部 45 款 `LOOM UI` 应用零修改直接可读 |
| **HCR-007** | PNG/JPEG 解码 | 宿主机 stb_image | 应用层 24-bit BMP 走纯 ZLang `sdk/img_codec2.z` 无依赖 |
| **HCR-008** | GPU3D Z-Buffer | 宿主机软光栅 | 非必选；3D 应用可降级线框或由纯 ZLang 软光栅渲染 |

---

## 3. 未来真实上板 4 阶段爬坡路线
1. **M1（Verilator 仿真对齐）**：编写单核 ZS-32 5 级流水线 + 单级 4 KB 页表 MMU，使用 `--trace-file` 黄金轨迹逐指令比对跑通全套指令与编译器自举测试。
2. **M2（串口上板）**：Artix-7 XC7A100T / Zynq-7020 上电通过 4 KB BRAM BootROM 从 SD 卡加载 `zeroos.rom` 至 DDR3，串口跑通 `POLARIS Shell` 与 `ZLang` 自编译。
3. **M3（点亮 720p HDMI 桌面）**：接入 DDR3 MIG + HDMI 720p60 扫描 DMA + PS/2 或 USB HID 键鼠，以 `--fpga-mode` 纯软件字库点亮 `AURA 7.1` 桌面与 45 款应用。
4. **M4（硬件加速与多核进阶）**：按需补齐 AXI 2D Blitter DMA、IEEE-754 FPU IP 与 2–4 核 SMP。
