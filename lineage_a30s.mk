# Copyright (C) 2025 The LineageOS Project
# SPDX-License-Identifier: Apache-2.0

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/product_launched_with_p.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# GitHub issue #12: build/make/target/product/non_ab_device.mk has exactly one
# effect, `PRODUCT_PACKAGES += applypatch`, and applypatch is the only module that
# installs vendor_flash_recovery.rc. That rc's
# `on property:persist.vendor.recovery_update=true` trigger makes init run
# install-recovery.sh, which writes /vendor/etc/recovery.img over OrangeFox on
# first boot (measured 2026-12-10 on the 2026-11-20 zips). So this product does not
# inherit non_ab_device.mk. A `PRODUCT_PACKAGES := $(filter-out applypatch,...)`
# here cannot do that: inherit-product stores only @inherit: tags in the variable
# while this makefile is evaluated and expands them afterwards, so the filter never
# sees the inherited word (measured 2026-12-10 with the tree's own ckati). The rc
# is emptied too (bootable/deprecated-ota/applypatch/vendor_flash_recovery.rc),
# and hm_mod/gate_vendor_recovery.sh asserts the result on the staged vendor image.

# Security / ADB authentication policy (GitHub issues #2, #10):
#
# Leave WITH_ADB_INSECURE unset for ALL products (both release and testing) so
# vendor/lineage/config/common.mk enforces ro.adb.secure=1 everywhere. A public
# testing build with ro.adb.secure=0 + service.adb.root=1 would grant any USB host
# a root shell with no RSA prompt.
#
# For authenticated early root diagnostics, lineage_a30s_testing.mk sets
# DERP_TESTING := 1 (gating zzz-early-adb.rc in exynos7885-common.mk), clears
# PRODUCT_NOT_DEBUGGABLE_IN_USERDEBUG after inherit (so ro.debuggable=1 stays on
# in userdebug), and sets service.adb.root=1. Testers pre-authorize their host
# public key into /data/misc/adb/adb_keys from OrangeFox before first boot.

# Mali-G71 MP2: background blur makes the notification shade janky (upstream
# issue #7). Read by vendor/lineage/config/crdroid.mk, so set before the inherit.
TARGET_SUPPORTS_BLUR := false

# Inherit LineageOS common device config
PRODUCT_NO_CAMERA := true

$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Inherit device configuration
$(call inherit-product, device/samsung/a30s/device.mk)

# Device identifier. This must come after all inclusions
PRODUCT_DEVICE := a30s
PRODUCT_NAME := lineage_a30s

# OTA: the clean build updates from a30s.json. Testing and GApps inherit this line and
# PREPEND their own overlay directory, because the first entry in the make list has
# priority in aapt2's overlay merge (see lineage_a30s_testing.mk for the ordering
# evidence). The URL used to sit in the shared overlay-lineage/, so every product
# polled a30s.json; hm_mod/gate_ota_channel.sh asserts the URL in the built Updater.apk.
DEVICE_PACKAGE_OVERLAYS += $(LOCAL_PATH)/overlay-lineage-release

PRODUCT_MODEL := SM-A307F
PRODUCT_BRAND := samsung
PRODUCT_MANUFACTURER := samsung

# PRODUCT_ADB_KEYS must stay unset on release builds: it ships the
# build host's public key as /product/etc/security/adb_keys (symlinked to
# /adb_keys), which authorizes that host for adb shell on every device
# running this build with no RSA confirmation prompt. Removed for the
# public release (GitHub issue #2); adbd loads user keys from
# /data/misc/adb/adb_keys instead.

PRODUCT_GMS_CLIENTID_BASE := android-samsung

PRODUCT_BUILD_PROP_OVERRIDES += \
    BuildDesc="a30sxx-user 11 RP1A.200720.012 A307FNXXU4CWH7 release-keys" \
    BuildFingerprint=samsung/a30sxx/a30s:11/RP1A.200720.012/A307FNXXU4CWH7:user/release-keys
PRODUCT_PACKAGES += AGC GooglePhotosGalleryOverlay

# Stock Gallery is not shipped on this device: Google Photos is the photos/gallery
# app (installed at first boot by derp-gphotos-install.rc, see device.mk and
# docs/projects/PHOTOS-APP.md). Gallery2 was dropped from
# vendor/lineage/config/common_mobile.mk (5f3920e); the other source,
# build/make/target/product/handheld_product.mk, adds it only when LINEAGE_BUILD is
# empty, which breakfast does not leave on this tree. A PRODUCT_PACKAGES filter
# cannot remove an inherited package (same @inherit: mechanism as the applypatch
# note above; measured 2026-10-31 in out/soong/installs-lineage_a30s.mk and
# 2026-12-10 with ckati), so there is none. Re-check the vendor edit after a
# `repo sync`: docs/45-FORK-UPSTREAM-MERGES.md.

