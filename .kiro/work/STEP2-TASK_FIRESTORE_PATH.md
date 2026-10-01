# [STEP 2] — Firestore Path Fix (Kotlin Sync)

| | |
|---|---|
| **Step / Task** | Step 2 / Firestore path fix |
| **ቀን** | 2026-10-01 |
| **ሁኔታ** | 📋 ኮድ ተጽፏል ብቻ — አልተፈተነም |
| **የሰራው** | Claude (Kiro) |

---

## 1. የተሰራው — በቀላል ቋንቋ

የ Kotlin background service የሚልከው ክፍያ ወደ **ትክክለኛው Firestore ቦታ** እንዲሄድ ተስተካክሏል። በፊት `paymentEvents/{id}` በሚል የተሳሳተ ቦታ ላይ ይጽፍ ነበር። አሁን `businesses/{businessId}/paymentEvents/{referenceId}` በሚል ትክክለኛ ጎዳና ላይ ይጽፋል። እንዲሁም የ Firestore ጊዜን በትክክል ይጠቀማል (`Timestamp`) እና ባዶ catch የነበረውን ተወግዶ log ተጨምሯል።

## 2. ለምን አስፈለገ

Firestore path የተሳሳተ ከሆነ ክፍያው ይገባል ግን በ dashboard **አይታይም**። ባለቤቱ ክፍያ ሲፈልግ የሚፈልግበት ቦታ (subcollection) ባዶ ይሆናል።

---

## 3. 📁 የተነኩ ፋይሎች

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncManager.kt` | • collection path → `businesses/{businessId}/paymentEvents/` (ከ top-level ተቀየረ)<br>• field ስሞች → `eventId` `provider` (ከ `event_id` `payment_provider` ተቀየረ)<br>• `createdAt` → `Timestamp.now()` (ከ ISO 8601 string)<br>• ባዶ `catch (e: Exception) {}` ተወገደ → `Log.e()` ተጨመረ |
| `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncWorker.kt` | • path ከ const `COLLECTION_NAME` ነበር — ተስተካክሎ manager ውስጥ በአንድ ቦታ ብቻ ተገለጸ |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncManager.kt`
2. `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncWorker.kt`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | **ምንም** — ህግ 14 (flutter test/build/gradle አትስራ) ስለሆነ አልተፈተነም |
| 📋 **ኮድ ተጽፏል ብቻ** | • Path fix<br>• Field ስሞች<br>• Timestamp type<br>• Empty catch removal |
| 🧪 **ባለቤቱ የሚሞክረው** | **በስልክ ላይ:**<br>1. Foreground SMS ይላክ (Telebirr ወይም CBE sim)<br>2. App notification listener permission እንዳለው አረጋግጥ<br>3. Firebase Console ክፈት → Firestore → `businesses/{ቢዝነስ-ID}/paymentEvents/` ያስስ<br>4. አዲሱ doc እዚያ መታየቱን አረጋግጥ — NOT በ top-level `paymentEvents/`<br>5. Owner dashboard ክፈት — አዲሱ ክፍያ መታየቱን አረጋግጥ<br><br>**ከ logcat:**<br>`adb logcat -s PaybirrSync:*` — "FirestoreSyncManager: Upload successful" መታየቱን አረጋግጥ |

---

## 5. 💎 Premium ማረጋገጫ ([`PREMIUM_SPEC.md`](../PREMIUM_SPEC.md) §8)

- [x] የትኞቹን entitlements ያነባል? → **ምንም** (sync path premium አያስፈልግም)
- [x] ቋሚ ቁጥር የለም? → **የለም** (path businessId ከ payload)
- [x] `firestore.rules` ተዘምኗል? → **አልተነካም** (collection path ብቻ ተቀይሯል፣ ደህንነት ጉዳይ የለም)
- [x] Test አለ? → **የለም**

---

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ ([`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §6.1.1)

- [x] background callback try/catch? → **✅ ነበር** — `uploadPaymentEvent()` ውስጥ try/catch አለው
- [x] ባዶ catch የለም? → **✅ አሁን** — ባዶ `catch (e: Exception) {}` ተወግዶ `Log.e("PaybirrSync", "Upload failed: $e", e)` ተጨምሯል
- [x] fail closed? → **✅ ተጠብቋል** — error ሲሆን false ይመለሳል፣ queue ውስጥ ይቀራል (እንደገና ይሞክራል)
- [x] UI thread ላይ ከባድ ስራ የለም? → **✅** — `FirestoreSyncWorker` WorkManager background thread ነው
- [x] query LIMIT + pagination? → **✅** — query የለም (write ብቻ)

---

## 7. ⚠️ ያልተሰራ / የቀረ

**ምንም የለም** — task-ቱ የተሰራው path fix ብቻ ስለሆነ።

---

## 8. 🐛 የተገኘ ግን ያልተነካ

> ከወሰን ውጭ ስለሆነ አልተነካም። `PROGRESS.md` ላይ ተመዝግቧል።

| ችግር | የት | ደረጃ |
|---|---|---|
| **Dashboard payment_messages_service.dart የተሳሳተ ቦታ ያነባል** | `lib/services/payment_messages_service.dart:43`<br>`collection('paymentEvents')` ይላል — subcollection (`businesses/{id}/paymentEvents`) ሊሆን ይገባል | 🔴 P0 |
| **`todayEventCount` ማንም አይጨምርም** | Server-side 20/50 ገደብ የሚሰራበት field ነው — ግን Kotlin sync ውስጥ አይገለጽም | 🔴 P0 |

---

## 9. ➡️ ቀጣዩ ስራ

**በ MASTER_GUIDE §5 መሰረት:**  
Step 2 — **Dashboard payment service ትክክለኛ ቦታ ሊያነብ** (payment_messages_service.dart fix) ወይም **Step 2 foreground SMS → Firestore regression test** (በስልክ ላይ መፈተን).

---

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **Firestore subcollection** | ከ collection ውስጥ ያለ collection። ለምሳሌ `businesses/123/paymentEvents/456` — "123" በሚባል ቢዝነስ ውስጥ "456" የሚባል ክፍያ። እያንዳንዱ ቢዝነስ የራሱ ክፍያዎች ይኖሩታል። | Kotlin sync ወደ `businesses/{id}/paymentEvents/{ref}` ይጽፋል — top-level `paymentEvents/` አይደለም። |
| **Timestamp** | የ Firestore የጊዜ አይነት። `Timestamp.now()` የአሁኑን ጊዜ ይመዘግባል። `"2026-10-01T..."` string ሊሆን አይችልም። | `createdAt: Timestamp.now()` ተጨምሯል — ለ Firestore query sorting መልካም ድርጊት። |
| **Log.e()** | Android error log. crash ሳይቆም ችግሩን `logcat` ላይ ያሳያል። `Log.e("Tag", "message", exception)` — tag ለማጣራት ይረዳል። | ባዶ catch ተወግዶ `Log.e("PaybirrSync", "Upload failed: $e", e)` ተጨምሯል። |

- [x] አዲስ ቃላት በ [`GLOSSARY.md`](../GLOSSARY.md) ላይ ይጨመሩ (ካሉ) — **የሉም** (subcollection/Timestamp/Log ቀደም ብለው ይገለጻሉ ይሆናል)

---

**✔️ ከመዝጋት በፊት፦**
- [ ] `MASTER_GUIDE.md` §5 — checkbox `[x]` + ሊንክ ተጨምሯል
- [ ] `PROGRESS.md` — አንድ ረድፍ ተጨምሯል
- [ ] `GLOSSARY.md` — የለም (ቃላቱ በጣም መሰረታዊ ናቸው)
