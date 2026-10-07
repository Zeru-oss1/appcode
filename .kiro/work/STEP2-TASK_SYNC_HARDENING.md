# Step 2 — Sync hardening (critic review of 95f4f86)

> **Status: code prepared — NOT compiled, NOT device-tested.**
> Base: `fix/step2-sync-recovery` @ `95f4f8632db4dcc94782c5f9d50b58b8b782d9fa`.
> Branch: `fix/step2-sync-hardening`. Do not merge before the owner's build + device test.

## 1. Why
An external critic reviewed the sync-recovery commit `95f4f86`. Each point was checked
against the source code, `firestore.rules` and the WorkManager behaviour. Correct
points were applied; incorrect ones were rejected with the reason recorded here.

## 2. Critic points and decisions

| # | Critic point | Decision | Reason / what changed |
|---|---|---|---|
| 1 | `APPEND_OR_REPLACE` kills the running worker | ❌ Rejected | `APPEND_OR_REPLACE` appends behind unfinished (enqueued/running) work; it only replaces a predecessor that already FAILED or was CANCELLED. `KEEP` would drop a request made while a run is active; `APPEND` would fail every request appended to a failed run. Policy kept, comment clarified. |
| 2 | Auth missing -> `retry()` forever (battery, Fail Closed) | ✅ Accepted | Bounded: `MAX_AUTH_RUN_ATTEMPTS = 3`, then `failure()`. Same bound for `UNAUTHENTICATED` during writes. Data is untouched; `setBusinessId` (login) enqueues a fresh run. Transient / fatal errors are also bounded (`MAX_TRANSIENT_RUN_ATTEMPTS = 8`). |
| 3 | `existsOnServer` read may be denied -> "absent" -> re-send | 🟡 Partly | Premise wrong: rules give the owner `read` on `paymentEvents` with the same `isBusinessOwner()` as `create`, and `set()` never returns `ALREADY_EXISTS`. Real defect found: ANY error (offline, timeout) was read as "absent" and counted an attempt. Now tri-state: `EXISTS` -> synced, `ABSENT` (incl. read PERMISSION_DENIED) -> counted, `UNKNOWN` -> stop + bounded retry, not counted. Re-sending an existing document is harmless (same document ID, `update: false`). |
| 4 | `INVALID_ARGUMENT` merged with `PERMISSION_DENIED` | ✅ Accepted | New kind `INVALID_DATA` (server `INVALID_ARGUMENT` + SDK client-side `IllegalArgumentException`): separate `WORKER_INVALID_DATA` log, row marked `failed` immediately with fixed reason `SYNC_INVALID_DATA` (kept on phone, no useless retries). An invalid document path is caught per row (`SYNC_INVALID_DOCUMENT_PATH`) so one bad ID cannot block the queue. |
| 5 | `releaseProcessingLocks(businessId)` releases other runs' rows | ✅ Accepted (hardening) | Now `releaseProcessingLocks(ids)` releases only the rows this run locked. `processing` became a lease (RDP: `processing` = lease): locking stamps `last_sync_attempt`; another run takes a `processing` row only after 15 min (`PROCESSING_LEASE_MS`). "Double send corrupts accounting" is not accurate (same doc ID; rules `update: false`), but the hardening is correct. |
| 6 | Doc claims completion without a build | ❌ Premise rejected / ✅ process accepted | The doc said "Code prepared; device verification pending" and listed no build. Process rule adopted: no merge to `main` before owner build + device test; build/device status is reported honestly. `APPEND_OR_REPLACE` exists since WorkManager 2.4.0; project uses 2.9.1 (and a missing API is a compile error, not a runtime crash). |

## 3. Extra hardening (found during review)
- Run budget `RUN_BUDGET_MS` = 6 min: WorkManager stops a worker after ~10 min; the worker now stops itself earlier and retries cleanly (rows released).
- Removed unused `MAX_RETRY_ATTEMPTS` / `RETRY_WINDOW_MS`.

## 4. Changed files
- `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncWorker.kt`
- `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` (`releaseProcessingLocks(ids)`, lease in `getAndLockPendingSync`, new `markSyncFailed`)
- `.kiro/PROGRESS.md` (one log row + bug-table rows), this doc, `.kiro/work/STEP2-OPEN_ISSUES.md`

Not touched: `firestore.rules`, Firestore paths/fields, immediate sync, parser, listener, dedup, schema version, UI, identity, Task 6 matching, packageName.

## 5. Validation
- Done: static review, Python apply/compare fixture against the exact `95f4f86` blobs, brace/paren balance, no trailing whitespace in added lines.
- NOT done: Kotlin compile, Gradle, `flutter build`, device test.

## 6. Owner device test (debug build of this branch)
1. Online, >= 10 ETB -> `SYNC_IMMEDIATE_SUCCESS`; document in Firestore.
2. Airplane mode -> swipe app -> >= 10 ETB -> network on -> `WORKER_PENDING_LOCKED count=1` -> `WORKER_BATCH_SYNCED count=1`.
3. Online, 1 ETB -> `WORKER_ISOLATION_RESULT ... rejectedRetry=1`; payment stays in UI.
4. Airplane mode -> 1 ETB + 15 ETB -> network on -> `synced=1 ... rejectedRetry=1`.
5. Log out (or test account without session) + pending row -> at most 3 `WORKER_RETRY reason=AUTH_MISSING` then `WORKER_RETRY_EXHAUSTED`; payment count unchanged. Log in again -> worker runs and uploads.
6. Count payments before test 3 and after test 5: never fewer.
7. PayBirr tags: no name, amount, reference, businessId or UID.
