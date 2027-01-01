include $(TOPDIR)/rules.mk

PKG_NAME:=ra80-v2-no-upgrade
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0-only

include $(INCLUDE_DIR)/package.mk

define Package/ra80-v2-no-upgrade
  SECTION:=base
  CATEGORY:=Base system
  TITLE:=Disable firmware upgrades in RA80 V2 candidate images
  DEPENDS:=@TARGET_qualcommax_ipq50xx
endef

define Build/Compile
endef

define Package/ra80-v2-no-upgrade/install
	$(INSTALL_DIR) $(1)/lib/upgrade
	$(INSTALL_DATA) ./files/ra80-v2-no-upgrade $(1)/lib/upgrade/ra80-v2-no-upgrade
endef

$(eval $(call BuildPackage,ra80-v2-no-upgrade))