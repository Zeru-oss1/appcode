# STEP 2 / TASK — SMS-source filter + capture-path log privacy

| | |
|---|---|
| **Step / Task** | Step 2 / SMS-source filter + privacy-safe logging |
| **ቀን** | 2026-10-07 |
| **ሁኔታ** | ⚠️ በከፊል — Code prepared; device verification pending |
| **የሰራው** | AI (SuperApp) — preparation/review only; no remote commit/push |
| **Base** | `diag/step2-swipe-away-routing` @ `9bcfe6c7504d08cf7956658d25193f8e36305ce5` (remote HEAD verified) |
| **Intended branch** | `fix/step2-sms-source-filter` |

---

## 1. የተሰራው — በቀላል ቋንቋ

አፑ አሁን ማሳወቂያ (notification) የመጣው ከስልኩ ዋና የSMS መተግበሪያ መሆኑን **መጀመሪያ** ያረጋግጣል። ከVPN ወይም ከሌላ መተግበሪያ የመጣ ማሳወቂያ ጽሁፉ ሳይነበብ ወዲያው ይተዋል።
በተጨማሪ በlog ውስጥ የደንበኛ ስም፣ የገንዘብ መጠን፣ የግብይት ቁጥር፣ የንግድ መለያ (business ID) እና auth UID ከእንግዲህ አይጻፉም — ቋሚ የክስተት ኮድ ብቻ።

## 2. ለምን አስፈለገ

- የድሮው በር (gate) የሚከለክለው የpackage ስሙ `sms`/`messaging`/`mms` ያለበትን ብቻ ነበር። VPN (ለምሳሌ) ይህን ቃል ስለሌለው በሩን አልፎ title ይነበብ፣ shape diagnostics ይሮጡ፣ sender ፍተሻ ይደርስ ነበር።
- የlog መስመሮች የደንበኛ ስም፣ መጠን፣ reference፣ businessId፣ authUid እና `e.message` ያወጡ ነበር (Rule 9 / AGENTS rule 11 ጋር ይጋጫል)።

---

## 3. Source-based diagnosis

**Old gate** (`PaybirrNotificationListenerService.onNotificationPosted`):

```
if (packageName.contains("sms") || packageName.contains("messaging") || packageName.contains("mms")) {
    if (!isDefaultSmsApp && !isTrustedSmsApp) reject
}
// every other package falls through -> CAPTURE_PACKAGE_GATE_PASSED
```

A package whose ID lacks those fragments (VPN, system, any app) was never evaluated, so it reached
`EXTRA_TITLE` reads, `logSenderShape`, `logNotificationShape` and `isTrustedSender`. The default SMS
package was already queried (`Telephony.Sms.getDefaultSmsPackage`) but only used inside the
name-fragment branch. A package containing e.g. "sms" that was neither default nor trusted was
rejected, but an arbitrary non-matching package was effectively trusted.

**New gate** (`classifySmsSource`, reusing the same `getDefaultSmsPackage` call — no second subsystem):

| Situation | Result |
|---|---|
| Android reports a default SMS app | Accept **only** that exact package (`source=DEFAULT_SMS_APP`) |
| Default known; source is a trusted stock SMS app but not the default | Reject (one verbose marker `NOT_DEFAULT_SMS_APP`) |
| Lookup throws / returns null or blank | Accept only an **exact** `TRUSTED_SMS_PACKAGES` entry (`source=TRUSTED_FALLBACK`); always-on `CAPTURE_DEFAULT_SMS_UNAVAILABLE` once per transition |
| Any other package | Reject silently — no log, no text read |

- Default app re-read on every callback (no cache) → a default-app change applies on the next notification.
- Name fragments ("sms", "messaging", "mms") grant nothing. Unknown packages are never a fallback.
- The rejection happens **before** notification extras/text, sender inspection, parsing, SQLite or sync.

**Retained fallback — justification:** `TRUSTED_SMS_PACKAGES` (10 exact stock OEM/Google SMS IDs, unchanged,
nothing added or removed) is consulted **only** when Android cannot name a default SMS app. Rejecting
everything in that state would silently drop real payments (Rule 6); trusting unknown packages would
re-open the original hole. Exact-ID matching keeps the fallback narrow. It is not a hard-coded
replacement for the dynamic check.

---

## 4. Exact behavior changes

1. Gate moved to the top of `onNotificationPosted`; unrelated packages return without any log.
2. `CAPTURE_CALLBACK_RECEIVED` / `CAPTURE_PACKAGE_GATE_PASSED source=…` are emitted only after the gate passes.
3. Verbose `PaybirrCaptureDiag` markers (and the sender/notification/segment shape helpers) run only when
   the app is debuggable (`ApplicationInfo.FLAG_DEBUGGABLE`, i.e. owner `flutter run` debug builds); OFF in release builds.
4. Always-on failure markers (`Log.w`): `LISTENER_DISCONNECTED`, `CAPTURE_FIREBASE_INIT_FAILED`,
   `CAPTURE_AUTH_MISSING`, `CAPTURE_BUSINESS_MISSING`, `CAPTURE_DEDUP_REJECTED`,
   `CAPTURE_SQLITE_NOT_INSERTED`, `CAPTURE_PERSISTENCE_FAILED`, `CAPTURE_DEFAULT_SMS_UNAVAILABLE`.
5. Log sanitization (text only, control flow unchanged):

| File | Before (exposed) | After |
|---|---|---|
| `NativePaymentParser.kt` | amount, sender name, txn ID; provider hint + stack | `PARSE_TELEBIRR_PARSED balancePresent= accountPresent=`; `PARSE_EXCEPTION error=<class>` |
| `NativePaymentDatabase.kt` | event id, business_id, auth_uid, txn id, reason | `DEDUP_*`, `EVENT_INSERTED syncStatus=`, `EVENT_INSERT_*`, `EVENT_MARKED_SYNCED`, `EVENT_SET_PENDING*`, `EVENTS_MOVED_TO_FAILED count=`, `EVENT_CONFIRMED_ORPHAN` |
| `FirestoreSyncManager.kt` | eventId, referenceId, `e.message` | `SYNC_*` codes + `error=<class> code=<FirebaseFirestoreException.Code>` |
| `FirestoreSyncWorker.kt` | businessId, referenceId, `e.message` | `WORKER_*` codes + counts, attempt n/5, `error=<class> code=<Code>` |

No hashes of sensitive values are logged. Exception **class** and Firestore **status code** keep failure visibility.

**Not changed:** parser/regex, provider routing, sender authorization (`isTrustedSender`), dedup,
SQLite schema/storage, identity, UI, sync/retry/backoff, Firestore paths/rules, matching,
entitlements, retention/deletion, `TRUSTED_SMS_PACKAGES` contents. No new dependency.

---

## 5. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `.kiro/work/STEP2-TASK_SMS_SOURCE_FILTER_PRIVACY.md` | ይህ የስራ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` | የSMS-source በር መጀመሪያ፤ verbose/failure diagnostics መለያየት |
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentParser.kt` | 2 log መስመሮች ብቻ |
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` | log መስመሮች ብቻ |
| `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncManager.kt` | log መስመሮች + `firestoreCode()` log helper |
| `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncWorker.kt` | log መስመሮች ብቻ (success log per-row → one count line) |
| `.kiro/PROGRESS.md` | አንድ ረድፍ ተጨምሯል (append-only) |

### 🗑️ ተሰረዘ
ምንም። Tracked raw logcat files አልተነኩም፣ owner logs አልተጨመሩም፣ የአማርኛ parser proposal አልተካተተም።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `PaybirrNotificationListenerService.kt`
2. `FirestoreSyncManager.kt`
3. `FirestoreSyncWorker.kt`
4. `NativePaymentDatabase.kt`
5. `NativePaymentParser.kt`
6. this work doc

---

## 6. Owner-reported device results (scoped — not proof)

ባለቤቱ እንደገለጸው፦ online እና offline swipe-away capture ተሳክቷል፣ ክፍያዎች በlocal UI ታይተዋል፣ ስልክ ከrestart በኋላም ሰርቷል።
የቀረበው offline excerpt `PARSED -> SQLite inserted -> offline sync skipped -> pending work enqueued` ብቻ ያሳያል — **worker መሮጡን ወይም server publication አያረጋግጥም**።

ይህ የተመዘገበው **scoped owner-reported device result** ሆኖ ብቻ ነው፤ የdiagnostic-only patch functional fix መሆኑን፣ universal device compatibility፣ ሙሉ Step 2 መጠናቀቅ ወይም compliant end-to-end cloud success **አያረጋግጥም**። ይህ patch በስልክ ገና አልተሞከረም።

---

## 7. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት የተደረገ (static only)** | Remote HEAD = `9bcfe6c…` (GitHub API)፤ attached sources = base blobs (git blob SHA1)፤ offline Python fixture: strict patch apply → byte-identical after-files፣ reverse apply → byte-identical base፤ whitespace (no trailing space/tab/CR, final newline)፤ allowlist (7 paths)፤ PROGRESS prefix byte-identical + exactly one appended line፤ privacy scan of every changed `Log.*`/diagnostic interpolation፤ brace balance፤ post-gate listener logic identical modulo log gating |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin compile፣ runtime behavior፣ default-SMS lookup on target devices፣ log output — አልተሞከሩም። `git apply` በእውነተኛ repo አልተሄደም (sandbox ውስጥ git የለም) |
| 🧪 **ባለቤቱ የሚሞክረው** | §11 ይመልከቱ |

No Flutter analyze/test/build, Kotlin compilation, Gradle, deployment or device test was run.

---

## 8. 💎 Premium ማረጋገጫ

- [x] ምንም entitlement አይነበብም/አይቀየርም። ቋሚ plan ቁጥር አልተጨመረም። Rules አልተቀየሩም።

## 9. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] `getDefaultSmsPackage` try/catch ውስጥ ነው (exception → fallback + logged class)። `FLAG_DEBUGGABLE` read try/catch ውስጥ (fail → verbose OFF, logged)።
- [x] ባዶ catch አልተጨመረም። ነባር fail-closed gates (auth, business, dedup) አልተቀየሩም።
- [x] Lookup ሲወድቅ unknown package አይታመንም (fail closed)።
- [x] UI thread ላይ አዲስ ከባድ ስራ የለም፤ polling/timer/foreground-service አልተጨመረም።
- [ ] ነባር `Log.w/e` with throwable (sanitized lines) stack trace አሁን አይያዝም — exception class ብቻ (privacy trade-off)።

**Performance:** early rejection የአፑን **የራሱን ስራ** ይቀንሳል (extras read, string scans, logs)። Android callback-ን ለአፑ ማድረሱን አያቆምም። Zero execution time/battery ወይም measured savings አይባልም — አልተለካም።

---

## 10. ⚠️ Compatibility risks / ያልተሰራ

- **Telebirr app (non-SMS) notifications** አሁን ይከለከላሉ። የድሮው በር በስህተት ያሳልፋቸው ነበር። Supported contract = bank **SMS** via the phone SMS app (RUNTIME_DATA_POLICY §1.1)። ባለቤቱ በTelebirr app notification ላይ ከተመረኮዘ — owner decision።
- **Non-default SMS app** (ለምሳሌ Samsung Messages, Google Messages default ሲሆን) notifications ይከለከላሉ። Default app notifications ከተዘጉ capture ይቆማል።
- **Lookup null on some OEM/Android version** + SMS app not in trusted list → capture stops; visible via always-on `CAPTURE_DEFAULT_SMS_UNAVAILABLE`.
- History: MASTER_GUIDE §3.4.2 — an earlier restrictive `TRUSTED_PACKAGES` list blocked SMS; mitigated here because the dynamic default check is primary.
- Release builds: verbose markers OFF → field diagnosis relies on failure markers.
- MASTER_GUIDE §5 checkbox **not ticked** (device verification pending). GLOSSARY not changed.
- Docs read (disclosed): AGENTS.md (full), `_TEMPLATE.md`, DEFERRED_TASKS, PROGRESS (tail), CLAUDE.md (partial), RUNTIME_DATA_POLICY (§1.1 gate line, §10/§10.2 partial), `.kiro/MASTER_GUIDE.md` (§5.3, §3.4.2 line, headings), PAYBIRR_RULES Rule 9, routing-diagnostics work doc (partial). AI_CONTEXT, PREMIUM_SPEC, root MASTER_GUIDE and STEP2-TASK_SWIPE_AWAY_DIAGNOSTICS were keyword-scanned only, not fully read.

## 11. 🧪 Owner regression tests (proposed — not run)

1. Debug build (`flutter run`)፣ app open፣ online → new English Telebirr SMS → UI ላይ ይታያል፤ logcat `PaybirrCaptureDiag` ላይ `CAPTURE_PACKAGE_GATE_PASSED source=DEFAULT_SMS_APP`።
2. Swipe-away (recent apps) + online → new Telebirr SMS → app ሲከፈት ክፍያው አለ።
3. Swipe-away + airplane mode/offline → SMS → app ሲከፈት local ላይ አለ፤ online ሲመለስ `WORKER_*`/`SYNC_*` codes ይመዝገቡ (Firestore document ለብቻው ይረጋገጥ)።
4. ስልክ restart → app ሳይከፈት SMS → ከዚያ ክፈት → ክፍያው አለ።
5. Default SMS app ቀይር (Settings → Default apps → SMS) → SMS ላክ → በአዲሱ default ይያዛል፤ የድሮው app notification `NOT_DEFAULT_SMS_APP` ይሆናል። ከዚያ ወደ ቀድሞው መልስ።
6. VPN ያብሩ/ያጥፉ፣ WhatsApp/ሌላ notification → `PaybirrCaptureDiag` ላይ ምንም መስመር አይታይም፣ ክፍያ አይፈጠርም።
7. ሁሉም ፈተና ላይ logcat ውስጥ ስም፣ መጠን፣ reference፣ businessId፣ UID አለመታየቱን ያረጋግጡ።

🚫 Clear-data፣ uninstall፣ destructive reset ወይም `git clean` አይመከርም።

## 12. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| `val packageName = sbn.packageName` shadows Context `packageName`; `sendBroadcast(...setPackage(packageName))` targets the **SMS app**, not PayBirr → local-ledger UI tick may not arrive | `PaybirrNotificationListenerService.kt` | 🟠 owner decision |
| Tracked raw logcat files at repo root may contain SMS/identity data | repo root | 🟠 owner decision (nothing deleted) |
| Other sync/worker/DB logs with throwables or non-sensitive values not in capture path | various | 🟡 |
| Deferred items (worker query args, dedup pre-mark, destructive self-destruct path, Task 6) | DEFERRED_TASKS | unchanged |

## 13. ➡️ ቀጣዩ ስራ

Owner reviews patch → committing agent applies on `fix/step2-sms-source-filter` → owner runs §11 → result recorded in a new PROGRESS row. Step 2 continues.

## 14. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| Default SMS app | ስልኩ SMS ለማሳየት የመረጠው አንድ መተግበሪያ። Android ስሙን ይነግረናል። | VPN notification ጽሁፉ ሳይነበብ ይጣላል |
| Early rejection | የማይመለከተውን ነገር በመጀመሪያው ደረጃ መጣል። ቀጣዩ ስራ አይሰራም። | Package gate አሁን ከtitle ማንበብ በፊት ነው |
| Sanitized log | log ላይ ቋሚ ኮድ ብቻ፣ የሰው ስም/ገንዘብ አይጻፍም። | `EVENT_INSERTED syncStatus=pending` |
