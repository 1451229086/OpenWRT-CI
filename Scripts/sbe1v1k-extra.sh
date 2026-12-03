#!/bin/bash
#
# SBE1V1K 构建附加脚本
#
# 作用：把两个不在 feeds 里（或需要固定版本）的包装进 OpenWrt 构建树
#   1) luci-theme-vantage  v1.3.0   —— 固定版本，覆盖 feeds 里的同名主题
#   2) luci-app-mlo                  —— 上游只有 apk 产物，这里包装成可编译的包
#
# 调用时机：由 Scripts/Packages.sh 末尾调用，此时工作目录已是构建树根
#           （WRT-CORE.yml 的 Custom Packages 步骤先 cd ./wrt/）
#
# 可用环境变量覆盖：
#   SBE_VANTAGE_TAG   默认 v1.3.0
#   SBE_MLO_BRANCH    默认 main
#
set -euo pipefail

THEME_TAG="${SBE_VANTAGE_TAG:-v1.3.0}"
THEME_REPO="${SBE_VANTAGE_REPO:-https://github.com/anothaDev/luci-theme-vantage.git}"
MLO_BRANCH="${SBE_MLO_BRANCH:-main}"
MLO_REPO="${SBE_MLO_REPO:-https://github.com/Wenjw28/luci-app-mlo.git}"

ROOT="${GITHUB_WORKSPACE:?GITHUB_WORKSPACE 未设置}"

# 保险：确保工作在构建树根（Packages.sh 内部可能切换过目录）
if [ ! -f rules.mk ]; then
	cd "${ROOT}/wrt" 2>/dev/null || {
		echo "[sbe] 错误：当前目录不是 OpenWrt 构建树（找不到 rules.mk）" >&2
		exit 1
	}
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

clone_retry() {
	local repo="$1" ref="$2" dest="$3" i
	for i in 1 2 3; do
		if git clone -q --depth 1 --branch "$ref" "$repo" "$dest" 2>/dev/null; then
			return 0
		fi
		echo "[sbe] clone 失败（第 ${i} 次）：${repo}@${ref}" >&2
		rm -rf "$dest"
		sleep 3
	done
	return 1
}

# ---------------------------------------------------------------- 主题
echo "[sbe] ===== luci-theme-vantage ${THEME_TAG} ====="
clone_retry "$THEME_REPO" "$THEME_TAG" "$TMP/theme"
[ -f "$TMP/theme/luci-theme-vantage/Makefile" ] || {
	echo "[sbe] 错误：上游结构变化，缺少 luci-theme-vantage/Makefile" >&2
	exit 1
}

# feeds 里若有同名主题会与 package/ 冲突，先清掉
rm -rf feeds/luci/themes/luci-theme-vantage
rm -rf package/luci-theme-vantage
cp -a "$TMP/theme/luci-theme-vantage" package/luci-theme-vantage

ACTUAL_VER=$(sed -n 's/^PKG_VERSION:=//p' package/luci-theme-vantage/Makefile | head -n1)
echo "[sbe] 主题已放入 package/luci-theme-vantage（版本 ${ACTUAL_VER:-unknown}）"
[ "$ACTUAL_VER" = "1.3.0" ] \
	|| echo "[sbe] 警告：期望 1.3.0，实际 ${ACTUAL_VER}（上游可能已改 tag）" >&2

# ---------------------------------------------------------------- MLO 插件
echo "[sbe] ===== luci-app-mlo ${MLO_BRANCH} ====="
clone_retry "$MLO_REPO" "$MLO_BRANCH" "$TMP/mlo"
[ -d "$TMP/mlo/files" ] || {
	echo "[sbe] 错误：上游缺少 files/ 安装树" >&2
	exit 1
}

rm -rf package/luci-app-mlo
mkdir -p package/luci-app-mlo
cp -a "$TMP/mlo/files" package/luci-app-mlo/files
cp -a "$ROOT/packages/luci-app-mlo/Makefile" package/luci-app-mlo/Makefile

# 断言关键文件齐全（少一个就是打错包）
for f in \
	package/luci-app-mlo/files/etc/init.d/mlo-guard \
	package/luci-app-mlo/files/usr/bin/mlo-toggle \
	package/luci-app-mlo/files/usr/bin/mlo-boot-guard \
	package/luci-app-mlo/files/usr/bin/mlo-lan-guard \
	package/luci-app-mlo/files/usr/share/luci/menu.d/luci-app-mlo.json \
	package/luci-app-mlo/files/usr/share/rpcd/acl.d/luci-app-mlo.json \
	package/luci-app-mlo/files/www/luci-static/resources/view/mlo/panel.js
do
	[ -f "$f" ] || { echo "[sbe] 错误：缺文件 $f" >&2; exit 1; }
done
grep -q '^PKG_NAME:=luci-app-mlo' package/luci-app-mlo/Makefile || {
	echo "[sbe] 错误：luci-app-mlo Makefile 内容不正确" >&2
	exit 1
}
echo "[sbe] 插件已放入 package/luci-app-mlo"

# ---------------------------------------------------------------- 启动诊断
# 直接落进 base-files/files，进 rootfs，不额外建包。
# 首次开机由 uci-defaults 跑一次，报告写 /root/sbe-bdf-report.txt
echo "[sbe] ===== 启动诊断脚本 ====="
BF=package/base-files/files
mkdir -p "$BF/usr/bin" "$BF/etc/uci-defaults"

cat > "$BF/usr/bin/sbe-bdf-report" <<'SBE_REPORT_EOF'
#!/bin/sh
# SBE1V1K 启动诊断：板级变体 + 法规域 + 逐信道功率
# 用法：sbe-bdf-report [输出文件]
OUT="${1:-/root/sbe-bdf-report.txt}"
[ "$OUT" = "-" ] || exec >"$OUT" 2>&1

echo "=== SBE1V1K 启动诊断  $(date 2>/dev/null) ==="
echo
echo "--- 内核 ---"
uname -a
echo
echo "--- 系统 ---"
cat /tmp/sysinfo/model 2>/dev/null || cat /proc/device-tree/model 2>/dev/null | tr -d '\0'
echo
head -5 /etc/openwrt_release 2>/dev/null
echo
echo "--- [关键] ath12k 板级匹配 ---"
echo "    期望 variant=Askey-SBE1V1K_4（4x4）。出现 _1 或 fallback 即为变体选错。"
dmesg 2>/dev/null | grep -iE 'ath12k.*(variant|board-?id|chip-?id|fallback|failed to fetch)' | tail -30
echo
echo "--- ath12k 固件文件 ---"
ls -l /lib/firmware/ath12k/*/*/ 2>/dev/null
echo
echo "--- [关键] 法规域 ---"
echo "    期望 country CN。为 00/world 时功率被压到 world 上限。"
iw reg get 2>/dev/null
echo
echo "--- 逐信道生效上限（dBm）---"
for phy in $(ls /sys/class/ieee80211 2>/dev/null); do
	echo "[$phy]"
	iw phy "$phy" info 2>/dev/null \
		| grep -E '^[[:space:]]+\* [0-9]+(\.[0-9]+)? MHz \[' \
		| sed 's/^[[:space:]]*/    /'
done
echo
echo "=== 完 ==="
SBE_REPORT_EOF
chmod 755 "$BF/usr/bin/sbe-bdf-report"

cat > "$BF/etc/uci-defaults/99-sbe-bdf-report" <<'SBE_UCI_EOF'
#!/bin/sh
# 首次开机跑一次，报告落盘，之后本脚本自动删除
sbe-bdf-report /root/sbe-bdf-report.txt
logger -t sbe-bdf "启动诊断已写入 /root/sbe-bdf-report.txt"
exit 0
SBE_UCI_EOF
chmod 755 "$BF/etc/uci-defaults/99-sbe-bdf-report"

echo "[sbe] 已安装 /usr/bin/sbe-bdf-report 与首次开机钩子"
echo "[sbe] 查看方式：cat /root/sbe-bdf-report.txt   或   sbe-bdf-report -"

# package/ 下的新包会被 make 自动扫描收录，无需额外 feeds 操作
echo "[sbe] 附加包安装完成"
