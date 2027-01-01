include $(TOPDIR)/rules.mk

PKG_NAME:=ra80-dual-ab
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0-only

include $(INCLUDE_DIR)/package.mk

define Package/ra80-dual-ab
  SECTION:=base
  CATEGORY:=Base system
  TITLE:=RA80 V2 dual-slot A/B: slot-aware boot guard, trial supervisor, signed OTA updater
  DEPENDS:=@TARGET_qualcommax_ipq50xx +uboot-envtools +usign +ubi-utils +jshn +uclient-fetch
endef

define Build/Compile
endef

# The trust root, unit serial and peer address are deployment inputs and have no
# default: the build fails unless all three are provided, for example
#   RA80_OTA_PUBKEY=/abs/release.pub RA80_OTA_SERIAL=1 RA80_GATEWAY=192.0.2.2 make ...
define Package/ra80-dual-ab/install
	$(CP) ./files/. $(1)/
	# Modes must not depend on the builder's umask or checkout mode.
	find '$(1)' ! -type l -exec chmod go-w {} +
	test -n '$(RA80_OTA_PUBKEY)' -a -n '$(RA80_OTA_SERIAL)' -a -n '$(RA80_GATEWAY)' || \
		{ echo 'ra80-dual-ab: set RA80_OTA_PUBKEY, RA80_OTA_SERIAL and RA80_GATEWAY' >&2; exit 1; }
	python3 -I ./inject-config.py '$(1)' '$(RA80_OTA_PUBKEY)' '$(RA80_OTA_SERIAL)' '$(RA80_GATEWAY)'
endef

$(eval $(call BuildPackage,ra80-dual-ab))
