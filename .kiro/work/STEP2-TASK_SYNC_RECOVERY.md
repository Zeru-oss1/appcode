# STEP 2 / TASK — Sync recovery (worker query + no destructive self-destruct)

| | |
|---|---|
| **Step / Task** | Step 2 / Sync recovery |
| **ቀን** | 2026-10-07 |
| **ሁኔታ** | ⚠️ በከፊል — Code prepared; device verification pending |
| **የሰራው** | AI (SuperApp) — patch/handoff preparation; commit/push by owner's committing agent |
| **Base** | `fix/step2-sms-source-filter` @ `6155c1f31ff5567e4981a4743e03c6961a56d9f4` (verified via GitHub API) |
| **Intended branch** | `fix/step2-sync-recovery` |

---

## 1. የተሰራው — በቀላል ቋንቋ

- **Worker** (ኢንተርኔት ሲመለስ በጀርባ ያልተላኩ ክፍያዎችን የሚልከው ክፍል) ምንጊዜም "0 ክፍያ" ያገኝ ነበር። query ው ተስተካክሏል፤ አሁን pending ክፍያዎችን ያገኛል።
- **Self-destruct ተወግዷል።** ከዚህ በፊት Firebase የስህተት መልዕክቱ `unauthenticated` ወይም `invalid_argument` ከያዘ worker ኡ **ሁሉንም የስልኩን ክፍያዎች ይሰርዝ**፣ businessId ን ያጠፋ እና ሌላ ስራ ሁሉ ይሰርዝ ነበር። አሁን በFirebase/auth/rules ስህተት ምክንያት ምንም ክፍያ አይሰረዝም።
- **PERMISSION_DENIED ምክንያት ተለይቷል፦** `firestore.rules` `amountMinor >= 1000` (10 ብር) ይጠይቃል፤ የተላከው 1 ብር (100 minor) ነበር።

## 2. Source-based diagnosis

### 2.1 Pending query (NativePaymentDatabase.getAndLockPendingSync)
```
selection: "(sync_status = ? OR sync_status = ?) AND business_id = ?"   // 3 placeholders
args:      arrayOf(STATUS_PENDING, STATUS_SYNCING)                        // 2 args
```
The third placeholder was bound to NULL -> `business_id = NULL` is never true -> 0 rows, always.
Owner device log confirmed: `WORKER_PENDING_LOCKED count=0` right after an event was set pending.
Rows locked as `processing` were also never selected again (stranded after a killed run).

### 2.2 Destructive paths (FirestoreSyncWorker)
| Path | Old behavior | Risk |
|---|---|---|
| `isPermanentFirebaseError` (message contains `unauthenticated`/`invalid_argument`) | `clearPersistentBusinessId` + `wipeAllData()` (DELETE all events + dedup) + `cancelAllWork()` + `failure()` | All unsent payments on the phone lost; dormant only because the query found 0 rows |
| `isPermissionDeniedError` after 5 attempts | `moveEventsToFailed(businessId)` — marks **every** pending row of the business failed | One bad payment fails all others |
| PERMISSION_DENIED branch | locked rows left `processing` | stranded forever |
| transient network error | `incrementSyncAttempt` -> `failed` after 5 | payments failed just for being offline |
| batch commit | all-or-nothing | one rejected doc blocks the whole chunk |
| `ExistingWorkPolicy.APPEND` | after a `failure()`, appended work fails too | sync silently stops |

### 2.3 PERMISSION_DENIED (owner log, immediate sync)
Attempted path: `businesses/{businessId}/paymentEvents/{transactionId}` via `set(..., merge)`.
`firestore.rules` (blob `ae32751`) `paymentEvents` **create** requires all of:
1. `isBusinessOwner()` — `businesses/{businessId}.ownerId == request.auth.uid`
2. `!isDailyLimitReached()` — `todayEventCount` < 20 (free) / 50 (premium) on the same UTC day
3. `businessId` field == path id; `eventId` field == document id
4. keys `eventId, businessId, provider, amountMinor, sourceEventTime, createdAt` (all built by `buildFirestoreDocument`)
5. `createdAt`, `sourceEventTime` are timestamps (converted by `toTimestamp`)
6. **`amountMinor >= 1000 && <= 5000000`** (10 – 50,000 ETB)
7. `provider in ['cbe_birr','telebirr','awash','mpesa','manual']` (parser emits `telebirr`)

`update: false`, `delete: false`.

**Conclusion:** owner sent **1 ETB = 100 minor < 1000** -> condition 6 fails -> PERMISSION_DENIED. This alone explains the log.
Conditions 1/2 cannot be checked from the phone log; they are not needed to explain it. Retest with >= 10 ETB.
Second (latent) cause found: because `update: false`, a `set(merge)` on a document that **already exists** (e.g. immediate write acknowledged late, then retried) is also PERMISSION_DENIED. The worker now handles this (2-step check below).
**Rules were not changed.**

## 3. Exact behavior changes

### NativePaymentDatabase.kt
- `getAndLockPendingSync`: `business_id = ? AND sync_status IN (?, ?, ?)` with `arrayOf(businessId, PENDING, SYNCING, PROCESSING)`; failure log sanitized.
- `wipeAllData()` **removed** (only caller was the worker self-destruct; verified across all 10 Kotlin files in the package; MainActivity exposes no channel for it).
- New `releaseProcessingLocks(businessId)`: `processing -> pending` for that business. No delete.

### FirestoreSyncWorker.kt
- Safety contract: never deletes local payments, never clears businessId, never cancels other work on Firebase/auth/rules errors.
- Auth pre-check **before** locking rows: no user -> `WORKER_AUTH_MISSING`, `retry()`, nothing touched.
- `finally { releaseProcessingLocks; close }` on every run end.
- Failure classified by `FirebaseFirestoreException.code` (not message text):
  `PERMISSION_DENIED`/`INVALID_ARGUMENT` -> REJECTED; `UNAUTHENTICATED` -> AUTH; everything else -> TRANSIENT.
- Batch TRANSIENT/AUTH -> `retry()`; rows return to pending; **no attempt counted**.
- Batch REJECTED -> retry that chunk **one document at a time**:
  - success -> synced
  - rejected -> `get(Source.SERVER)`: document exists -> synced (already in cloud); otherwise `incrementSyncAttempt` (existing logic: `pending`, then `failed` after the retry window). **Row kept.**
  - transient during isolation -> stop, `retry()`.
- Rejected rows still pending -> `retry()` (WorkManager exponential backoff from 10 s).
- `ExistingWorkPolicy.APPEND` -> `APPEND_OR_REPLACE` (work-runtime-ktx 2.9.1 supports it).
- Removed: `isPermissionDeniedError`, `isPermanentFirebaseError`, `moveEventsToFailed` call, self-destruct.
- New logs are fixed codes + counts + exception class + Firestore code only (no IDs/amounts/names).

**Not changed:** firestore.rules, Firestore paths, document fields, immediate sync (`FirestoreSyncManager`), parser, listener/SMS gate, dedup, schema, UI, identity, entitlements, matching (Task 6), `packageName` shadowing (separate follow-up). No new dependency.

## 4. 📁 የተነኩ ፋይሎች
| | ፋይል |
|---|---|
| ✏️ | `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncWorker.kt` |
| ✏️ | `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` |
| ✏️ | `.kiro/PROGRESS.md` (one appended row) |
| 🆕 | `.kiro/work/STEP2-TASK_SYNC_RECOVERY.md` (this doc) |
| 🗑️ | none (file-level). Method `wipeAllData()` removed from code. |

## 5. ✅ Verified vs 📋 not verified
| | |
|---|---|
| ✅ static | base blobs = `6155c1f` (Worker `e13d72d`, DB `b32d56f`, PROGRESS `9065a5b`); patch apply/reverse byte-identical (offline Python fixture); no trailing whitespace/CR in added lines; brace/paren balance unchanged; no remaining `wipeAllData`/`cancelAllWork`/`clearPersistentBusinessId` in worker/DB; new log lines contain no IDs/amounts/names; rules read |
| 📋 not run | Kotlin compile, Gradle, flutter analyze/test/build, device test, real `git apply` |

## 6. ⚠️ Risks / owner decisions
- **Upload scope (owner decision, Task 6 — not entered):** the immediate sync path already uploads **every** captured payment to `businesses/{id}/paymentEvents`. This patch does not change *what* is uploaded; it makes offline/failed payments reach the cloud the same way. After installing, payments stuck as `pending` from earlier will upload once (up to the rules daily limit). If the owner wants only employee-request-matched payments in the cloud, that is a separate Task 6 design decision.
- Payments rejected by rules (e.g. < 10 ETB, daily limit reached) are retried with backoff and become `failed` after the existing retry window. They stay on the phone. Daily-limit rejections may become `failed` even though they would pass the next day.
- `senderName` is part of the uploaded document (pre-existing; not changed here).
- `processing` is now re-selectable; safe because runs of this unique work are chained (`APPEND_OR_REPLACE`) and the immediate path does not use `processing`.
- `MAX_RETRY_ATTEMPTS`/`RETRY_WINDOW_MS` constants are now unused (compiler warning only).
- Cancellation of a run is treated as TRANSIENT -> rows released to pending.

## 7. 🧪 Owner device test (debug build, `fix/step2-sync-recovery`)
1. Online, app open -> Telebirr **>= 10 ETB** -> `SYNC_IMMEDIATE_SUCCESS`; Firestore document exists.
2. Airplane mode -> swipe-away -> **>= 10 ETB** -> payment visible locally (pending). Network on -> `WORKER_PENDING_LOCKED count=1` (**not 0**) -> `WORKER_BATCH_SYNCED count=1`; Firestore document exists.
3. Online -> **1 ETB** -> `SYNC_IMMEDIATE_FAILED ... code=PERMISSION_DENIED` -> worker `WORKER_BATCH_COMMIT_FAILED kind=REJECTED` -> `WORKER_ISOLATION_RESULT ... rejectedRetry=1`. Payment **stays** in the UI; `IDENTITY_BUSINESS_READ present=true` keeps appearing; no `SELF_DESTRUCT` anywhere.
4. Airplane mode -> 1 ETB + 15 ETB -> network on -> 15 ETB synced, 1 ETB retried (`synced=1 ... rejectedRetry=1`).
5. Count local payments before and after tests 3–4: same number (nothing deleted).
6. logcat contains no names, amounts, references, businessId or UID **from PayBirr tags** (Firebase SDK's own `W/Firestore` line may still print the document path — not from our code).

🚫 No clear-data, uninstall, reset or `git clean`.

## 8. ➡️ ቀጣይ
Owner reviews -> committing agent applies on `fix/step2-sync-recovery` -> owner runs §7 -> new PROGRESS row. Follow-ups: `packageName` shadowing (small separate task); upload-scope decision (Task 6).
