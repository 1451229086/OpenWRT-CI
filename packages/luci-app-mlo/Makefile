#
# luci-app-mlo - Wi-Fi 7 MLO one-click toggle
#
# 包装自 https://github.com/Wenjw28/luci-app-mlo (GPL-2.0)
# 该上游只提供 apk 打包脚本，没有 OpenWrt package Makefile，
# 这里按它的 files/ 安装树逐个落位，使其可直接编入固件。
#
# 依赖说明：
#   luci-base        - LuCI 前端
#   rpcd-mod-file    - ACL 里 "file": { "exec" } 需要此模块
#   wpad-openssl     - 提供 hostapd 2.12+，mld_ap=1 的前提
#
include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-mlo
PKG_VERSION:=1.0.4
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=Wenjw28

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-mlo
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Wi-Fi 7 MLO one-click toggle
  PKGARCH:=all
  DEPENDS:=+luci-base +rpcd-mod-file +wpad-openssl
endef

define Package/luci-app-mlo/description
  One-click MLO (Wi-Fi 7 multi-link operation) toggle with a LuCI page.
  Merges 2.4G/5G into a single AP MLD; includes config snapshot/rollback,
  a boot guard that reverts to dual AP if no wireless interface appears
  within 150 seconds, and a LAN device-name self-heal guard.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files $(PKG_BUILD_DIR)/
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/luci-app-mlo/install
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/files/etc/init.d/mlo-guard $(1)/etc/init.d/mlo-guard

	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/files/usr/bin/mlo-toggle $(1)/usr/bin/mlo-toggle
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/files/usr/bin/mlo-boot-guard $(1)/usr/bin/mlo-boot-guard
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/files/usr/bin/mlo-lan-guard $(1)/usr/bin/mlo-lan-guard

	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/usr/share/luci/menu.d/luci-app-mlo.json \
		$(1)/usr/share/luci/menu.d/luci-app-mlo.json

	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/usr/share/rpcd/acl.d/luci-app-mlo.json \
		$(1)/usr/share/rpcd/acl.d/luci-app-mlo.json

	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/mlo
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/files/www/luci-static/resources/view/mlo/panel.js \
		$(1)/www/luci-static/resources/view/mlo/panel.js
endef

define Package/luci-app-mlo/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
}
exit 0
endef

$(eval $(call BuildPackage,luci-app-mlo))
