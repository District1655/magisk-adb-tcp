# magisk-adb-tcp

车机开机自动开启 **adb over TCP** 无线调试的 Magisk 模块。面向方易通（FYT）7862 / uis7862 等 **Android 10（API 29）** 车机——这类系统没有 Android 11+ 的「无线调试」开关，USB 口又多为 Host 模式插线困难，有 root 即可用本模块开机直接监听 TCP 端口。

## 特性

- 默认端口 **55555**，配置文件可改，不用重装模块
- **真·自校验**：轮询 `/proc/net/tcp{,6}` 确认端口处于 LISTEN 才算成功，不看命令返回值
- **四级降级**：
  | 方案 | 做法 | 说明 |
  |---|---|---|
  | A | `service.adb.tcp.port` + 重启 adbd | 标准做法 |
  | B | `persist.adb.tcp.port` | 部分固件只认这个，天然跨重启 |
  | C | `adb_enabled=1` + kill adbd 由 init 拉起 | 对付 stop/start 被拦截 |
  | D | 写 `/oem/app/fyt.prop` | FYT 开机加载，下次开机必生效 |
- 成功方案记档（`/data/local/tmp/adb_tcp_mode`），下次开机优先复用
- 生效 15 秒后复查监听，被系统覆盖会自动重执行
- 卸载自动还原：清 fyt.prop 行、persist 属性、日志，配置文件保留

## 安装

1. 从本仓库源码打包（见下）或直接用现成 zip
2. Magisk App → 模块 → **从本地安装** → 选 zip → 重启
3. 电脑连接：`adb connect 车机IP:55555`

> 需要 Magisk v20.4+。厂家自带 su 而无 Magisk 的固件，`service.sh` 不会被执行，请改用 fyt.prop 手工方案。

## 配置文件

位置：`/sdcard/Download/ADB/adb_tcp.conf`（首次开机自动生成默认配置，也可提前放入仓库里的 `adb_tcp.conf`）。改完**重启生效**。

```ini
port=55555        # 监听端口 1-65535，非法值回落 55555
enable=1          # 1=开机自动开启 0=停用
plans=A B C D     # 方案尝试顺序，可自定义如 "B A"
```

兼容 Windows 编辑（自动剔除 CRLF 的 `\r` 与空格）。

## 排查

日志：`/data/local/tmp/adb_tcp_boot.log`，记录配置读取、每个方案成败与最终监听状态。

```sh
adb shell cat /data/local/tmp/adb_tcp_boot.log
# 末行 service.sh done ok=A listen=yes 即成功
# 出现 planD: fyt.prop written 表示已写持久化配置，再重启一次即可
```

## 打包

Windows / PowerShell 7，在仓库根目录运行：

```powershell
.\build.ps1
```

生成 `adb_tcp_v1.2.zip`（脚本自动转 LF、设置 zip 内 755/644 权限，可直接被 Magisk 安装）。

## 安全提醒

TCP adb **无鉴权**，等于把 root shell 暴露给能访问该端口的任何人。只放在可信局域网或 VPN 虚拟网（如节点小宝/Tailscale）内，**切勿做公网端口映射**；不用时把配置 `enable=0` 或卸载模块。

## License

MIT
