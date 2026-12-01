# VisionFive 2 TF 卡低速识别固件

本仓库基于 StarFive 官方分支 `JH7110_VisionFive2_devel` 修改，用于在 **U-Boot 启动阶段**尝试以更低的时钟频率重新识别部分在默认频率下无法识别的 TF 卡。

> **先读这三条（非常重要）**
>
> 1. **只适用于 QSPI 拨码启动**：开发板处于 SDIO 拨码时，芯片会先执行写死在片内的 BootROM，刷写 QSPI 或替换 TF 卡上的 SPL 都无法改变这一阶段的行为。
> 2. **只影响 U-Boot 阶段**：进入 Linux 后，内核会重新独立初始化 TF 卡，本固件没有改动 Linux 的 MMC 驱动。
> 3. **当前测试状态**：实机已确认 `v0.1.0` 能触发低速重试分支，但尚未完成认卡；`v0.1.1` 改为在无法降到 32.768 kHz 时尝试当前时钟配置下能达到的最低 SDCLK，目前仍待实机验证。

---

## 我该看哪一部分？

不确定从哪里开始，请先对照开发板现在的状态：

| 开发板当前状态 | 推荐操作 |
| --- | --- |
| 还能正常进入 U-Boot，且手头有网线和 TFTP 服务器 | 按 [方式一：通过现有 U-Boot 更新](#方式一通过现有-u-boot-更新) 操作 |
| 进不了 U-Boot、启动失败、没有网线，或想直接用串口刷写 | 按 [方式二：通过 UART 串口模式更新或救砖](#方式二通过-uart-串口模式更新或救砖) 操作 |
| 刷写后出现异常，想退回官方出厂固件 | 按 [恢复到 StarFive 原厂固件](#恢复到-starfive-原厂固件) 操作 |

> **放心尝试，不容易变砖**：只要硬件没有损坏，即使 QSPI 里的固件刷坏、无法开机，也可以随时切换拨码进入 **UART 模式**，通过片内 BootROM 重新刷回本固件或原厂固件。

---

## 开始前准备

### 1. 硬件接线与串口设置

- **供电**：使用 USB-C 给开发板单独供电。
- **串口模块**：准备一个 **3.3 V** 的 USB 转 TTL 串口模块，按 [StarFive 官方接线图](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_QSG/for_windows2%20-%20vf2.html) 连接 `GND`、`TX`、`RX`。**不要连接串口模块的 VCC 电源针**，避免倒灌供电或损坏板卡。
- **串口参数**：波特率 `115200`、数据位 `8`、无校验、停止位 `1`（`8N1`），**关闭流控（Flow Control = None）**。

### 2. 认识启动拨码开关

**每次拨动开关前，务必先拔掉电源！**

| 启动模式 | 拨码位置（`GPIO1` / `GPIO0`） | 用途 |
| --- | --- | --- |
| **QSPI 模式** | `0 / 0` | 平时正常启动、通过现有 U-Boot 更新、测试 TF 卡 |
| **UART 模式** | `1 / 1` | 串口刷写固件、无法进入 U-Boot 时的救砖恢复 |

### 3. 下载并校验固件

前往 [GitHub Releases](https://github.com/2018wzh/u-boot-visionfive2/releases)，下载**同一个版本**里的全部 3 个文件：

- `u-boot-spl.bin.normal.out`：第一阶段引导程序（SPL），刷入 QSPI 的 `0x0` 地址
- `visionfive2_fw_payload.img`：第二阶段固件（OpenSBI + U-Boot），刷入 QSPI 的 `0x100000` 地址
- `SHA256SUMS`：校验文件，用于确认镜像下载完整、没有损坏

在下载目录中执行校验（确保两个固件都显示 `OK`）：

```sh
sha256sum -c SHA256SUMS
```

> **刷前建议**：请提前保留一份可用的 [StarFive 原厂固件](https://github.com/starfive-tech/VisionFive2/releases) 和 [StarFive UART 恢复程序](https://github.com/starfive-tech/Tools/tree/master/recovery)，放在单独的文件夹里备用。**切勿混用不同版本的 SPL 和 payload 镜像。**

---

## 方式一：通过现有 U-Boot 更新

适合开发板还能正常进入 U-Boot 命令行，且电脑与开发板处于同一局域网的环境。

1. **检查硬件**：确认开发板已断电，启动拨码在 **QSPI（`0 / 0`）**，接好串口线和网线。
2. **准备文件**：将 `u-boot-spl.bin.normal.out` 和 `visionfive2_fw_payload.img` 放到电脑的 TFTP 服务器根目录。
   - 如果手头有一张能被正常识别的 TF 卡，也可以改用 [StarFive 官方文档](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/spl_new.html) 中的本地文件加载方式。
3. **进入 U-Boot**：打开串口终端，再给开发板上电。看到倒计时提示时，立刻按键盘任意键中断自动启动，确认已进入 VisionFive 2 的 U-Boot 命令行。
4. **配置网络并写入 QSPI**：逐条输入以下命令。**先写 `visionfive2_fw_payload.img`，再写 `u-boot-spl.bin.normal.out`**，确认两条命令都完整执行成功后再重启。

```text
setenv ipaddr 192.168.1.50
setenv serverip 192.168.1.10
sf probe
tftpboot ${loadaddr} visionfive2_fw_payload.img && sf update ${loadaddr} 0x100000 ${filesize}
tftpboot ${loadaddr} u-boot-spl.bin.normal.out && sf update ${loadaddr} 0x0 ${filesize}
reset
```

> **操作提示**
> - 上面的 `ipaddr`（开发板 IP）和 `serverip`（TFTP 服务器电脑的 IP）仅为示例，请改成你当前局域网内的实际地址。
> - 写入过程中**千万不要断电**。命令里的 `&&` 可保证网络下载失败时不会误擦写 Flash。
> - 这组命令只更新 `0x0` 和 `0x100000` 区域，**不会**擦除 `0xf0000` 处的 U-Boot 环境变量。
> - 如果上电后根本进不了 U-Boot，请直接改用下面的 **方式二（UART 模式）**。

---

## 方式二：通过 UART 串口模式更新或救砖

这种方式直接从芯片内置的 BootROM 启动，不依赖原有 U-Boot、网络或 TF 卡。**无论是首次刷写还是刷坏救砖，都可以按此步骤完成。**

### 额外准备一个文件

除了本项目同一 Release 的两个固件外，还需下载 [StarFive UART 恢复程序](https://github.com/starfive-tech/Tools/tree/master/recovery) 中的 `jh7110-recovery-<版本>.bin`。同时，请确认你的串口软件支持 **XMODEM（CRC）** 文件传输。

### 操作步骤

1. **切换到 UART 模式**：开发板先断电，将启动拨码拨到 **UART（`1 / 1`）**，接好 3.3 V 串口线（不接 VCC），串口软件设为 `115200`、`8N1`、无流控。
2. **加载恢复程序**：先打开串口窗口，再给开发板上电。
   - **正常现象**：屏幕会开始连续输出字母 `C`（表示芯片正在等待接收文件）。
   - **如果没看到 `C`**：先断电，检查拨码是否为 `1 / 1`、USB-C 供电是否正常、串口的 `TX` 和 `RX` 是否接反。
   - 看到连续的 `C` 后，在串口软件中选择 **XMODEM（CRC）** 发送 `jh7110-recovery-<版本>.bin`。传输完成后，屏幕会出现 JH7110 恢复菜单。
3. **刷写 SPL（第一阶段）**：在恢复菜单中输入 `0` 并回车，按屏幕提示用 XMODEM 发送本项目的 `u-boot-spl.bin.normal.out`。等待提示 QSPI SPL 写入成功、菜单重新出现。
4. **刷写 OpenSBI/U-Boot（第二阶段）**：在菜单中输入 `2` 并回车，按提示用 XMODEM 发送同一版本的 `visionfive2_fw_payload.img`。等待写入成功、菜单重新出现。
   - 两次写入期间**全程保持供电，不要中断**。
5. **切回 QSPI 并验证**：确认两份镜像都提示写入成功后，给开发板**断电**，将拨码拨回 **QSPI（`0 / 0`）**，再重新上电。
   - 在串口中看到 `Trying to boot from SPI` 即表示已从 QSPI 启动；进入 U-Boot 后可输入 `version` 核对当前版本。

参考图解：[StarFive 接线与串口设置](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_QSG/for_windows2%20-%20vf2.html) · [恢复菜单与 XMODEM 传输示例](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)

---

## 恢复到 StarFive 原厂固件

优先使用你升级前备份的原厂镜像；如果没有备份，可前往 [StarFive VisionFive2 Releases](https://github.com/starfive-tech/VisionFive2/releases) 下载适配你板卡版本的**同一原厂版本** `u-boot-spl.bin.normal.out` 和 `visionfive2_fw_payload.img`。

> **防错提醒**：原厂固件与本项目固件**完全同名**，请务必把原厂文件单独放在一个目录（例如 `stock/`）中，避免传错文件或混用版本。

### 情况 A：还能进入 U-Boot

1. 保持拨码为 **QSPI（`0 / 0`）**，接好串口和网线，上电后按任意键中断自动启动，进入 U-Boot 命令行。
2. 将两个原厂文件放到 TFTP 服务器的 `stock/` 子目录下，并按「方式一」设置好 `ipaddr` 和 `serverip`。
3. 逐条执行以下命令，确认上一条刷写成功后再执行下一条：

```text
sf probe
tftpboot ${loadaddr} stock/visionfive2_fw_payload.img && sf update ${loadaddr} 0x100000 ${filesize}
tftpboot ${loadaddr} stock/u-boot-spl.bin.normal.out && sf update ${loadaddr} 0x0 ${filesize}
```

4. 两条命令都成功后输入 `reset` 重启，通过串口确认 SPL 和 U-Boot 版本已恢复为原厂。此流程同样保留 `0xf0000` 处的 U-Boot 环境变量。

### 情况 B：已经无法进入 U-Boot（救砖恢复）

步骤与「方式二」完全一致，只需把发送的两份固件换成原厂镜像：

1. 开发板断电，将拨码拨到 **UART（`1 / 1`）**，串口设为 `115200`、`8N1`、无流控。
2. 打开串口后上电。看到屏幕连续输出 `C` 后，用 **XMODEM（CRC）** 发送 `jh7110-recovery-<版本>.bin`（来自 [StarFive Tools](https://github.com/starfive-tech/Tools/tree/master/recovery)）。
3. 出现恢复菜单后：
   - 先输入 `0`，用 XMODEM 发送**原厂** `u-boot-spl.bin.normal.out`，等写入成功回到菜单；
   - 再输入 `2`，用 XMODEM 发送**原厂** `visionfive2_fw_payload.img`，等写入成功回到菜单。
4. 确认两次均写入成功后，先断电，把拨码切回 **QSPI（`0 / 0`）**，再上电核对原厂版本。详见 [StarFive UART 恢复步骤](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)。

---

## 测试 TF 卡识别并反馈日志

刷入本固件后，可以按以下步骤测试待测 TF 卡：

1. 保持拨码为 **QSPI（`0 / 0`）**，将待测 TF 卡插入卡槽，然后**冷上电**（完全断电再重新通电）。
2. 中断自动启动进入 U-Boot 命令行，先输入 `mmc list`，确认 TF 卡对应的是 `sdio1@16020000`。
3. 依次运行以下命令：

```text
mmc dev 1
mmc info
mmc part
```

4. **观察串口输出**：如果触发了低速重试，串口会打印 `MMC: retrying SD identification`，并显示按 CIU 时钟与分频值计算出的实际 SDCLK。如果测试成功或遇到问题，请把**整段串口输出**完整复制保存，方便后续排查。

> 再次提醒：本固件只作用于 U-Boot 阶段；进入 Linux 后，内核会重新初始化 TF 卡。

---

## 工作原理与从源码构建

### 低速重试机制说明

板载 U-Boot 启动时仍会先按标准的 `400 kHz` 识别 TF 卡。如果 SD operating condition 协商失败，SDIO1 会尝试请求 `32.768 kHz`（若不可达则使用当前时钟配置下可达到的最低 SDCLK），关闭本轮 UHS 电压切换，并重试 `CMD0`、`CMD8`、`CMD55` 和 `ACMD41`。识别完成进入正常数据传输阶段后，再恢复控制器输入时钟。

### 从源码自行编译

在已安装 RISC-V GCC、`make`、`bison`、`flex`、`dtc`、OpenSSL 开发头文件和 Python 3 的 Linux 环境中，运行：

```sh
sh tools/build-vf2-low-speed.sh
```

编译产物会输出到 `vf2-build/release/`。该构建脚本已固定 StarFive OpenSBI、SPL 打包工具和 FIT 模板对应的提交版本。通用 U-Boot 文档请参阅 [doc/](doc/)。

---

## 官方参考资料

- [StarFive 接线与串口设置](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_QSG/for_windows2%20-%20vf2.html)
- [StarFive QSPI 更新说明](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/spl_new.html)
- [StarFive UART 恢复说明](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)
