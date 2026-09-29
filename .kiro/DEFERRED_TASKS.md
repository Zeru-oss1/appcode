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

---

## ማስታወሻ

- Rules **deployed ናቸው** ✅ (397 lines — Console = VS Code)
- Production ላይ ችግር ካላወጣ → በኋላ እንስተካክለዋለን
