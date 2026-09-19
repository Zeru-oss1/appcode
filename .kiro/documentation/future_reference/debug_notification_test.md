# Debug Notification Test

## Problem
Telebirr SMS (sender "127") እየደረሰ ነው ግን app ውስጥ አልታየም።

## Current Status
- ✅ Background service እየሰራ ነው (WakeLock logs visible)
- ❌ Notification queue ባዶ ነው (no parsing happening)
- ❌ Firebase ላይ data የለም

## Hypothesis
የእርስዎ SMS app package name በ TRUSTED_SMS_PACKAGES list ውስጥ የለም።

## Testing Steps

### Step 1: የእርስዎን SMS app package name ያግኙ

በስልክ terminal ውስጥ:
```bash
adb shell dumpsys notification --noredact | grep -A 20 "127"
```

ወይም በቀላሉ የሚመጣውን SMS notification ላይ ጠቅ በማድረግ package name ማየት ይችላሉ።

### Step 2: Add temporary logging

እኔ debug log እጨምራለሁ በ Kotlin file ውስጥ የሚያሳይ:
- የደረሰው package name
- የ sender ID
- ለምን እየተሰረዘ ነው

## Expected Fix

የእርስዎ SMS app package (probably from Ethio Telecom or device manufacturer) ወደ TRUSTED_SMS_PACKAGES list መጨመር።

