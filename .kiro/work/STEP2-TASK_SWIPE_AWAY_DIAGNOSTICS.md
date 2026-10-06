# [STEP 2 / TASK SWIPE_AWAY_DIAGNOSTICS] — inconsistent background capture

| | |
|---|---|
| Step / Task | Step 2 — swipe-away diagnosis, action A |
| Date | 2026-10-06, Africa/Nairobi |
| Status | Code/diagnostics prepared; device verification pending |
| Prepared by | Notion AI |
| Base | feature/owner-local-totals, 09c712f0ddc7dc61728808928443e8816fd64135 |
| Branch | fix/step2-swipe-away-diagnostics |

## 1. የተሰራው — በቀላል ቋንቋ

መልዕክት ሲመጣ የት እንደቆመ የሚያሳዩ የምርመራ ምልክቶች ተጨምረዋል። ክፍያ የማስቀመጥ/ማጋራት ባህሪ አልተቀየረም። ስልክ ላይ ጥገናው ተሳክቷል አልተባለም።

**Swipe-away background capture is not consistently reproducible. The exact failed checkpoint is not yet known.**

## 2. Evidence, history and action

- Earlier 2026-10-06 owner-reported feature-build swipe-away PASS remains history: capture and Home/Messages display after reopening. Main record-only commit 90490bdcda5c14533f36717fe6ab721b80736389 preserves it. Unmatched server upload was a known current-code Task 6 gap, not policy-compliant end-to-end success.
- Later owner-reported failure: incoming notification while removed from Recents, absent in Home/Messages after reopening; no callback/SQLite evidence or installed APK provenance.
- At 17:54 Africa/Nairobi the owner reported Android Restricted background execution with “This app won't run in background”, then allowed background execution. This raised device restriction as a leading hypothesis, not a proven failed checkpoint.
- At 18:00 the owner reported it still does not work and authorized continuing. Treat this as owner-reported failure after the setting correction, not an instrumented test. Exact build, timing, restart/rebinding and callback/SQLite details remain unknown. Restriction alone is not an adequate diagnosis; issue remains unresolved.
- Exactly one action: **A — diagnostic-only**. No incident functional fix is justified yet. Independent source defects below are not silently repaired or claimed to explain this event.

Verified heads: main=90490bdcda5c14533f36717fe6ab721b80736389 (reported c42583a is older); feature=09c712f0ddc7dc61728808928443e8816fd64135. G9's full patch fixes lib/main.dart and lib/owner_screens/owner_dashboard/owner_dashboard_page.dart to the registered notification_listener channel. Main's lib/main.dart still uses native_payment and its Home uses Firestore; feature uses SQLite. Selected feature ancestry preserves B2 93aa6c57243069b4099efed1e2bc0ff8833d8d27 and B3 c8c3f0a3d1e979adf39c56f8eaea1c27453e0b5a / 43ee3c5dc3b77b876b9cb8b4d7f7cbb4d6d8883b, plus G9. No broad merge, main edit, unrelated cherry-pick or PR.

Private Git CLI authentication was unavailable. Partial file snapshots were downloaded using GitHub-issued URLs and verified against returned Git blob SHA-1 before editing; this is not a complete local clone. Owner local branch/HEAD/status/uncommitted changes and APK identity are UNKNOWN. GitHub code search returned incomplete results; no exhaustive whole-repository caller census is claimed.

## 3. Inspected files and current route

Authority read: .kiro/AI_CONTEXT.md, MASTER_GUIDE.md, RUNTIME_DATA_POLICY.md including 8.6/8.7/10, PREMIUM_SPEC.md, PAYBIRR_RULES.md, both branches' PROGRESS, DEFERRED_TASKS; CLAUDE; work/_TEMPLATE, STEP2-TASK_OWNER_LOCAL_TOTALS, STEP2-TASK_D16 and STEP2-TASK_FIRESTORE_PATH. Historical work-file descriptions are not current source truth.

K below = android/app/src/main/kotlin/com/example/paybirr/.

Native reads: K/PaybirrNotificationListenerService.kt, EncryptedPrefsManager.kt, MainActivity.kt, NotificationProcessor.kt, NativePaymentParser.kt, NativePaymentDatabase.kt, FirestoreSyncManager.kt, FirestoreSyncWorker.kt, BackgroundNotificationService.kt; android/app/src/main/AndroidManifest.xml.

Dart reads: lib/services/owner_local_ledger_service.dart, notification_listener_service.dart, payment_messages_service.dart, app_session.dart, firebase_service.dart, account_switch_service.dart; lib/owner_screens/today_payments_page.dart and notifications_log_page.dart. Compared main listener, main lib/main.dart and main Home against feature; inspected G9 full patch for both changed Dart callers. Search completeness limitations remain.

Current route: system listener -> package/sender gates -> segments -> Firebase currentUser + persisted businessId -> parse -> dedup pre-mark -> payment_events insert -> refresh broadcast + in-memory sync handoff -> asynchronous immediate sync / WorkManager. Feature Home/Messages independently re-read scoped SQLite on init/resume/pull/minute/stream ticks. Legacy native Dart queue APIs return no-op/empty results; do not revive that pipeline.

## 4. Ranked hypotheses and confirmed risks

Stable lines below refer to immutable feature base 09c712f unless main is stated. CONFIRMED FROM CODE identifies behavior/risk, not the device incident's cause. Likelihood is qualitative triage, not measured probability. All could coexist with an earlier PASS under different build, notification shape, scope or execution conditions.

| Candidate / classification | File/function/line evidence | Empty UI mechanism / earlier PASS / minimal safe correction |
|---|---|---|
| Build mismatch — HIGH likelihood; DEVICE EVIDENCE REQUIRED | main 90490bd lib/main.dart _notifyNativeKotlinBusinessId:355+; feature G9 full patch; main Home build | Main channel call fails and UI reads cloud, feature differs. Confirm source/APK hash first; no merge as a guess |
| Listener/OEM/process restriction — DEVICE EVIDENCE REQUIRED, still high-priority | manifest listener BIND_NOTIFICATION_LISTENER_SERVICE/exported; listener onCreate:50/onListenerConnected:76; START_STICKY | Allowed access does not prove callback delivery. Corrected restriction still failed per owner; exact rebind/process state unknown. No explicit rebind override in inspected base. Observe lifecycle/time window; no execution guarantee or invented loop |
| Auth/business gate — MEDIUM likelihood, gates CONFIRMED FROM CODE | listener:123-141; prefs getPersistentBusinessId:44; MainActivity resolveOwnerScope:298 | Null auth or missing business drops capture; missing query scope returns empty. Earlier valid persistent session passes. Inspect safe gates; preserve fail-closed, no cached-UID bypass |
| Owner binding gap — CONFIRMED FROM CODE; incident attribution DEVICE EVIDENCE REQUIRED | prefs stores business_id only; MainActivity resolveOwnerScope:298; FirebaseService.getUserBusinessId; AppSession/account-switch service | Nonempty ID is not proof of authorized owner binding; wrong scope can hide rows. Account switch clears Dart identity then signs out, but inspected path does not clear native business prefs. Same account can pass. Separate identity correction, no fallback redesign here |
| Sender/provider/parse shape — MEDIUM likelihood, limitations CONFIRMED FROM CODE | listener:105-165 normalizeSender/extractSegments; parser:162,197,216,274 | Trusted title substring need not produce telebirr-prefixed hint. Group summaries/truncated/ref-missing forms differ. AM amount pattern exists, but active sender/reference extraction lacks wired AM fallback. Obtain parse enum/ref-presence; sample-based correction later |
| Pre-mark dedup — MEDIUM likelihood; risk CONFIRMED FROM CODE | listener:172-184; DB checkAndMarkDuplicate:182-216 and insert:222-284 | Separate dedup/payment transactions permit marker surviving failed insert. Transaction-only cache/key; lock returns true as duplicate. Uncontended new reference passes. Future atomic scoped dedup+insert needs focused design; never delete markers to force PASS |
| SQLite open/lock/migration — MEDIUM likelihood; DEVICE EVIDENCE REQUIRED | DB onConfigure:101, onUpgrade:157, insert:222; listener finally-close | Open/lock/constraint/error may prevent insertion. Normal v8 nullable migration preserves old rows, but old<7 exception fallback recreates tables. Confirm version/failure facts; no clear-data/uninstall |
| Hidden row / UI read — MEDIUM likelihood; CONFIRMED FROM CODE | DB incomingOnlyClause:428/read:436/totals:459; Dart ledger:71/96 | Positive amount and permanent-parse-failure exclusion hide some stored rows; dual scope filters; channel errors become empty/zero. LIMIT can omit older rows. Home totals created_at differs from displayed notification time. Compare insert status, native/Dart counts, scope/error markers; no unscoped query |
| B2 broadcast target — CONFIRMED FROM CODE; LOW likelihood for reopened-empty symptom | listener:192 setPackage(packageName); MainActivity receiver | Local packageName is source SMS app, not PayBirr. Foreground tick can miss receiver, but reopen/resume/pull/minute still re-query. Future one-line applicationContext.packageName correction; not fixed or claimed root cause here |
| Overlap/stale UI response — MEDIUM likelihood; risk CONFIRMED FROM CODE | Home reload:89/resume:110; Messages reload:108/resume:103 | In-flight reload drops next request; errors replace data with empty; no page generation guard observed. Later timer/pull can pass. Native resume/query logs help; exact page trigger/skip remains an observability gap |
| Worker scheduling/lease — CONFIRMED FROM CODE; NOT VALID CAUSE alone for a committed incoming row absent locally | worker schedule:62-84/doWork:130; DB getAndLockPendingSync:351 | CONNECTED constraint, expedited downgrade, APPEND (comment incorrectly says APPEND_OR_REPLACE), processing lease can affect sharing. No verified custom boot/package receiver; merged AndroidX receivers not inspected. Does not normally exclude incoming row. Observe enqueue/start; no scheduling redesign |
| Worker query bindings — CONFIRMED FROM CODE; NOT VALID CAUSE alone for missing local income | DB getAndLockPendingSync:351-359 | Three SQL placeholders but two selectionArgs (business binding omitted); exception maps to empty pending batch. Retry can stall while local income still exists. Correct query in separate focused work; no change here |
| Existing destructive sync path — CONFIRMED FROM CODE; LOW likelihood without error evidence | worker:232 wipeAllData; DB:386; old migration exception path | Fatal error text classification can wipe local rows. Earlier nonfatal runs pass. Not evidence a wipe happened. No wipe added/executed; separate recovery correction required |
| Firestore absence/unmatched upload — NOT VALID CAUSE alone for capture failure | manager attemptImmediateSync:77; runtime 8.7 | Feature income is local. Unmatched publication remains Task 6 gap. Report local and cloud verdicts separately; no Task 6 implementation |

## 5. Fourteen-checkpoint observability audit

Before: several silent gates, missing result counts and sensitive legacy logging. After:

| # | Checkpoint | Added safe evidence / limitations |
|---|---|---|
| 1 | Callback | CAPTURE_CALLBACK_RECEIVED; LISTENER_CREATED/CONNECTED/DISCONNECTED/DESTROYED |
| 2 | Package | CAPTURE_PACKAGE_MISSING/REJECTED/GATE_PASSED; passed means existing gate accepted, not strict allowlist certification |
| 3 | Sender | CAPTURE_SENDER_REJECTED/GATE_PASSED |
| 4 | Auth | CAPTURE_AUTH_MISSING/PRESENT; FIREBASE_INIT_FAILED error type; presence != owner authorization |
| 5 | Business | CAPTURE_BUSINESS_MISSING/PRESENT; IDENTITY_BUSINESS_READ present; save uses apply(), so marker is not disk-flush/ownership proof |
| 6 | Parse | CAPTURE_PARSE_RESULT / PARSE_REJECTED enum only |
| 7 | Reference | CAPTURE_REFERENCE_CHECK present boolean, never reference value |
| 8 | Dedup | CAPTURE_DEDUP_REJECTED reason=DUPLICATE_OR_LOCK; GATE_PASSED; true cannot distinguish duplicate/lock |
| 9 | SQLite | CAPTURE_SQLITE_INSERT_STARTED / INSERTED after method returns / NOT_INSERTED; null cannot distinguish constraint/lock/internal error; persistence exception class only |
| 10 | Immediate sync | SYNC_HANDOFF_RESULT/HANDOFF_STARTED/ATTEMPT_STARTED/SERVER_ACKNOWLEDGED/ATTEMPT_TIMEOUT/FAILED; start != upload, ack != successful SQLite status update or policy compliance |
| 11 | WorkManager | SYNC_WORK_ENQUEUE_RETURNED/WORK_STARTED; returned enqueue != execution, asynchronous enqueue failure not fully observed |
| 12 | UI query | UI_LEDGER_QUERY_STARTED/NATIVE_QUERY_STARTED/SCOPE_PRESENT or MISSING/QUERY_FAILED or INVALID_RESULT |
| 13 | UI count | Native QUERY_RESULT and Dart QUERY_RESULT/MAPPING_RESULT; counts/group counts only, no amount |
| 14 | Resume | UI_ACTIVITY_RESUMED followed by actual query markers; exact Flutter screen callback/in-flight skip not instrumented in this minimal patch |

Callback sequence is service-instance-local, not payment identity. Use log timestamp/PID and one isolated new payment; concurrent sync markers cannot alone be attributed to that payment. Logging is not durable evidence across process death. No diagnostic database/network telemetry is added. Earlier raw log strings are not evidence from this device.

## 6. Exact changes / review order / privacy / crash and loss impact

Modified: K/PaybirrNotificationListenerService.kt (checkpoints/lifecycle log overrides), K/EncryptedPrefsManager.kt (presence-only identity logs), K/MainActivity.kt (activity resume, scope/query/count logs), lib/services/owner_local_ledger_service.dart (query/shape/mapping/error logs), K/NotificationProcessor.kt (handoff), K/FirestoreSyncManager.kt (attempt/ack/timeout/error), K/FirestoreSyncWorker.kt (enqueue/start). PROGRESS receives one append-only pending-verification row. This work document is new. No deleted/renamed file; Home/Messages source unchanged.

Every new diagnostic logs only constant codes, enum, boolean, row/group count, callback sequence or exception class. No SMS, sender, phone/account, amount/balance, full UID/business/reference, exception message or stack. Listener/prefs identity logs are sanitized; legacy parser/DB/sync/startup logs STILL contain sensitive data. This is NOT repository-wide privacy remediation. Share only filtered dedicated markers, never a full Flutter/logcat output or SQLite dump. No new raw/cloud fields.

No financial/auth/dedup/transaction/ID/query predicate/schema/migration/channel/publication/worker scheduling decision changes. Existing catches/finally remain. Lifecycle overrides log then delegate to super; no rebind/restart. Existing early extraction outside persistence try, destructive worker/migration code and privacy gaps are NOT declared safe or fixed. No wipe or live data operation is added/executed. Logging allocates/uses logcat I/O and can roll buffers; performance not measured. B2/B3/G9 retained by ancestry; independent risks above remain.

Premium: no entitlement values/service/plan behavior changes. No Step 3, Task 2, Task 6, Payment History UI, CBE parser, account deletion, retention, dependency, paid service, Firestore rule/path or deployment change.

## 7. Validation / verified versus unverified

Source/text checks only: downloaded original Git blob verification, unique patch anchors, full diff review, allowed diagnostic interpolation check, unchanged parser/DB/Home/Messages and channel/scheduling/publication contracts, append-only progress check and diff whitespace check. Not Kotlin/Dart compilation or runtime tests. No flutter test/analyze/build, Gradle, deployment or phone/live logcat/SQLite/Firestore access performed. No device PASS, confirmed loss/recovery or confirmed incident root cause.

## 8. Beginner owner test and privacy-safe evidence

1. In your project terminal run git status --short --branch, git diff and git rev-parse HEAD. If unrelated changes exist, STOP and preserve them; never reset/clean/stash blindly.
2. On a safe clean tree: git fetch origin; git switch --track origin/fix/step2-swipe-away-diagnostics (if already local, switch and only reviewed fast-forward). Record exact remote/source commit; no main merge or PR.
3. Owner builds/runs this branch. Record source SHA, APK SHA-256, package/version, debug/release mode, build/install time and Africa/Nairobi event time. VersionCode alone is not provenance. Preserve app data; no uninstall/clear storage. Agent did not run these commands.
4. Open PayBirr as the established owner; verify native business save marker, notification access and allowed background execution. Record actual permission/battery setting. Keep OEM/battery changes explicit, not mixed with an undocumented build change.
5. Start safe-marker capture BEFORE swiping. In Windows PowerShell:

```powershell
adb logcat -v threadtime PaybirrCaptureDiag:I flutter:I '*:S' | Select-String -Pattern 'PaybirrCaptureDiag|\[PaybirrLedgerDiag\]' | Out-File -Encoding utf8 .\paybirr-safe-diagnostics.txt
```

Only the dedicated marker lines are saved by this pipeline. Do not substitute a full logcat/Flutter capture. Do not clear log buffers. Check file contents before sharing. Ctrl+C after reopening/observing Home/Messages. If no Dart markers appear, capture availability itself is a gap; don't interpret missing lines as a definite missing callback.

6. Swipe PayBirr out of Recents, NOT Force stop. Receive ONE genuinely new incoming Telebirr payment/reference. Record notification/event time, not raw SMS or customer information. Reopen PayBirr; observe Home/Messages and one pull-to-refresh. Record present/absent and whether counted once. Repeat separately if necessary, never treat one success as guaranteed background execution.
7. Compare callback -> gates -> parse -> reference-presence -> dedup -> insert -> native scope/query -> Dart count/mapping. CAPTURE_SQLITE_INSERTED proves that method returned an inserted ID after transaction finalization, not full DB corruption/durability certification. Parse-rejected stored rows can be excluded from income. Do not infer a lost row from empty UI.
8. If duplicate behavior is tested, reuse the SAME original notification/reference by a controlled notification update if supported; do not send a second real payment and call it a duplicate. If no safe replay is available, record duplicate verification pending. Existing DB APIs make duplicate-vs-lock ambiguous.
9. A missing callback requires a complete live log window and listener/build/permission evidence; process-death logging gaps mean insufficient evidence. SQLite follow-up must be read-only and local: report only event-row exists, parse_status, sync_status, scope-match boolean and dedup-row exists. No full rows, raw SMS, amount/balance, phone/account or full IDs in chat/report. Debug run-as/device sqlite tools may be unavailable; report that rather than claiming no row.
10. Firestore is a SEPARATE checkpoint. Observe only your own expected document locally; share exists/absent/ack/error category, not content/IDs. Unmatched upload remains known Task 6 gap, never compliant end-to-end PASS. No matching/rules/policy changes here.

Next decision: use safe test evidence to identify a failed checkpoint and authorize the smallest targeted correction. Step 2 remains current; earlier PASS preserved; issue unresolved. Reboot/Doze/force-stop/lease recovery are separate unverified scenarios.

## 9. 📚 ትምህርት

- MethodChannel: Flutter እና Kotlin የሚነጋገሩበት መስመር ነው። G9 ስሙን አስተካክሏል፤ በዚህ patch አልተቀየረም።
- Fail closed: auth/business ሲጎድል አፑ አይቀጥልም። አዲሱ log የት እንደቆመ ያሳያል እንጂ gateን አያስወግድም።
- Source of truth: የባለቤቱ ገቢ ከnative SQLite ይነበባል። Firestore አለመድረስ ብቻ local capture failure አያረጋግጥም።

No new glossary terms or completed MASTER_GUIDE/device checkbox. Work document and PROGRESS mark preparation only, not device verification.
