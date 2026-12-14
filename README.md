# magisk-adb-tcp

固定端口 **adb over TCP** 调试模块，**方易通（FYT）7862 车机 + 小米/红米手机通用**，Magisk / APatch 均可安装。默认端口 **55555**，重启、关 WiFi、系统重启 adbd 都不掉，无需配对、无需系统「无线调试」开关。

- 车机（Android 10，无无线调试开关、USB 多为 Host 模式）：开机直接监听 TCP 端口
- 小米（MIUI/HyperOS，Android 11+）：绕开系统无线调试的 TLS 配对 + 随机端口 + 依赖 WiFi + 重启失效，改用传统固定端口模式

## 特性

- **固定端口**：默认 55555，配置文件可改；`persist.adb.tcp.port` + 开机重刷双保险
- **来源白名单**：adbd 只能绑全部网卡，用 iptables 自定义链 `ADBTCP` 限制来源，默认放行 `100.64.0.0/24`（Tailscale/CGNAT 段）与常见内网段 `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`，其余静默丢弃；IPv6 到该端口全部丢弃。只匹配目标端口的 TCP 包，**不影响正常上网与 USB 调试**
- **守护循环**：每 30 秒检查监听与防火墙规则，端口丢了自动恢复、规则被清自动重建
- **真·自校验**：轮询 `/proc/net/tcp{,6}` 确认端口处于 LISTEN 才算成功
- **设备自动识别**：小米只跑标准方案；方易通/展讯按「应用管家」配方执行四级降级：
  | 方案 | 做法 |
  |---|---|
  | A | 标准属性 + 私有 persist 开关组 + `ctl.restart adbd`（stop/start 在展讯上不灵） |
  | B | 扫描 getprop 中所有 `adb.enable]` 属性置 1 |
  | C | kill adbd 由 init 拉起 |
  | D | 写 `/oem/app/fyt.prop`（FYT 开机加载，下次开机必生效） |
- **卸载自动还原**：清防火墙规则、persist 属性、fyt.prop 行与日志，配置文件保留

## 安装

1. 从本仓库源码打包（见下）或直接用现成 zip
2. Magisk App → 模块 → 从本地安装；APatch 可命令行安装：`apd module install /sdcard/Download/adb_tcp_v2.2.zip`
3. **重启设备**（APatch 安装后暂存在 modules_update，重启才合并生效）
4. 电脑连接：`adb connect 设备IP:55555`

> 依赖系统自带 adbd 进程，但不依赖「无线调试」开关或任何第三方 App。需要 Magisk v20.4+ 或 APatch。厂家自带 su 而无 Magisk/APatch 的固件，`service.sh` 不会被执行，请改用 fyt.prop 手工方案。

## 配置文件

位置：`/sdcard/Download/ADB/adb_tcp.conf`（首次开机自动生成默认配置）。配置在脚本启动时读取，改完**重启设备**或**重启 service.sh** 生效，不用重装模块：

```ini
port=55555        # 监听端口 1-65535，非法值回落 55555
enable=1          # 1=开机自动开启 0=停用
allow=100.64.0.0/24 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16   # 来源白名单，空格分隔；省略则用此默认值
```

兼容 Windows 编辑（自动剔除 CRLF 的 `\r` 与首尾空格）。无 iptables 的环境会记 WARNING 并跳过白名单（fail-open）。

## 排查

日志双写：`/data/local/tmp/adb_tcp_boot.log` 与模块目录 `boot.log`。

```sh
adb shell su -c 'cat /data/adb/modules/adb_tcp_5555/boot.log'
# SUCCESS planA listen=yes 即成功
# watchdog: port lost, re-apply / restored 为守护自动恢复记录
```

## 打包

Windows / PowerShell 7，在仓库根目录运行：

```powershell
.\build.ps1
```

按 `module.prop` 版本号生成 `adb_tcp_v2.2.zip`（自动转 LF、设置 zip 内 755/644 权限，可直接被 Magisk/APatch 安装）。

## 实测环境

- 小米 11（M2011K2C，Android 16，APatch）：安装、固定端口、白名单、关无线调试开关均实测通过
- 方易通 7862（Android 10）：方案源自「应用管家」逆向配方，v2.2 尚待车机实测

## 安全提醒

传统 TCP adb **无鉴权**，白名单只限制来源网段，网段内任何设备都可拿到 root shell。只放在可信局域网或 VPN 虚拟网（如 Tailscale）内，**切勿做公网端口映射**；不用时把配置 `enable=0` 或卸载模块。

## License

MIT
