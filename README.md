# CloudDrive2 for OpenWrt（apk + ipk 一体包）

CloudDrive2 1.2.7-beta 的 OpenWrt 一体化软件包：把官方 aarch64 主程序、Web 前端资源、procd 服务脚本、LuCI 管理页面和简体中文翻译打成一个包，同时提供 **apk**（apk-tools 3：QWRT / ImmortalWrt 25.12+）和 **ipk**（opkg：OpenWrt 24.10 及更早）两种格式。

> 适用架构：`aarch64_cortex-a53`（ARM64）。其他架构（x86_64、mipsel 等）不能使用本包里的主程序。

> 版本号说明：apk 版本号规则不接受连字符形式的 `1.2.7-beta`，因此包版本号按 Alpine / OpenWrt 约定写作 `1.2.7_beta-r2`，对应上游 CloudDrive2 `v1.2.7-beta`；r2 修正了 `keep.d`，不再把约 101 MB 的 `/usr/share/clouddrive2` 纳入 sysupgrade 配置备份，避免保留配置升级时备份过大导致升级中断。

## 下载

到 [Releases](../../releases) 页面下载：

| 文件 | 格式 | 适用 |
| --- | --- | --- |
| `luci-app-clouddrive2_1.2.7_beta-r2_aarch64_cortex-a53.apk` | apk v3 | QWRT / ImmortalWrt 25.12（apk 3.x） |
| `luci-app-clouddrive2_1.2.7_beta-r2_aarch64_cortex-a53.ipk` | opkg ipk | OpenWrt 24.10 及更早（opkg） |
| `SHA256SUMS` | 校验 | 两包的 SHA256 |

## 安装

apk 设备（如 QWRT 25.12.2，apk 3.x）：

```sh
apk add --allow-untrusted /tmp/luci-app-clouddrive2_1.2.7_beta-r2_aarch64_cortex-a53.apk
```

opkg 设备：

```sh
opkg install /tmp/luci-app-clouddrive2_1.2.7_beta-r2_aarch64_cortex-a53.ipk
```

安装后菜单位置：**网络存储 → CloudDrive2**（设置 / 日志）；Web 控制台：`http://<路由器IP>:19798/`。

> 如果之前手工铺过同名文件，apk 会保留旧文件并把新文件写成 `.apk-new`。先 `apk del luci-app-clouddrive2` 并删掉旧的 `/etc/config/clouddrive2`、`/etc/init.d/clouddrive2` 再装即可。从 1.2.6-r1 升级时可以直接覆盖安装，`/etc/config/clouddrive2` 会作为配置文件保留。

## 包内容

- `/usr/share/clouddrive2/clouddrive`：CloudDrive2 1.2.7-beta 官方 Linux aarch64 静态二进制（未修改）
- `/usr/share/clouddrive2/wwwroot/`：官方 Web 前端资源
- `/etc/init.d/clouddrive2`、`/etc/config/clouddrive2`：procd 服务脚本与 UCI 配置（配置为 conffile，升级不覆盖）
- `/usr/libexec/clouddrive2-helper`、`/usr/share/luci/menu.d/luci-app-clouddrive2.json`、`/usr/share/rpcd/acl.d/luci-app-clouddrive2.json`、`/www/luci-static/resources/view/clouddrive2/*`：LuCI 页面
- `/usr/lib/lua/luci/i18n/clouddrive2.zh-cn.lmo`：简体中文翻译
- `/lib/upgrade/keep.d/luci-app-clouddrive2`：sysupgrade 保留清单（仅 `/etc/config/clouddrive2`、`/etc/clouddrive2`；`/usr/share/clouddrive2` 由软件包自带，不纳入 sysupgrade 配置备份）

## 默认配置（/etc/config/clouddrive2）

```
config clouddrive2 'main'
	option enabled '1'
	option port '19798'
	option open_firewall '0'
	option config_dir '/etc/clouddrive2'
	option mount_point '/mnt/CloudNAS'
	option cache_dir '/tmp/clouddrive2'
```

- `open_firewall` 默认 `0`：只允许内网访问 19798；需要外网访问时在 LuCI 页面勾选 *Open Firewall Port* 后保存。
- 依赖：`luci-base`、`kmod-fuse`、`fuse-utils`（或 `fuse3-utils`）、`ca-bundle`、`libc`。apk 包已声明这些依赖；ipk 只声明 `libc, luci-base`，其余按需安装。
- 相对 Kwrt 原版 `clouddrive2` + `luci-app-clouddrive2` 的改动：主程序换成官方 1.2.7-beta（Kwrt 包内是 1.1.3）；两个包合并成一个；init 脚本补了 fuse2 `fusermount` 回退（原脚本只调用 `fusermount3`）；`keep.d` 仅保留 `/etc/config/clouddrive2` 与 `/etc/clouddrive2`（不备份 `/usr/share/clouddrive2`）；默认配置设为启用且不开放 WAN。

## 已验证环境

- 设备：Spectrum SBE1V1K（IPQ9570，aarch64），QWRT 25.12.2 R26.12.26（apk 3.0.5，内核 5.4）
- 1.2.6-r1 实测：`apk add --allow-untrusted` 干净安装通过，服务启动，19798 端口监听，LuCI 页面返回 200，`apk list -I` 可查到 `luci-app-clouddrive2-1.2.6-r1 [installed]`
- 1.2.7-beta r2（`1.2.7_beta-r2`）：修正 `keep.d` 后重打包，`/lib/upgrade/keep.d/luci-app-clouddrive2` 仅保留 `/etc/config/clouddrive2` 与 `/etc/clouddrive2`；apk/ipk 结构与文件列表已校验。
- 1.2.7-beta r1（`1.2.7_beta-r1`）：主程序与官方 tgz 逐字节一致，`qemu-aarch64` 输出版本 `1.2.7-beta`；Web 前端与官方包逐文件一致；ipk 包结构、权限与控制脚本已校验；apk 通过 apk-tools 3 临时根目录安装验证，文件列表与已安装数据库记录正常
- ipk：仅检查了包结构与 control 脚本，未在 opkg 设备上实测

## 从源码构建

见 [`tools/build_pkg.sh`](tools/build_pkg.sh)。依赖：Linux x86_64、`curl`、`tar`、`python3`、`sudo`（非 root 时）、`apk-tools-static`（脚本会自动下载，含 `apk mkpkg`）、官方 CloudDrive2 1.2.7-beta 压缩包、Kwrt kiddin9 源的 `luci-app-clouddrive2` 与 `clouddrive2` ipk。

## 来源与致谢

- CloudDrive2 主程序与 Web 资源：官方发布 <https://github.com/cloud-fs/cloud-fs.github.io/releases>（v1.2.7-beta，专有软件，版权归 CloudDrive2 作者所有）
- LuCI 界面（`luci-app-clouddrive2`）与服务脚本：Kwrt 源 <https://op.supes.top/packages-25.12/aarch64_cortex-a53/kiddin9/>
- 打包整理：StephenChowppp

本仓库仅重新打包官方二进制与第三方 LuCI 文件；CloudDrive2 本身为闭源专有软件，相关权利归其作者所有。
