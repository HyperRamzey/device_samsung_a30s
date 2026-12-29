DEVICE_PATH := device/samsung/a30s

# Fingerprint
$(call soong_config_set,surfaceflinger,udfps_lib,//hardware/samsung/fingerprint:libudfps_extension.samsung)
$(call soong_config_set,samsungUdfpsVars,dim_layer_zorder,0x20000001u)
BOARD_UDFPS_DIM_LAYER_ZORDER := 0x20000001u

# Inherit common board flags
include device/samsung/exynos7885-common/BoardConfigCommon.mk

# Asserts
TARGET_OTA_ASSERT_DEVICE := a30s,a30sdd

# Display
TARGET_SCREEN_DENSITY := 280

# Kernel
# Kernel cmdline — REQUIRED: first_stage init locates fstab.${hardware} and
# init.${hardware}.rc via androidboot.hardware. Known-good TWRP/OrangeFox and stock
# images all carry this; our mkbootimg images had an empty cmdline field (bootloop).
# build/make passes BOARD_KERNEL_CMDLINE to mkbootimg through
# INTERNAL_BOOTIMAGE_ARGS; repeating it in BOARD_MKBOOTIMG_ARGS only duplicated it.
BOARD_KERNEL_CMDLINE := androidboot.hardware=exynos7904 psi=1

TARGET_KERNEL_CONFIG := full/exynos7885-a30s_defconfig
# Use prebuilt AOSP clang for host tools (Debian/Arch gcc errors on implicit decls in 4.4 scripts;
# Neutron Clang 24 builds the kernel itself, while host tools stay on crDroid's active AOSP Clang
# target because Neutron segfaults host binaries against the glibc-2.17 sysroot).
# Portable: native Arch exports TARGET_KERNEL_CLANG_PATH=/mnt/aosp/toolchains/neutron-clang-24
# from hm_mod/lib/derp_env.sh; without it this falls back to $(HOME)/toolchains (the WSL layout).
# Append (+=) rather than clobbering BoardConfigCommon.mk's OBJCOPY/OBJDUMP/NM/AR flags.
TARGET_KERNEL_CLANG_PATH ?= $(HOME)/toolchains
_A30S_AOSP_CLANG_VER := $(or $(LLVM_AOSP_PREBUILTS_VERSION),clang-r563880c)
TARGET_KERNEL_ADDITIONAL_FLAGS += HOSTCC=$(shell pwd)/prebuilts/clang/host/linux-x86/$(_A30S_AOSP_CLANG_VER)/bin/clang HOSTCXX=$(shell pwd)/prebuilts/clang/host/linux-x86/$(_A30S_AOSP_CLANG_VER)/bin/clang++ STRIP=$(shell pwd)/prebuilts/clang/host/linux-x86/$(_A30S_AOSP_CLANG_VER)/bin/llvm-strip

# Partitions
#
# BOARD_SYSTEMIMAGE_PARTITION_SIZE is the hard cap build/make asserts the
# system image against (assert-max-image-size, build/make/core/Makefile), so
# it must describe the partition table the build will actually be flashed
# onto, not an artifact that is merely shipped.
#
# Live layout, measured 2026-11-30 on the booted device as root:
#     adb -s RF8M834JT4D shell 'su -c "blockdev --getsize64 /dev/block/by-name/system"'
#     -> 2600468480
#   by-name/system -> /dev/block/mmcblk0p25; 2600468480 / 512 = 5079040
#   sectors = 2480 MiB. docs/40-DEVICE-INVARIANTS.md re-measured the same
#   value twice; docs/60-WORKSTREAMS.md:25 records the ODIN restore to this
#   stock geometry and the v12.13 build + full flash on it.
#   p25 system = 2,600,468,480 B (2480 MiB)
#   p26 vendor =   268,435,456 B ( 256 MiB)
#
# The 2026-11-15 repartitioner (hm_mod/erofs_repart_zip/repart_eroefs.sh,
# T25/TE25/SZ25 = 2900 MiB; shipped as erofs_repartitioner_a30s_swap1536.zip
# in v0.8.0 and v0.8.1) has NOT been applied to this device. It is the
# CONDITIONAL target, not the current one: 3,040,870,400 B (2900 MiB =
# 5,939,200 sectors), which dcf37cf committed as this cap on 2026-11-19.
# Bump this value to 3040870400 ONLY together with actually flashing that
# repartitioner zip, then verify the live device with
# `blockdev --getsize64 /dev/block/by-name/system` -> 3040870400.
#
# EROFS images are content-sized: the current testing image is 2,061,148,588 B
# and the staged GApps image 2,486,620,160 B, so both fit the live 2480 MiB
# partition. The GApps one leaves only 113,848,320 B (~108.6 MiB) of headroom,
# below the repartitioner's own 500 MiB update margin - that is why the
# repartitioner exists.
#
# do_flash_full.sh:162-176 refuses to write an image larger than the live
# partition, so a too-large cap is fail-closed, not fatal; the cap should
# still describe the device this tree builds and flashes.
#
# The tree was re-imported on 2026-10-22 with 4194304000/645922816; those
# values cannot flash (the ext4 images they produce are 3.0 GiB/277 MiB,
# larger than the partitions). FIX: build system and vendor as EROFS (as this
# tree did before the re-import, commit "BoardConfigCommon: build system and
# vendor images as erofs", 2026-10-08). EROFS output is content-sized and
# compressed:
#   Oct-13 image: system 2,074,411,008 B (506,448 blocks), vendor 155,131,904 B
# The 4.4 kernel has CONFIG_EROFS_FS(_ZIP)=y and supports the LZ4 0padding
# format that the default BOARD_EROFS_COMPRESSOR (lz4hc,9) emits;
# fstab.exynos7904 already carries both the ext4 and erofs lines.
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 55574528
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 2600468480
BOARD_CACHEIMAGE_PARTITION_SIZE := 209715200
BOARD_VENDORIMAGE_PARTITION_SIZE   := 268435456

# Properties
TARGET_VENDOR_PROP += $(DEVICE_PATH)/vendor.prop

# SPL
VENDOR_SECURITY_PATCH := 2021-11-01

# Touch HAL: a30s firmware supports glove_mode AND hover_enable (stylus),
# so the HAL registers IGloveMode + IStylusMode; declare both (the common
# else-branch manifest only declares IGloveMode, which makes A16
# servicemanager reject the IStylusMode registration and crash-loops the HAL).
# Replace the common else-branch manifest_touch.xml (IGloveMode-only) with the
# a30s-specific one (IGloveMode + IStylusMode + ITouchscreenGesture) - the firmware
# cmd_list supports all three and A16 servicemanager rejects undeclared interfaces.
DEVICE_MANIFEST_FILE := $(filter-out $(COMMON_PATH)/manifest_touch.xml,$(DEVICE_MANIFEST_FILE))
DEVICE_MANIFEST_FILE += $(DEVICE_PATH)/manifest_touch_a30s.xml

# GitHub issue #6 follow-up (2026-11-19): expose the zram/PSI/swaps counters to
# adb shell on the TESTING product only.  SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS is a
# board variable (soong reads it from the BoardConfigs, not from the product
# .mk files), so the testing gate lives here; TARGET_PRODUCT is set before the
# board config is evaluated, and hm_mod/build_variants.sh --check feeds the
# same TARGET_PRODUCT to soong_ui, so the check sees exactly what the build
# sees.  Release and gapps policy never contain that directory -- for them
# sepolicy_neverallows passing is also proof of NON-exposure.
ifeq ($(TARGET_PRODUCT),lineage_a30s_testing)
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/samsung/exynos7885-common/sepolicy-testing
endif
