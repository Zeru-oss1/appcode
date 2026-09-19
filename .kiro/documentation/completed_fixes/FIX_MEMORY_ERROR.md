# 🔴 Memory Error Fix

## Problem
```
error='The paging file is too small for this operation to complete'
There is insufficient memory for the Java Runtime Environment to continue.
```

## Root Cause
Gradle + Flutter + Dart compiler need **~4-6 GB RAM** total.
Your system's page file (virtual memory) is too small.

## Solution 1: Increase Page File (Recommended)

### Steps:
1. **Open System Properties:**
   - Press `Win + Pause/Break`
   - Or: `Control Panel → System → Advanced system settings`

2. **Advanced → Performance Settings:**
   - Click "Settings" under Performance
   - Go to "Advanced" tab
   - Click "Change" under Virtual Memory

3. **Configure Page File:**
   - Uncheck "Automatically manage paging file size"
   - Select C: drive
   - Choose "Custom size"
   - **Initial size:** 4096 MB (4 GB)
   - **Maximum size:** 8192 MB (8 GB)
   - Click "Set" then "OK"

4. **Restart Computer** (required!)

## Solution 2: Reduce Gradle Memory (Temporary)

በ `android/gradle.properties` ውስጥ ይህን ያክሉ:

```properties
org.gradle.jvmargs=-Xmx2048m -XX:MaxPermSize=512m -XX:+HeapDumpOnOutOfMemoryError
org.gradle.daemon=false
```

Then rebuild:
```bash
cd android
.\gradlew clean
.\gradlew assembleDebug
```

## Solution 3: Close Other Programs

Build ከማድረግ በፊት:
- ✅ Close Chrome/Edge browsers
- ✅ Close Android Studio if open
- ✅ Close other heavy apps
- ✅ Restart computer (free RAM)

## Solution 4: Use Pre-built APK (Quick Test)

የቀድሞ APK ካለ በስልክ ላይ:
```bash
# Kotlin changes only affect the SERVICE
# Old APK + restart service = new behavior

adb shell am force-stop com.example.paybirr
adb shell am start -n com.example.paybirr/.MainActivity
```

## After Fixing

```powershell
cd c:\Users\DELL\Desktop\app\paybirr
flutter run
```

