#!/bin/bash
# 复现构建：CloudDrive2 1.2.7-beta (aarch64) + Kwrt luci-app-clouddrive2 => apk(v3) + ipk 一体包
# 环境：Linux x86_64（Ubuntu 22.04 验证），需要 curl、tar、python3，非 root 时需要 sudo
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then SUDO=""; else SUDO="sudo"; fi

W="${W:-$(mktemp -d)}"
cd "$W"
PKG=luci-app-clouddrive2
# apk 版本号规则不接受 `-beta`，按 Alpine/OpenWrt 约定写成 `_beta`
VER=1.2.7_beta-r2
ARCH=aarch64_cortex-a53
CD2_VER=1.2.7-beta
CD2_URL="https://github.com/cloud-fs/cloud-fs.github.io/releases/download/v${CD2_VER}/clouddrive-2-linux-aarch64-${CD2_VER}.tgz"
KWRT="https://op.supes.top/packages-25.12/${ARCH}/kiddin9"
LUCI_IPK="luci-app-clouddrive2_27.334.62055~29dde9e_all.ipk"
SVC_IPK="clouddrive2_1.1.3-r7_${ARCH}.ipk"
APKSTATIC_URL="https://dl-cdn.alpinelinux.org/alpine/edge/main/x86_64/apk-tools-static-3.0.15-r1.apk"

mkdir -p out src tools

# 1) apk-tools-static（含 mkpkg）
if [ ! -x tools/apk.static ]; then
  curl -fL --retry 3 -o tools/static.apk "$APKSTATIC_URL"
  tar -xzf tools/static.apk -C tools
  mv tools/sbin/apk.static tools/apk.static
fi
APK="$W/tools/apk.static"

# 2) 下载素材
[ -f src/cd2.tgz ] || curl -fL --retry 3 -o src/cd2.tgz "$CD2_URL"
[ -f src/luci.ipk ] || curl -fL --retry 3 -o src/luci.ipk "$KWRT/$LUCI_IPK"
[ -f src/svc.ipk ] || curl -fL --retry 3 -o src/svc.ipk "$KWRT/$SVC_IPK"

rm -rf cd2 luciroot s pkgroot script ipkroot
mkdir -p cd2 luciroot s pkgroot script
tar -xzf src/cd2.tgz -C cd2
tar -xzf src/luci.ipk -C luciroot && tar -xzf luciroot/data.tar.gz -C luciroot
tar -xzf src/svc.ipk -C s && tar -xzf s/data.tar.gz -C s

# 3) 组装根文件系统
install -d -m 755 pkgroot/etc/init.d pkgroot/etc/config \
  pkgroot/usr/share/clouddrive2 pkgroot/usr/libexec \
  pkgroot/usr/lib/lua/luci/i18n pkgroot/usr/share/luci/menu.d \
  pkgroot/usr/share/rpcd/acl.d \
  pkgroot/www/luci-static/resources/view/clouddrive2 \
  pkgroot/lib/upgrade/keep.d pkgroot/lib/apk/packages

cp -a cd2/clouddrive-2-linux-aarch64-${CD2_VER}/clouddrive pkgroot/usr/share/clouddrive2/
cp -a cd2/clouddrive-2-linux-aarch64-${CD2_VER}/wwwroot pkgroot/usr/share/clouddrive2/
cp -a luciroot/usr/libexec/clouddrive2-helper pkgroot/usr/libexec/
cp -a luciroot/usr/lib/lua/luci/i18n/clouddrive2.zh-cn.lmo pkgroot/usr/lib/lua/luci/i18n/
cp -a luciroot/usr/share/luci/menu.d/luci-app-clouddrive2.json pkgroot/usr/share/luci/menu.d/
cp -a luciroot/usr/share/rpcd/acl.d/luci-app-clouddrive2.json pkgroot/usr/share/rpcd/acl.d/
cp -a luciroot/www/luci-static/resources/view/clouddrive2/. pkgroot/www/luci-static/resources/view/clouddrive2/
cp -a s/etc/init.d/clouddrive2 pkgroot/etc/init.d/clouddrive2

# 修正 init 脚本：路由器只有 fuse2 的 fusermount，补上回退
python3 - <<'PY'
p = 'pkgroot/etc/init.d/clouddrive2'
s = open(p).read()
old = '\t\tfusermount3 -u "$target" 2>/dev/null || \\\n\t\t\tfusermount3 -uz "$target" 2>/dev/null || \\\n\t\t\tumount -l "$target" 2>/dev/null || true'
new = '\t\tfusermount3 -u "$target" 2>/dev/null || \\\n\t\t\tfusermount -u "$target" 2>/dev/null || \\\n\t\t\tfusermount3 -uz "$target" 2>/dev/null || \\\n\t\t\tfusermount -uz "$target" 2>/dev/null || \\\n\t\t\tumount -l "$target" 2>/dev/null || true'
assert old in s, 'fusermount block not found'
open(p, 'w').write(s.replace(old, new))
PY

# 默认配置
cat > pkgroot/etc/config/clouddrive2 <<'EOF'
config clouddrive2 'main'
	option enabled '1'
	option port '19798'
	option open_firewall '0'
	option config_dir '/etc/clouddrive2'
	option mount_point '/mnt/CloudNAS'
	option cache_dir '/tmp/clouddrive2'
EOF

# sysupgrade 保留清单（/usr/share/clouddrive2 约 101MB，随包安装，无需备份）
cat > pkgroot/lib/upgrade/keep.d/$PKG <<'EOF'
/etc/config/clouddrive2
/etc/clouddrive2
EOF

# 权限归一
find pkgroot -type d -exec chmod 755 {} +
find pkgroot -type f -exec chmod 644 {} +
chmod 755 pkgroot/etc/init.d/clouddrive2 pkgroot/usr/libexec/clouddrive2-helper pkgroot/usr/share/clouddrive2/clouddrive
chmod 600 pkgroot/etc/config/clouddrive2

# apk 元数据
(cd pkgroot && find . \( -type f -o -type l \) | grep -v '^\./lib/apk/packages/' | sed 's|^\./|/|' | LC_ALL=C sort > lib/apk/packages/$PKG.list)
echo "/etc/config/clouddrive2" > pkgroot/lib/apk/packages/$PKG.conffiles
echo "/etc/config/clouddrive2 $(sha256sum pkgroot/etc/config/clouddrive2 | cut -d' ' -f1)" > pkgroot/lib/apk/packages/$PKG.conffiles_static
chmod 644 pkgroot/lib/apk/packages/$PKG.*

# 安装脚本
cat > script/post-install <<'EOF'
#!/bin/sh
[ "${IPKG_NO_SCRIPT}" = "1" ] && exit 0
[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0
. ${IPKG_INSTROOT}/lib/functions.sh
export root="${IPKG_INSTROOT}"
export pkgname="luci-app-clouddrive2"
default_postinst
[ -n "${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
EOF
cp script/post-install script/post-upgrade
sed -i '3a export PKG_UPGRADE=1' script/post-upgrade
cat > script/pre-deinstall <<'EOF'
#!/bin/sh
[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0
. ${IPKG_INSTROOT}/lib/functions.sh
export root="${IPKG_INSTROOT}"
export pkgname="luci-app-clouddrive2"
default_prerm
EOF
chmod 755 script/post-install script/post-upgrade script/pre-deinstall

# 4) apk
$SUDO chown -R root:root pkgroot script
$SUDO "$APK" mkpkg \
  --info "name:$PKG" \
  --info "version:$VER" \
  --info "description:CloudDrive2 1.2.7-beta all-in-one: core binary, wwwroot, procd service, LuCI app and zh-cn translation" \
  --info "arch:$ARCH" \
  --info "license:Proprietary" \
  --info "origin:clouddrive2" \
  --info "url:https://www.clouddrive2.com/" \
  --info "maintainer:StephenChowppp" \
  --info "depends:libc luci-base fuse-utils kmod-fuse ca-bundle" \
  --script "post-install:$W/script/post-install" \
  --script "post-upgrade:$W/script/post-upgrade" \
  --script "pre-deinstall:$W/script/pre-deinstall" \
  --files "$W/pkgroot" \
  --output "$W/out/${PKG}_${VER}_${ARCH}.apk"
$SUDO chown -R "$(id -un):$(id -gn)" pkgroot script

# 5) ipk
mkdir -p ipkroot/CONTROL ipkroot/DATA
cp -a pkgroot/. ipkroot/DATA/
rm -rf ipkroot/DATA/lib/apk
ISIZE=$(du -sb ipkroot/DATA | cut -f1)
cat > ipkroot/CONTROL/control <<EOF
Package: $PKG
Version: $VER
Depends: libc, luci-base
Source: clouddrive2
SourceName: $PKG
License: Proprietary
Section: luci
Architecture: $ARCH
Installed-Size: $ISIZE
Maintainer: StephenChowppp
URL: https://www.clouddrive2.com/
Description: CloudDrive2 1.2.7-beta all-in-one: core binary, wwwroot, procd service, LuCI app and zh-cn translation
EOF
cp script/post-install ipkroot/CONTROL/postinst
cp script/pre-deinstall ipkroot/CONTROL/prerm
echo "/etc/config/clouddrive2" > ipkroot/CONTROL/conffiles
chmod 644 ipkroot/CONTROL/control ipkroot/CONTROL/conffiles
chmod 755 ipkroot/CONTROL/postinst ipkroot/CONTROL/prerm
(cd ipkroot/CONTROL && tar --owner=root:0 --group=root:0 --numeric-owner -czf ../control.tar.gz ./control ./conffiles ./postinst ./prerm)
(cd ipkroot/DATA && tar --owner=root:0 --group=root:0 --numeric-owner -czf ../data.tar.gz .)
printf '2.0\n' > ipkroot/debian-binary
(cd ipkroot && tar --owner=root:0 --group=root:0 --numeric-owner -czf "$W/out/${PKG}_${VER}_${ARCH}.ipk" ./debian-binary ./control.tar.gz ./data.tar.gz)
chmod 644 out/*.apk out/*.ipk

sha256sum out/*.apk out/*.ipk
echo BUILD_DONE
