# PayBirr — የተዘለሉ ስራዎች

> **ዓላማ:** አሁን ያልሰራናቸው፣ ለመጨረሻ የተዘገቡ tasks መዝገብ  
> **የተፈጠረ:** 2026-09-27

---

## የተዘለሉ (2026-09-27 Session)

### 1. Gradle Timeout + APK Build
**የት:** MASTER_GUIDE §5.2 — Step 1, ስራ 1–2 (መስመር 452–453)  
**ምክንያት:** ጊዜ ይወስዳል — መጨረሻ ላይ (Step 5 በኋላ) እንሰራለን  
**ምን መደረግ አለበት:**
- `android/gradle.properties` heap memory ማሻሻል
- `flutter build apk --debug`

### 2. Firestore Rules Playground Test
**የት:** MASTER_GUIDE §5.2 — Step 1, ስራ 4 (መስመር 456)  
**ምክንያት:** Simulator error (line 244 null value error)  
**ምን መደረግ አለበት:**
- `firestore.rules` line 244 አካባቢ null check
- 3 ፈተናዎች: Owner allow / Employee deny / Cross-business deny

### 3. Background Crash-Loop — Full Worker Verification

**የት:** MASTER_GUIDE §5.3 — Step 2, የመጀመሪያው checklist  
**ሁኔታ:** ⏸️ Paused — current build ላይ crash አልተደገመም  
**የተረጋገጠ:** NotificationListenerService በ13 ደቂቃ logcat window ሲሠራ ታይቷል፤ FATAL EXCEPTION የለም  
**ያልተረጋገጠ:** FirestoreSyncWorker schedule/getForegroundInfo/doWork path  
**ምክንያት:** Test account የowner + businessId startup path አልደረሰም፤ worker አልተነሳም  
**መመለሻ ሁኔታ:** Crash ተመልሶ ከመጣ ወይም valid owner/businessId account ሲኖር worker path ይፈተናል  
**ማስረጃ:** crash.txt ባዶ፤ full-logcat.txt ውስጥ current-build background FATAL EXCEPTION የለም

---

## ማስታወሻ

- Rules **deployed ናቸው** ✅ (397 lines — Console = VS Code)
- Production ላይ ችግር ካላወጣ → በኋላ እንስተካክለዋለን
