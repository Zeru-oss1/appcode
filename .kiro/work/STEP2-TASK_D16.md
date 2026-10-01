# [STEP 2] — D16 Dashboard Service Fix (payment_messages_service.dart)

| | |
|---|---|
| **Step / Task** | Step 2 / D16 — Dashboard subcollection path fix |
| **ቀን** | 2026-10-01 |
| **ሁኔታ** | 📋 ኮድ ተጽፏል ብቻ — አልተፈተነም |
| **የሰራው** | Antigravity (AI) |

---

## 1. የተሰራው — በቀላል ቋንቋ

የ Flutter dashboard (ባለቤቱ ክፍያ የሚያይበት ማያ ገጽ) ወደ **ትክክለኛው Firestore ቦታ** እንዲያዳምጥ ተቀይሯል።
በፊት `payment_events` (top-level) ያነብ ነበር — ምንም ክፍያ ቢገባ ዳሽቦርዱ ዘወትር ባዶ ይሆን ነበር።
አሁን `businesses/{businessId}/paymentEvents` (subcollection) ያዳምጣል — የ Kotlin sync ከሚጽፍበት ቦታ ጋር ይዛመዳል።

---

## 2. ለምን አስፈለገ

- Kotlin background service ወደ `businesses/{businessId}/paymentEvents` ይጽፋል (Step 2 Firestore path fix)
- Flutter dashboard `payment_events` (top-level) ያነብ ነበር → **ሁሉም ክፍያ ይጠፋ ነበር**
- D2 ውሳኔ + Rule 18 subcollection ይፈልጋሉ — ሁለቱ ወደ አንድ ቦታ ካልጣቁ ምርቱ ሊሰራ አይችልም

---

## 3. 📁 የተነኩ ፋይሎች

### ✏️ ተቀየረ

| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/services/payment_messages_service.dart` | • collection path → `businesses/{businessId}/paymentEvents` (ከ top-level `payment_events` ተቀየረ)<br>• `_listenToFirestore()` → `init(String businessId)` method ሆነ<br>• constructor ውስጥ auto-listen ቆሟል<br>• `_currentBusinessId` field ተጨመረ (idempotent, no-op re-init)<br>• businessId ባዶ ሲሆን fail-closed: empty list emit<br>• `onError` StackTrace parameter ተጨመረ<br>• `provider` field fallback (Kotlin `provider` vs old `providerId`) |
| `lib/owner_screens/today_payments_page.dart` | • `AppSession` import ተጨመረ<br>• `initState()` ላይ `PaymentMessagesService().init(AppSession.businessId)` ጥሪ ተጨመረ |
| `lib/owner_screens/notifications_log_page.dart` | • `AppSession` import ተጨመረ<br>• `initState()` ላይ `PaymentMessagesService().init(AppSession.businessId)` ጥሪ ተጨመረ |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/services/payment_messages_service.dart`
2. `lib/owner_screens/today_payments_page.dart`
3. `lib/owner_screens/notifications_log_page.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | **ምንም** — ህግ 14 (flutter build/test/gradle አትሂድ) |
| 📋 **ኮድ ተጽፏል ብቻ** | • Path fix<br>• init() method<br>• Fail-closed guard<br>• Provider field fallback |
| 🧪 **ባለቤቱ የሚሞክረው** | **በስልክ ላይ:**<br>1. App ክፈት (ባለቤት account)<br>2. Telebirr ወይም CBE SMS ይላክ<br>3. Dashboard ላይ ክፍያ ይታያል — NOT ባዶ<br>4. Firebase Console → Firestore → `businesses/{ID}/paymentEvents/` — doc አለ<br><br>**ከ logcat:**<br>`adb logcat \| grep PaymentMessages` — error ካለ ይታያል |

---

## 5. 💎 Premium ማረጋገጫ

- ቋሚ ቁጥር? → **የለም** — path businessId ከ AppSession
- Entitlements ያነባል? → **አይደለም** (path fix premium አያስፈልግም)
- `firestore.rules` ተነካ? → **አልተነካም** — path ብቻ ተቀይሯል

---

## 6. 🔴 ክራሽ እና ደህንነት

| ህግ | ሁኔታ |
|---|---|
| background try/catch | ✅ — `listen()` callback ውስጥ try/catch አለ |
| ባዶ catch የለም | ✅ — `print()` + emit last known list |
| `onError` ግዴታ | ✅ — `onError: (Object e, StackTrace st)` አለ |
| fail-closed (businessId ባዶ) | ✅ — empty list emit, no Firestore call |
| `rawSms` Firestore ላይ አይሄድም | ✅ — `'rawSms': ''` hardcoded empty |
| listener leak | ✅ — `_currentBusinessId` no-op guard; dispose() cancels |

---

## 7. ⚠️ ያልተሰራ / የቀረ

**ምንም** — D16 task ብቻ ነበር።

---

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| `todayEventCount` ማንም አይጨምርም | Kotlin sync ውስጥ field አይገለጽም | 🔴 P0 |
| Foreground SMS → Firestore — አልተፈተነም ወደ subcollection | Step 2 ቀጣይ test | 🔴 P0 |

---

## 9. ➡️ ቀጣዩ ስራ

**Step 2 — Foreground SMS → Firestore regression test**
ስልኩ ላይ SMS ላክ → Firebase Console `businesses/{ID}/paymentEvents/` ድረስ ድሃ → dashboard ላይ ታየ?

---

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **Singleton init pattern** | Singleton ማለት አንድ ጊዜ ብቻ የሚፈጠር object ነው። ግን ሁሌ `constructor` ላይ ሳይጀምር `init()` method ሲጠራ ይጀምር ማድረግ — ምክንያቱም constructor ላይ ያስፈልጉ data (businessId) ገና ዝግጁ ስላልሆኑ። | `PaymentMessagesService._internal()` constructor ባዶ ሆነ፤ `init(businessId)` ሲጠራ ብቻ Firestore ያዳምጣል። |
| **Idempotent call** | ተደጋግሞ ቢጠራ ውጤቱ አንድ ናቸው — ሁለቴ ካደረክ ሁለቴ አልሆነም። `init()` ተመሳሳይ businessId ሁለቴ ቢጠራ — ምንም አይከሰትም (no-op)። | `if (_currentBusinessId == businessId) return;` — idempotency guard። |
| **Fail-closed** | ሲጠራ ሲጠርጠር ምን ያድርግ? PayBirr ህግ — "free ና premium" አትደባልቅ፣ "ባዶ ኢ-info" ታሳይ። businessId ባዶ ከሆነ ክፍያ ከ ሌላ ሱቅ አታሳይ — ምናልባት ሙሉ ሱቆቹ ሁሉ ይታዩ ነበር። | `if (businessId.isEmpty) { emit []; return; }` |

---

## 11. D16 ታርጌት ማስተካከያ (2026-10-01 — Correction Pass)

**ሁኔታ:** 📋 ኮድ ተጽፏል ብቻ — device test አልተደረገም  
✅ verified: none  
📋 code inspection only; device regression test pending

### ምን ተቀየረ

| # | ጉዳይ | Fix |
|---|---|---|
| 1 | **Amharic typo** `'ዛረ'` → `'ዛሬ'` (U+12DB+122C) | ✅ Fixed — Python replace verified codepoints |
| 2 | **Query limit** `100` → `20` | ✅ Fixed — matches free-plan dailyPaymentLimit (read from entitlements in UI, constant here display-only) |
| 3 | **Stale data on business switch** — old messages remained during switch | ✅ Fixed — `_messages = []; _emit()` before starting new listener |
| 4 | **Empty businessId** — subscription not cancelled on empty | ✅ Fixed — `init("")` now delegates to `stop()` (cancel + clear + emit) |
| 5 | **In-flight callback race** — old subscription callback could update state after switch | ✅ Fixed — `_generation` counter + `capturedGeneration` guard in both data and error callbacks |
| 6 | **Mapping error emitted stale list** — catch block re-emitted last `_messages` | ✅ Fixed — now clears `_messages` and emits empty on any mapping exception |
| 7 | **Error log included `$e` object** — could expose Firestore path/object details | ✅ Fixed — log prints `${e.runtimeType}` only (sanitized) + stack for debugging |
| 8 | **add-after-close** — no guard on `_controller.add()` | ✅ Fixed — `_emit()` helper checks `!_controller.isClosed` before every add |
| 9 | **`stop()` method missing** — no reusable logout/reset path | ✅ Added — cancels subscription, clears businessId + messages, emits empty, does NOT close controller |
| 10 | **`dispose()` clarified** — previously no documentation on singleton ownership | ✅ Documented — dispose() is permanent and never called by screens; stop() is for logout |

### Provider inspection result

`FirestoreSyncManager.kt:167,175` ሁለቱንም ይጽፋል:
- `"provider" to row["provider_id"]` (required by firestore.rules)
- `"providerId" to row["provider_id"]` (legacy compat)

`NativePaymentParser.kt` exact values: `"telebirr"` | `"cbe"` (lowercase).  
`_bankLabel()` `contains()` mapping is **display-only, confirmed deterministic** — not a guess.

### Not done in this correction pass (deferred)

| ጉዳይ | ምክንያት |
|---|---|
| `AppSession.clearSession()` callers don't call `stop()` | Out of scope for D16 — requires touching 5 separate auth/logout screens |
| Cursor pagination | Explicitly deferred to payment-history task per scope |
| `recent_messages_section.dart` — no init() | Guaranteed by parent `TodayPaymentsPage.initState()` calling init() first ✅ |
