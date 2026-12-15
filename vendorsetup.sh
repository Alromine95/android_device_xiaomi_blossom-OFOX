#
# Copyright (C) 2023 The OrangeFox Recovery Project
#
# SPDX-License-Identifier: Apache-2.0
#

FDEVICE="blossom"

fox_get_target_device() {
local chkdev=$(echo "$BASH_SOURCE" | grep -w $FDEVICE)
	if [ -n "$chkdev" ]; then
		AERA_BUILD_DEVICE="$FDEVICE"
	else
		chkdev=$(set | grep BASH_ARGV | grep -w $FDEVICE)
		[ -n "$chkdev" ] && AERA_BUILD_DEVICE="$FDEVICE"
	fi
}

if [ -z "$1" -a -z "$AERA_BUILD_DEVICE" ]; then
	fox_get_target_device
fi

if [ "$1" = "$FDEVICE" -o "$AERA_BUILD_DEVICE" = "$FDEVICE" ]; then
	export AERA_DEFAULT_LANGUAGE="en"
	export LC_ALL="C"
	export ALLOW_MISSING_DEPENDENCIES=true

	export AERA_USE_GREEN_LED=0
	export AERA_ENABLE_WLAN=1
	export AERA_USE_NANO_EDITOR=1
	export AERA_ENABLE_APP_MANAGER=1
	export AERA_RECOVERY_SYSTEM_PARTITION="/dev/block/mapper/system"
	export AERA_RECOVERY_VENDOR_PARTITION="/dev/block/mapper/vendor"
	export AERA_USE_MAGISKBOOT_FOR_ALL_PATCHES=1
	export AERA_DONT_PATCH_ENCRYPTED_DEVICE=1
	export AERA_NO_TREBLE_COMPATIBILITY_CHECK=1
	export AERA_NO_MIUI_PATCH_WARNING=1
	export AERA_USE_BASH_SHELL=1
	export AERA_ASH_IS_BASH=1
	export AERA_USE_TAR_BINARY=1
	export AERA_USE_SED_BINARY=1
	export AERA_USE_XZ_UTILS=1
	export AERA_ENABLE_LPTOOLS=1
	export AERA_QUICK_BACKUP_LIST="/boot;/data;"
	export AERA_PATCH_AVB20=1
	export AERA_BUGGED_AOSP_ARB_WORKAROUND="1616300800"; # Sun 21 Mar 04:26:40 GMT 2021

	# OTA
	export AERA_KEEP_DM_VERITY=1
	export AERA_SUPPORT_ALL_BLOCK_OTA_UPDATES=1
	export AERA_FIX_OTA_UPDATE_MANUAL_FLASH_ERROR=1
	export AERA_DISABLE_MIUI_OTA_BY_DEFAULT=1

	# Decryption (beanpod uses Keymaster 4.0)
	export AERA_DEFAULT_KEYMASTER_VERSION=4.0

	# try to prevent potential data format errors
	export AERA_UNBIND_SDCARD_F2FS=1

	# R11.1 Settings
	export AERA_MAINTAINER_PATCH_VERSION="1"
	export AERA_MAINTAINER="Qbhi"

	# Screen Settings
	export AERA_SCREEN_H=2400
	export AERA_STATUS_H=107
	export AERA_STATUS_INDENT_LEFT=64
	export AERA_STATUS_INDENT_RIGHT=64
	export AERA_CLOCK_POS=1
	export AERA_ALLOW_DISABLE_NAVBAR=0

	# MediaTek
	export AERA_RECOVERY_INSTALL_PARTITION="/dev/block/platform/bootdevice/by-name/recovery"
	export AERA_RECOVERY_BOOT_PARTITION="/dev/block/platform/bootdevice/by-name/boot"

	# Asserts
	export AERA_TARGET_DEVICES="angelica,angelicain,angelican,blossom,cattail,dandelion"
	export TARGET_DEVICE_ALT="angelica,angelican,angelicain,cattail,dandelion"


	# maximum permissible splash image size (in kilobytes); do *NOT* increase!
	export AERA_SPLASH_MAX_SIZE=130

	# let's see what are our build VARs
	if [ -n "$AERA_BUILD_LOG_FILE" -a -f "$AERA_BUILD_LOG_FILE" ]; then
		export | grep "FOX" >> $AERA_BUILD_LOG_FILE
		export | grep "AERA_" >> $AERA_BUILD_LOG_FILE
		export | grep "TARGET_" >> $AERA_BUILD_LOG_FILE
		export | grep "TW_" >> $AERA_BUILD_LOG_FILE
	fi

else
	if [ -z "$AERA_BUILD_DEVICE" -a -z "$BASH_SOURCE" ]; then
		echo "I: This script requires bash. Not processing the $FDEVICE $(basename $0)"
	fi
fi
