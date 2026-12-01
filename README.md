# VisionFive 2 TF 卡低速识别固件

这个 fork 基于 StarFive 的 `JH7110_VisionFive2_devel`。板载 U-Boot 仍先用 400 kHz 识别 TF 卡。若 SD operating condition 协商失败，SDIO1 会请求 32.768 kHz，关闭本轮 UHS 电压切换，重试 CMD0、CMD8、CMD55 和 ACMD41。进入正常传输时恢复控制器输入时钟。

这个版本用于 **QSPI 拨码启动**。JH7110 在 SDIO 拨码下首先执行片内 BootROM，刷 QSPI 或重写 TF 卡上的 SPL 都无法改变该阶段的行为。实机已确认 v0.1.0 能进入低速重试分支，但未完成认卡。v0.1.1 在 32.768 kHz 不可达时尝试该时钟配置能达到的最低 SDCLK，仍待实机验证。

## 下载

从 [GitHub Releases](https://github.com/2018wzh/u-boot-visionfive2/releases) 下载同一版本的三个文件。

- `u-boot-spl.bin.normal.out`
- `visionfive2_fw_payload.img`
- `SHA256SUMS`

在下载目录中运行 `sha256sum -c SHA256SUMS`。保留现有可用的 StarFive 固件和串口恢复工具，以便回退。

## 通过现有 U-Boot 更新 QSPI

1. 关机，把启动拨码设为 QSPI（GPIO1/GPIO0 均为 0），接好串口和网线。串口使用 115200、8N1，关闭流控。
2. 把两个镜像放进 TFTP 根目录。用一张能正常识别的卡也可以走 StarFive 官方文档里的本地文件加载流程。
3. 上电后中断自动启动，确认进入 VisionFive 2 的 U-Boot。设置本机 IP 和 TFTP 服务器 IP。下例 IP 仅为示例，请替换为现场网段。
4. 探测 SPI Flash。先写入 OpenSBI/U-Boot 镜像，再写入 SPL。两条写入命令均成功后才重启。

```text
setenv ipaddr 192.168.1.50
setenv serverip 192.168.1.10
sf probe
tftpboot ${loadaddr} visionfive2_fw_payload.img && sf update ${loadaddr} 0x100000 ${filesize}
tftpboot ${loadaddr} u-boot-spl.bin.normal.out && sf update ${loadaddr} 0x0 ${filesize}
reset
```

SPL 位于 `0x0`，OpenSBI/U-Boot 位于 `0x100000`。上面的命令不会擦除 `0xf0000` 处的 U-Boot 环境。刷写过程中保持供电。若板子无法进入原有 U-Boot，使用下方的 UART 更新流程。

## 通过 UART 模式更新 QSPI

此方法从片内 BootROM 启动，可在现有 U-Boot 无法运行、TF 卡无法识别或没有网络时使用。准备本项目同一 Release 的两份固件和 [StarFive UART 恢复程序](https://github.com/starfive-tech/Tools/tree/master/recovery)中的 `jh7110-recovery-<版本>.bin`。

1. 断电，将启动拨码设为 **UART（GPIO1/GPIO0 为 1/1）**。按官方接线图连接 3.3 V USB 转 TTL 串口，终端设为 **115200、8N1、无流控**。开发板由 USB-C 供电，转接器 VCC 不接。
2. 打开串口再上电。看到连续的 `C` 后，用终端的 **XMODEM（CRC）**发送恢复程序，等屏幕出现 JH7110 恢复菜单。若没有 `C`，先检查拨码、供电及串口接线。
3. 在菜单输入 `0`，按提示用 XMODEM 发送本项目的 `u-boot-spl.bin.normal.out`。等 QSPI SPL 写入成功、菜单重新出现后，再输入 `2`，用 XMODEM 发送同一 Release 的 `visionfive2_fw_payload.img`。两次写入期间保持供电。
4. 确认两份镜像均写入成功后关机，将拨码切回 **QSPI（0/0）**，再上电。从串口确认出现 `Trying to boot from SPI`，并用 `version` 查看 U-Boot 版本。

[StarFive 接线和串口设置](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_QSG/for_windows2%20-%20vf2.html) · [恢复菜单和传输示例](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)

## 回滚到 StarFive 原厂固件

优先使用升级前保存的原厂镜像。也可以从 [StarFive VisionFive2 Releases](https://github.com/starfive-tech/VisionFive2/releases) 下载适合自己板卡的版本。准备**同一个原厂版本**的 `u-boot-spl.bin.normal.out` 和 `visionfive2_fw_payload.img`。两个文件与本 fork 的固件同名，建议单独放在一个目录。

### 还能进入 U-Boot

1. 保持 QSPI 拨码（GPIO1/GPIO0 为 0/0），接好串口和网线。上电后中断自动启动。
2. 把两个原厂文件放在 TFTP 服务器的 `stock/` 子目录。按上文配置 `ipaddr` 和 `serverip`。
3. 逐条执行下面的命令。确认每次刷写成功后再执行下一条。

```text
sf probe
tftpboot ${loadaddr} stock/visionfive2_fw_payload.img && sf update ${loadaddr} 0x100000 ${filesize}
tftpboot ${loadaddr} stock/u-boot-spl.bin.normal.out && sf update ${loadaddr} 0x0 ${filesize}
```

两份镜像都写入成功后执行 `reset`，从串口确认 SPL 和 U-Boot 的版本已切回原厂。此流程保留 `0xf0000` 处的 U-Boot 环境。

### 无法进入 U-Boot

1. 关机，将启动拨码设为 UART（GPIO1/GPIO0 为 1/1）。串口设为 115200、8N1，关闭流控。
2. 上电，看到串口连续输出 `C` 后，用 XMODEM 发送 [StarFive UART 恢复程序](https://github.com/starfive-tech/Tools/tree/master/recovery)中的 `jh7110-recovery-<版本>.bin`。
3. 恢复菜单出现后，选 `0` 更新 QSPI 的 SPL，按提示用 XMODEM 发送原厂 `u-boot-spl.bin.normal.out`。完成后选 `2` 更新 QSPI 的 OpenSBI/U-Boot，按提示发送原厂 `visionfive2_fw_payload.img`。
4. 两次写入都成功后关机，把拨码切回 QSPI（0/0），再上电确认原厂版本。 [StarFive UART 恢复步骤](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)

## 测试识别

保持 QSPI 拨码，将待测 TF 卡插入后冷上电。进入 U-Boot 后运行 `mmc list`，确认 TF 为 `sdio1@16020000` 对应的设备，再执行：

```text
mmc dev 1
mmc info
mmc part
```

若触发低速重试，串口会显示 `MMC: retrying SD identification` 和按 CIU 时钟与分频值计算的实际 SDCLK。请记录整段输出。进入 Linux 后，内核会独立初始化 TF 卡，本版本没有改动 Linux MMC 驱动。

## 从源码构建

在有 RISC-V GCC、make、bison、flex、dtc、OpenSSL 开发头文件和 Python 3 的 Linux 上运行：

```sh
sh tools/build-vf2-low-speed.sh
```

固件输出到 `vf2-build/release/`。构建脚本固定了 StarFive OpenSBI、SPL 打包工具和 FIT 模板的提交。通用 U-Boot 说明见 [doc/](doc/)。

- [StarFive QSPI 更新说明](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/spl_new.html)
- [StarFive UART 恢复说明](https://doc-en.rvspace.org/VisionFive2/Quick_Start_Guide/VisionFive2_SDK_QSG/recovering_bootloader%20-%20vf2.html)
