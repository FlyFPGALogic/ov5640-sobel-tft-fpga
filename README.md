# OV5640 实时滤镜相机 · Cyclone IV + TFT

在**野火征途 Pro** 上，用 OV5640 采集图像，经 SDRAM 缓存后，在 **480 × 272 RGB565 TFT** 上实时显示。四个实体按键可以切换六种画面、调整边缘灵敏度，或把同一帧分成原图和特效两半。采集、计算与显示都在 FPGA 上完成，运行时无需电脑推流或 TF 卡。

[下载已上板的 SOF](https://raw.githubusercontent.com/FlyFPGALogic/ov5640-sobel-tft-fpga/main/quartus_prj/output_files/sobel.sof) · [完整工程 ZIP](https://github.com/FlyFPGALogic/ov5640-sobel-tft-fpga/archive/refs/heads/main.zip) · [Quartus 工程入口](quartus_prj/sobel.qpf) · [滤镜源码](rtl/fx_pipeline.v) · [实板下载记录](doc/program.log)

![同一帧的六种仿真结果，依次为原图与 Sobel、赛博霓虹与伪热成像、素描与彩漫](doc/modes.png)

图中的六幅画面来自 **Questa 仿真输出**。测试图取自一张开发板照片，屏幕里的数字 7 和取景框都在输入照片中。左上角的模式标签由本工程生成，实机切换约 1.2 秒后自动隐藏。

## 快速上板

**只想看效果**，使用上面的 SOF 即可。**准备修改电路**，请下载完整工程，保留 `rtl/` 和 `quartus_prj/` 的相对位置。

| 硬件 | 本工程使用的配置 |
|---|---|
| 开发板 | 野火征途 Pro，Cyclone IV E `EP4CE10F17C8`，板载 50 MHz 晶振和 16 位 SDRAM |
| 摄像头 | OV5640 并口 DVP 模块，8 位数据总线，SCCB 配置，RGB565 输出 |
| 屏幕 | 4.3 英寸 480 × 272 并行 RGB565 TFT，横屏、DE 模式 |
| 下载工具 | USB-Blaster、对应驱动、Quartus Programmer |

1. **断电接线。** 将 OV5640 接到开发板的摄像头接口，TFT 接到对应的液晶接口。检查排线触点方向和插座锁扣，接好 USB-Blaster 与 JTAG 接口再供电。
2. **识别器件。** 在 Quartus Programmer 中打开 **Hardware Setup**，选择 USB-Blaster，模式选 **JTAG**，点击 **Auto Detect**。检查板上芯片丝印。若共享 ID 对应多个候选型号，按这块板的实际型号选择 EP4CE10。
3. **加载程序。** 给目标器件关联 [sobel.sof](quartus_prj/output_files/sobel.sof)，勾选 **Program/Configure**，点击 **Start**。进度到 100% 后等待相机初始化。SOF 写入 FPGA 的易失配置存储器，断电后失效，原有配置 Flash 保持不变。
4. **检查画面。** 上电默认显示彩色原图。在镜头前移动手指，按一次 **KEY1** 应看到黑底白边，再按一次应看到流动的青紫色轮廓。按 **KEY4** 后，让手指横跨中线，观察轮廓位置是否连续。

> 预编译文件针对上表硬件。800 × 480 面板、MIPI 摄像头和其他板型需要单独适配。移植时先核对器件、接口、电压和 [引脚约束](quartus_prj/sobel.qsf)。

## 按键与模式

| 按键 | FPGA 引脚 | 功能 |
|---|---|---|
| KEY1 | M2 | 下一个模式，彩漫后回到原图 |
| KEY2 | M1 | 上一个模式，在原图下按一次直达彩漫 |
| KEY3 | E15 | 灵敏度按中 → 高 → 低 → 中循环，只影响 SOBEL、CYBER、COMIC |
| KEY4 | E16 | 全屏与左右对照切换。RAW 下保留分屏选择，进入特效后显示分隔线 |
| RESET | M15 | 重新初始化，恢复原图、中档灵敏度、全屏 |

左上角标签中的竖条越多，越容易检测到细节。方框右半填色表示已选分屏。每个按键都低电平有效，长按只触发一次，松开后可再次触发。

| KEY1 顺序 | 模式 | 处理方式与观察要点 |
|---|---|---|
| 0 | RAW · 原图 | 保留输入 RGB565。先用它检查焦距、曝光和色彩 |
| 1 | SOBEL · 黑白边缘 | 梯度达到阈值时显示白色。拍摄纸面文字时可试高档，暗部噪点多时降一档 |
| 2 | CYBER · 赛博霓虹 | 强边缘显示流动的青色和品红色，弱边缘产生光晕，紫色背景每四行压暗一行 |
| 3 | HEAT · 伪热成像 | 按可见光亮度映射蓝紫、橙黄和亮白，仅用于视觉效果，不能测温 |
| 4 | INK · 素描 | 亮度决定纸面明暗，梯度越大笔触越深 |
| 5 | COMIC · 彩漫 | RGB 每通道量化为八级，再用深蓝色描边 |

![KEY4 对照仿真，左侧为原图，右侧为高灵敏度 Sobel](doc/split.png)

**分屏保留原有视野。** 横坐标 0～238 显示原图，239 和 240 分别画白线、黑线，241～479 显示相同坐标的处理结果。两侧共享一幅图，场景不缩放、不重复。

## 从镜头到屏幕

```mermaid
flowchart TD
    CFG["SCCB 寄存器配置"] --> CAM["OV5640 · 8 位 DVP"]
    CAM --> PACK["PCLK 域 · 两个字节拼成 RGB565"]
    PACK --> WR["双时钟写 FIFO"]
    WR --> RAM["100 MHz · SDRAM 乒乓帧缓存"]
    RAM --> RD["双时钟读 FIFO"]
    RD --> WIN["9 MHz · 三行缓存和 3×3 窗口"]
    WIN --> RAW["中心像素 RGB565"]
    WIN --> GRAD["灰度和 Sobel 梯度"]
    RAW --> FX["滤镜选择与分屏"]
    GRAD --> FX
    KEY["四键同步、消抖、帧边界更新"] --> FX
    FX --> LCD["状态标签和 DE 对齐 · 480×272 TFT"]
```

### 采集与跨时钟缓存

- [摄像头配置](rtl/ov5640/ov5640_cfg.v) 共写入 251 组寄存器。SCCB 的 7 位地址为 `0x3C`，写地址字节为 `0x78`。`0x3808` 至 `0x380B` 依次写入 `01 E0 01 10`，对应宽 480、高 272。
- [摄像头顶层](rtl/ov5640/ov5640_top.v) 在配置完成且 SDRAM 初始化成功后，向 PCLK 域同步释放采集逻辑的复位。[采集模块](rtl/ov5640/ov5640_data.v) 在 HREF 有效期间先收高字节，再收低字节，完成一个 16 位像素后写入 FIFO。
- 每帧 `480 × 272 = 130,560` 个 16 位字，合 255 KiB。[SDRAM 控制逻辑](rtl/sdram/fifo_ctrl.v) 按 512 字突发传输，每帧读、写各 255 个突发。两个方向分别使用 1,024 × 16 位的双时钟 FIFO。
- [TFT 控制器](rtl/tft_ctrl.v) 提前一个像素时钟发出读请求，与 [FIFO](quartus_prj/ip_core/fifo_data/fifo_data.v) 的 `lpm_showahead = "OFF"` 配套。滤镜位于显示读出端，切换模式无需改写相机寄存器或帧缓存。

### Sobel 与像素对齐

[fx_pipeline.v](rtl/fx_pipeline.v) 把 RGB565 的每个通道按高位复制扩展到 8 位。先计算亮度，再用两个 3 × 3 核取得水平和垂直梯度。

```text
Y = (2R + 5G + B) >> 3

        -1   0  +1              -1  -2  -1
Gx =    -2   0  +2       Gy =    0   0   0
        -1   0  +1              +1  +2  +1

M = abs(Gx) + abs(Gy)
```

低、中、高灵敏度分别对应 `M ≥ 192`、`M ≥ 112`、`M ≥ 64`。CYBER 还用半阈值选出光晕区域。梯度计算只用加减、移位和比较，保留 11 位强度，最外一圈像素的梯度强制为零。

三块 480 × 16 位行缓存轮换使用，一块写当前行，两块读前两行。窗口中心的彩色像素和梯度一起进入滤镜。行末与帧末借消隐区送入额外一列、一行，补齐最后一列和最后一行的结果，不额外读取 FIFO。从输入中心像素到对应的 TFT 输出延迟**一行加四拍**，约 58.9 µs。这段延迟不含相机曝光、采集和 SDRAM 帧缓存等待。

[按键控制](rtl/fx_controls.v) 对每个按键做两级同步，按下和释放均需稳定 180,000 拍，约 20 ms。新模式、灵敏度和分屏状态在下一帧起点一起生效，避免半帧切换。[标签模块](rtl/fx_badge.v) 在滤镜之后叠加 72 帧提示，文字不会被 Sobel 再次描边。

### 时钟与接口

| 信号 | 频率或引脚 | 说明 |
|---|---|---|
| `sys_clk` | 50 MHz，E1 | [PLL](quartus_prj/ip_core/clk_gen/clk_gen.v) 输入 |
| `clk_100m`、`sdram_clk` | 100 MHz，外部时钟 R4 | SDRAM 控制器和外部 SDRAM。外部时钟相移 −2,083 ps |
| `ov5640_pclk`、`ov5640_href`、`ov5640_vsync` | M16、J13、C16 | PCLK 来自摄像头，与系统时钟异步 |
| `sccb_scl`、`sccb_sda` | P15、N14 | 配置时钟逻辑接 9 MHz，经 50 分频和四相控制后，SCL 约 45 kHz |
| `tft_clk`、`tft_de`、`tft_bl` | L2、K1、L3 | 9 MHz 像素时钟、数据有效和背光。HS、VS 固定为高 |

[TFT 时序](rtl/tft_ctrl.v) 中的 `H_TOTAL = 525`、`V_TOTAL = 286` 是计数终值。计数从零开始且包含终值，所以实际每行 526 个时钟，每帧 287 行，刷新率约为 `9,000,000 / (526 × 287) = 59.62 Hz`。该数值描述面板扫描，摄像头的实际出帧率取决于传感器配置和曝光。

## 获取源码与编译

推荐使用 **Quartus Prime Lite 25.1**，安装 Cyclone IV E 器件支持。仓库已包含 PLL、FIFO 的 QIP 和 Verilog 文件，无需复制其他实验目录。下面的命令均适用于 Windows PowerShell，按本机安装位置修改工具路径。

```powershell
git clone https://github.com/FlyFPGALogic/ov5640-sobel-tft-fpga.git
Set-Location ov5640-sobel-tft-fpga
```

在 Quartus 中打开 [quartus_prj/sobel.qpf](quartus_prj/sobel.qpf)，确认顶层为 [ov5640_tft_480x272](rtl/ov5640_tft_480x272.v)，选择 **Processing → Start Compilation**。也可在工程根目录运行以下命令。

```powershell
Push-Location quartus_prj
try {
    & 'D:\quartus\quartus\bin64\quartus_sh.exe' --flow compile sobel
    if ($LASTEXITCODE) { throw 'Quartus compilation failed' }
} finally {
    Pop-Location
}
```

编译会更新 `quartus_prj/output_files/` 下的 SOF 和报告。若要保留实板验证版本，先把原 SOF 另存一份。仓库中预编译文件的 SHA-256 为 `4A6D9879E51B84761875A8DB55FC5207BE793CEC5ED55A6916F194A05C038982`，可用 `Get-FileHash .\quartus_prj\output_files\sobel.sof` 检查下载文件。重新编译后的文件哈希可能不同。

### 资源与时序

Quartus Prime Lite 25.1 编译结果为 0 错误、0 严重警告、25 条普通警告。具体数据见 [Fitter 资源摘要](quartus_prj/output_files/sobel.fit.summary) 和 [TimeQuest 时序摘要](quartus_prj/output_files/sobel.sta.summary)。

| 资源 | 已用 / 可用 | 占比 |
|---|---:|---:|
| 逻辑单元 LE | 2,335 / 10,320 | 23% |
| 片上存储位 | 55,856 / 423,936 | 13% |
| M9K | 8 / 46 | 17% |
| 9 位硬件乘法单元 | 0 / 46 | 0% |
| PLL | 1 / 2 | 50% |
| 引脚 | 81 / 180 | 45% |

在当前 [SDC 约束](quartus_prj/sobel.sdc) 下，最小建立裕量为 **+4.177 ns**，最小保持裕量为 **+0.149 ns**。PCLK 以 10 ns 周期进行分析，100 MHz 是约束假设。外部 I/O 延迟尚未按实板建模。TFT 时钟使用非专用输出路径，QSF 沿用原工程默认的 2.5 V I/O 设置，换板前需核对各 Bank 的 VCCIO。Quartus 还提示行 RAM 同址读写结果未定义，设计中每块行 RAM 的读、写使能互斥。

## 重现仿真与预览

验证环境为 Questa Altera Starter FPGA Edition 2025.2、Python 3.12、NumPy 2.3.5 和 Pillow 13.0.0。运行仿真需要可用的 Questa 环境。Python 仅用于整帧比对和导出 PNG。以下命令从工程根目录执行。

```powershell
python -m pip install -r .\sim\requirements.txt
.\sim\run.ps1 -Questa 'D:\quartus\questa_fse\win64'
python .\sim\check.py
```

[run.ps1](sim/run.ps1) 先编译 RTL 和三个测试平台，把日志与 `frame0.hex` 至 `frame20.hex` 写入 `.cache/`。[check.py](sim/check.py) 用独立的 NumPy 卷积模型核对输出，并更新 [六模式图](doc/modes.png) 和 [分屏图](doc/split.png)。显示仿真使用随仓库附带的 [RGB565 输入](sim/board.hex)，无需下载数据集或连接开发板即可运行。

| 验证项目 | 检查范围 |
|---|---|
| [tb_camera.sv](sim/tb_camera.sv) | 模拟传感器应答，按线序解码 251 次 SCCB 写入并与配置表比对，检查 DVP 红、绿像素字节拼接 |
| [tb_controls.sv](sim/tb_controls.sv) | 使用默认的 20 ms 消抖和 72 帧提示参数，检查短脉冲、长按、松手抖动、帧边界更新及提示超时 |
| [tb_tft.sv](sim/tb_tft.sv) | 用注册输出 FIFO 模型提供一帧图像，连续运行 21 帧，核对每拍读请求、DE、消隐和原图。为加快切换测试，消抖缩为 8 拍，提示缩为 1 帧 |
| [check.py](sim/check.py) | 六种模式、三档阈值、分屏与首尾循环。无标签帧逐像素比对，有标签帧单独抽查标签，其余区域逐像素比对 |

全部通过后，最后一条命令将输出 `PASS 21 frames, six modes, three thresholds, split and wraparound`。

**实板记录**　通过 USB-Blaster 将本仓库的 SOF 临时加载到 EP4CE10F17，Quartus 报告配置成功，校验和 `0x001D984E`。实机确认了实时取景和 KEY1 切换原图、Sobel、赛博霓虹。其余按键组合的验证依据为仿真。测试平台未模拟真实 SDRAM 芯片、排线信号质量或镜头曝光。

## 调整与排查

| 想调整的内容 | 修改位置 |
|---|---|
| 边缘粗细与噪点 | 先试 KEY3。需要更多控制时，修改 [fx_pipeline.v](rtl/fx_pipeline.v) 的 `threshold`，阈值越低，保留的边缘越多 |
| 霓虹色彩与流动速度 | [fx_pipeline.v](rtl/fx_pipeline.v) 的 `sweep`、`hue`、`neon` 和 `glow` 决定颜色，[fx_controls.v](rtl/fx_controls.v) 的 `phase` 每帧递增 |
| 按键响应和标签时长 | [tft_ctrl.v](rtl/tft_ctrl.v) 的 `FILTER_CYCLES` 和 `BADGE_FRAMES` 分别以像素时钟和帧为单位 |
| 换分辨率 | 同步修改相机输出、SDRAM 帧长与突发边界、面板扫描时序、行缓存深度、坐标位宽和测试向量。仅改顶层宽高会导致错位 |

更改滤镜公式或阈值后，同步调整 `sim/check.py` 的参考值，再重新仿真与编译。

| 现象 | 建议检查 |
|---|---|
| Programmer 找不到 USB-Blaster 或提示 Server error | 退出占用 JTAG 的程序，重新插拔下载器的 USB 端，检查驱动和 JTAG 服务，再运行 `jtagconfig` |
| 能看到下载器，却无法识别器件 | 检查开发板是否供电、JTAG 排线方向和插座连接。单凭共享 ID `0x020F10DD` 无法确定具体封装 |
| 有模式标签但相机画面不动 | 断电检查 OV5640 接口和方向，确认使用 DVP 模块。调试时依次查看 `cfg_done`、`sdram_init_done`、`ov5640_pclk`、`ov5640_href` 和 `wr_en` |
| 屏幕不亮，按键也无标签 | 确认加载了正确的 SOF 和屏幕型号，检查背光、复位、PLL 锁定与 `tft_de` |
| 轮廓过密或几乎全黑 | 先切回 RAW 检查亮度和焦距。噪点多时降到一格，细节不足时升到三格 |
| 按 KEY4 没出现分屏 | RAW 下没有分隔线，切换到其他五种模式之一再看右侧方框状态 |

## 来源与使用说明

- 功能参考 [B 站视频 BV1YBBKBNEP9](https://www.bilibili.com/video/BV1YBBKBNEP9/) 中展示的原图、Sobel 和赛博模式切换思路。本工程采用 480 × 272 TFT，另加入三种滤镜、分屏和可调灵敏度。
- 硬件基础来自野火 EmbedFire 的 `54_ov5640_tft_480x272` 例程。摄像头、SDRAM、PLL、FIFO 和测试照片沿用 [征途 Pro 实验集的 47 号工程](https://github.com/FlyFPGALogic/cyclone-iv-tft-projects/tree/main/47_ov5640_cnn_480x272)，按键映射沿用 [34 号工程](https://github.com/FlyFPGALogic/cyclone-iv-tft-projects/tree/main/34_tft_char_480x272)。本仓库可以独立编译。
- 保留了 EmbedFire 源文件和 Altera 工具生成文件中的原始声明。使用或分发第三方源码、IP 与编程文件时，请遵循相应文件及工具的许可条款。
