# Forcefully enable Advanced Battery Information
# SM-A346x is known to support this feature so enable it

# https://cs.android.com/android/platform/superproject/+/android-latest-release:packages/apps/Settings/src/com/android/settings/core/BasePreferenceController.java
# 0x0 = SUPPORTED
# 0x3 = UNSUPPORTED ON DEVICE

# Always enable BatteryRegulatoryPreferenceController across all a34x variants (SM-A346B/M/E/0)
SMALI_PATCH "system" "system/priv-app/SecSettings/SecSettings.apk" \
    "smali_classes4/com/samsung/android/settings/deviceinfo/batteryinfo/BatteryRegulatoryPreferenceController.smali" "return" \
    "getAvailabilityStatus()I" \
    "0x0"

# Note: SMALI_PATCH "replace" only accepts one <value> <replacement> pair.
# To support SM-A346M/E/0 in onCreateOptionsMenu as well, use a unified .patch
# on SecBatteryInfoFragment.smali instead of appending extra model arguments.
SMALI_PATCH "system" "system/priv-app/SecSettings/SecSettings.apk" \
    "smali_classes4/com/samsung/android/settings/deviceinfo/batteryinfo/SecBatteryInfoFragment.smali" "replace" \
    "onCreateOptionsMenu(Landroid/view/Menu;Landroid/view/MenuInflater;)V" \
    "ro.product.model" "ro.boot.em.model"

SMALI_PATCH "system" "system/priv-app/SecSettings/SecSettings.apk" \
    "smali_classes4/com/samsung/android/settings/deviceinfo/batteryinfo/SecBatteryInfoFragment.smali" "replace" \
    "onCreateOptionsMenu(Landroid/view/Menu;Landroid/view/MenuInflater;)V" \
    "SM-A236B" "SM-A346B"
