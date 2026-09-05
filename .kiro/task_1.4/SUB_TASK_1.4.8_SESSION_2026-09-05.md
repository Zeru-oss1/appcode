# Task 1.4.8: Real Device Testing - Session Log (2026-09-05)

**Device:** Samsung SM-N9500 (Note 8), Android 9 (API 28)
**Status:** ⏳ IN PROGRESS - foreground/app-open flow verified with real money; background/killed-app flow NOT YET verified

---

## 🐛 Bugs Found & Fixed This Session

### 1. `PaybirrNotificationListenerService` never registered in `AndroidManifest.xml`
**Symptom:** Notification Access toggle never showed PayBirr in Settings.
**Fix:** Added `<service>` declaration with `BIND_NOTIFICATION_LISTENER_SERVICE` permission + intent-filter.
**File:** `android/app/src/main/AndroidManifest.xml`
**Committed by user separately** (commit "test payment").

### 2. Corrupted/duplicated code in `PaybirrNotificationListenerService.kt`
**Symptom:** Kotlin compile failure (`Unresolved reference 'writableDatabase'`, syntax errors around line 770-870).
**Root cause:** An earlier edit left `clear()`/`getCount()` floating outside the `NotificationQueueHelper` class body, plus a duplicate `QueuedNotification` data class.
**Fix:** Removed the unused floating methods (never called anywhere) and the duplicate data class, keeping the single correct `QueuedNotification` (with `retryCount` field, used by `getAll()`).
**Committed by user separately** (commit "test payment").

### 3. Samsung Messages wraps sender ID in invisible Unicode bidi marks
**Symptom:** Real Telebirr SMS from sender `127` was rejected as "Unknown source" even though the sender regex was correct. Logcat showed `sender=⁨127⁩` (invisible `U+2068`/`U+2069` FSI/PDI marks around the digits).
**Fix:** Added `sanitizeSenderId()` - strips all Unicode `\p{Cf}` (Format category) characters before regex validation.
**File:** `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt`
**Committed by user separately** (commit "test payment").

### 4. `NotificationListenerService.instance.initialize()` was never called anywhere
**Symptom:** Kotlin correctly captured and queued real SMS, but Dart never processed the queue at all (no `processQueue()` logs, ever).
**Fix:** Call it from `main()`, gated to `role == 'owner'` only (employees never read SMS/notifications, per `PAYBIRR_RULES.md`).
**File:** `lib/main.dart`

### 5. `TelebirrParser` regex patterns didn't match real Telebirr SMS
Verified against 2 real "received" SMS (Amharic) + 1 real "transferred" SMS (English) captured on-device:
- **Sender name:** real Telebirr names are written in **Latin script** even inside Amharic SMS (e.g. "ከ Abebaw Abebe(2519****1641)..."). Old regex only allowed Ethiopic characters → always failed. Fixed to allow `A-Za-z` too, stopping capture at `(`.
- **Amount (English):** real format is currency-first, `"...transferred ETB 1.00 to..."`, not `"1.00 ETB"`. Added a `(?:birr|etb)\s*(\d...)` pattern.
- **Reference ID:** real label is `"የሂሳብ እንቅስቃሴ ቁጥርዎ DI44GAXWVW"` / `"Your transaction number is DI44GAXWVW"`, not the assumed `"ማጣቀሻ:"` / `"Ref:"`. Added both real patterns.
- **CRITICAL - outgoing transfers:** Telebirr also sends `"You have transferred ETB X to..."` when the owner's OWN phone sends money out (not a customer payment). The parser had no way to distinguish this from a real sale. Added `ParseStatus.notIncomingPayment` + `_isOutgoingTransaction()` check so these are correctly rejected and never recorded as revenue.
**Files:** `lib/services/payment_parser/parsers/telebirr_parser.dart`, `lib/services/payment_parser/models/parse_status.dart`, `lib/services/notification_listener_service.dart` (outgoing transactions are deleted from queue immediately instead of wasting 3 retries).

### 6. `CbeParser` - real samples checked
- 2 real "received from person" CBE SMS (person-to-person transfer) → **parse correctly** (amount, sender, balance, strong `v2-...` reference all extracted right). This is the first time this parser has been checked against confirmed real data.
- 1 sample of a "generic credit, no payer name" SMS was supplied but later confirmed to be given **in error** (not a verified real capture). Kept only as a defensive test for the *hypothetical* case where a CBE credit has no named payer (e.g. cash deposit/agent banking) - parser correctly fails closed (`parsingFailed`), does not corrupt data or crash, but does silently drop the notification (never reaches the employee). This remains an open product question, not a confirmed real-world occurrence.
- **Status upgraded:** from "🔴 EXPERIMENTAL, zero real samples" to "🟡 PARTIALLY VERIFIED - common P2P format confirmed real; Amharic and non-P2P credit formats still unverified."
**File:** `lib/services/payment_parser/parsers/cbe_parser.dart`

### 7. `SyncQueueService.instance` crashes synchronously if Firebase isn't initialized
**Symptom:** Pre-existing unit test failures (`[core/no-app] No Firebase App '[DEFAULT]'...`), reproducible even before today's changes (confirmed via `git stash`).
**Root cause:** `SyncQueueService.instance` touches `FirebaseFirestore.instance` synchronously in its constructor. `.catchError()` only guards the async `syncPendingEvents()` call, not this synchronous getter access.
**Fix:** Wrapped both call sites (`_triggerSyncQueue()`, `getStats()`) in `try/catch`. No production behavior change (Firebase is always initialized before this code runs in real app usage); this only affects test/edge-case robustness.
**File:** `lib/services/notification_listener_service.dart`

---

## ✅ Verified Working (Real Money, Foreground/App-Open Flow)

Tested end-to-end with real Telebirr transfers (~1 ETB each) while the app was open in the foreground:

1. ✅ Kotlin captures real SMS from sender `127`, correctly rejects spoofed senders (e.g. "Scam 127 Support")
2. ✅ Kotlin queues to SQLite with UUID, survives app restarts
3. ✅ Dart reads the queue via MethodChannel and routes by `provider_hint`
4. ✅ TelebirrParser correctly parses real "received" SMS (amount, sender, reference all correct)
5. ✅ Outgoing "transferred" SMS correctly rejected as `notIncomingPayment`, never recorded as revenue
6. ✅ Payment saved to `LocalDatabase` (idempotent, `isSuccess: true`)
7. ⚠️ **Known gap:** strong reference ID extraction worked in isolated unit tests but the two real on-device duplicate transfers ended up saved under the SAME fallback identity (both had the exact reference regex available, but on-device only one was retained - root cause not yet confirmed; suspected duplicate/idempotency collision on the fallback path when both messages were processed in the same batch). **Needs re-verification with fresh real samples.**

## ⏳ NOT YET Verified

1. **Screen off + app backgrounded (process alive, not killed):** does `onQueueUpdated` still fire and does Dart still process+sync to Firestore? (Kotlin and Dart run in the same process, so this SHOULD work, but not yet directly observed.)
2. **App fully terminated (task-killed/swiped away):** does Kotlin's `NotificationListenerService` keep capturing? Does Android rebind it automatically? On this Samsung device specifically (known for aggressive battery management), this needs direct verification, not assumption.
3. **Firestore sync completion** (not just `LocalDatabase` save) - `SyncQueueService.syncPendingEvents()` behavior has not been directly observed on a real payment yet.
4. Offline capture → online sync (TC3.1/TC3.2 from the original test plan)
5. Idempotency on duplicate real SMS (TC5.2)

## 🏗️ Architecture Clarification (important, was previously assumed incorrectly)

There is **no headless/background Dart isolate** in this app. `PaybirrNotificationListenerService.setMethodChannel()` is only ever called from `MainActivity.configureFlutterEngine()` - i.e. Dart-side processing is tied to `MainActivity`'s Flutter engine lifecycle:

- **Kotlin native capture** → runs as long as the app process is alive (survives screen-off, backgrounding; behavior when task-killed is OEM-dependent and not yet directly measured on this device).
- **Dart processing (parse → save → sync)** → only runs while the app process is alive AND `MainActivity`'s Flutter engine exists. If the OS kills the whole process, queued events wait in Kotlin's SQLite until the app is manually reopened, at which point `main()` catches up via `initialize() -> processQueue()`.

This is a reasonable, common pattern for this use case, but it means **true real-time delivery to employees requires the owner's phone to keep the app process alive** (not necessarily foreground/visible, just not killed). If fully-killed-app real-time delivery turns out to be a hard requirement, achieving it would need either a headless Flutter engine (e.g. via `flutter_background_service`) or moving the time-critical Firestore write into Kotlin directly - both are bigger follow-up efforts, not done yet.

---

## 📝 Tests Added

- `test/payment_notification_parser_test.dart`: +6 tests using real captured SMS (2 Telebirr, 3 CBE, 1 outgoing-transaction rejection)
- All 124 tests passing (`flutter test`); 1 pre-existing unrelated failure fixed as a side effect (Firebase sync guard)

## 🔜 Next Steps (this session's continuation)

1. Verify screen-off + backgrounded (not killed) data flow with a real transaction
2. Verify force-stopped app: does Kotlin still capture ambient notifications? (can be tested for free using routine system notifications as a "heartbeat", no real money needed)
3. Re-investigate the strong-reference-ID duplicate/fallback collision noted above
4. Task 1.4.6: integration tests (pending)
5. Task 1.4.7: Dartdoc API documentation (pending)
6. Remote Config (Task 9) - deferred per user decision, revisit before public release
