# Small tasks — a cheap AI can do them

> **Purpose:** A register of small, self-contained pieces of work.
> **Created:** 2026-10-11 (with the owner's one-time permission)
> ⚠️ This is a **work tracker** only. It is **not** a source of rules or policy.

## ✅ When it is allowed — **all four** must be true

| | Criterion |
|---|---|
| 1 | Touches **≤2 files** |
| 2 | **Needs no owner decision** — nothing to choose, nothing to weigh up. (Deleting needs Rule 4 permission → that is a decision.) ⚠️ This is **not** the same as approval: since 2026-10-11 **every** task still needs the owner's approval before work starts |
| 3 | Does **not** touch **auth** · **payment storage/scope** · **sync** · **security** |
| 4 | Does **not** wait on a phone-test result or a sample |

🔴 **If even one is not met → [`SIDE_TASKS.md`](SIDE_TASKS.md).** If you are not sure → `SIDE_TASKS` + "Verify the location".

## 🕐 When to do it (WHEN-TO-DO)

| | Rule |
|---|---|
| 🔴 | cross-account data · loss of money/data · security → **stop the current task; make this its own task now.** 🛑 Still tell the owner first (full detail) and wait for approval before starting work — the owner's rule of 2026-10-11 applies to ANY task. (Such an issue **cannot** live in this file — it goes to `SIDE_TASKS`) |
| 🟠 | → [`SIDE_TASKS.md`](SIDE_TASKS.md). After a MASTER_GUIDE task is merged, the owner picks **at most one** |
| QUICK | 🛑 **At any count — do not work immediately.** (The owner's word of 2026-10-11: **not only for 3–5**) 1. Tell the owner (show the full list / plan — 🚫 do not shorten it to one line) 2. Wait for approval 3. Only then work. **One issue = one commit**; it is tested; merge |
| 🔎 | If you find an out-of-scope issue: **do not fix it now, and do not record it silently either.** 1. First tell the owner everything (what · where · why — 🚫 do not shorten it to one line) 2. Then register it in `SIDE_TASKS`/`QUICK_TASKS` (next free ID) 3. **Show what you registered** (the ID + the row) |
| Step | A MASTER_GUIDE Step counts as "done" only if its own 🔴/🟠 items are finished **or the owner has explicitly delegated them** |
| Branch | **Only one unmerged branch at a time** (since 2026-10-11) |

## 📏 ID and row rules

1. **An ID never changes, is never deleted, is never merged.**
2. A new issue → **the next free number**, in one sequence **shared** by `SIDE_TASKS`/`QUICK_TASKS`. Find it by scanning the highest number used in **both** files — never trust a number written in this rule. As of **2026-11-05** the highest used is `O113` (in `SIDE_TASKS.md`), so the next free is **`O114`**, then `O115` …. An existing number is never reused.
3. ☑ happens **only after the owner's phone test**, **with a commit hash**. A finished item moves to **✅ Completed** — it is not deleted.
4. ⚠️ `S1`/`S2` are **not the same** as `S1-1`…`S2-10` (Stage 1/2) in [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md).

### Format

```
- [ ] **ID** severity | Order: N | Found in: <Step/Task> | Date: YYYY-MM-DD
      One-line description. Note: short note → link
```

---

## 📋 List

- [x] **O118** 🟢 | Order: 5 | Found in: owner's `flutter analyze` after R4 §19 | Date: 2026-11-07 → **closed 2026-11-11 on owner instruction**
      `test/owner_home_connection_badge_test.dart` (lines 7, 8, 12, 16) still calls `decideNetStatus(hasNetwork:, reachable:)`, but §7z (`5fff48c`) changed it to `probe: ProbeResult` (`connection_badge.dart:38-41`). The §7z doc says the test was updated, yet the commit does not contain it → 8 analyzer errors and `flutter test` cannot compile this file. Test only; the app build is not affected. Fix: rewrite the 4 calls with `ProbeResult.ok / noAnswer / noRoute` (+ one case: network on, `noRoute` → none). Not caused by R4.
      **Status 2026-11-07 (owner: "fix it"):** test rewritten to the §7z API (4 cases + `noRoute` → none); app code untouched. Parse only; `flutter analyze` / `flutter test` to be run by the owner.
      **Status 2026-11-11 — closed on owner instruction:** evidence is the second AI's run on base `e4203e5` (branch `ai2/flutter-fixes`, merged in `5237c65`): full `flutter test` 389 passed / 0 failed (this file included), `flutter analyze` 0 errors. Not re-run by the owner or by Hoplite.
- [x] **O119** 🟢 | Order: 6 | Found in: SIDE_TASKS `O8` (capture off the main thread) | Date: 2026-11-08 → **closed 2026-11-10 on owner instruction** (base `2c4681b`; commit hash and owner Gradle run still pending)
      Kotlin unit tests (`android/app/src/test`) cannot run through Gradle: `android/app/build.gradle.kts` has no `testImplementation` at all (not even JUnit); `NotificationQueueHelperTest.kt` tests a class `NotificationQueueHelper` that exists nowhere in `android/`; it and `NotificationFilterTest.kt` use Robolectric/Mockito, which are not dependencies. The app build is not affected. The pure-JVM `CaptureQueueTest` was run outside Gradle instead (kotlinc 2.3.20 + JUnit 4.13.2: 15/15). Note: fix = add `testImplementation("junit:junit:4.13.2")` and repair or remove the two stale tests → **owner's decision** (new dependency, Rule 2; removing files, Rule 4) · `O8`
      **Status 2026-11-10 (owner approved option A):** `build.gradle.kts` + `testImplementation("junit:junit:4.13.2")` only (no other dependency, no upgrade). Removed `NotificationQueueHelperTest.kt` (its class was replaced by `CaptureQueue`, covered by `CaptureQueueTest`) and `NotificationFilterTest.kt` (built on the same missing class + Robolectric/Mockito; could not compile, so it verified nothing). Both stay readable in git at `2c4681b`. The 7 remaining tests use JUnit4 only. ⚠️ **Coverage gap left by `NotificationFilterTest` (capture area, main AI's scope — not rewritten):** sender 127 / CBE / CBEBirr accepted, unknown sender rejected, word boundary (`MACBETH` ≠ CBE, `9812700` ≠ 127), OEM-modified 127 sender, 127 without currency (promo) rejected, Birr/ETB/ብር and case-insensitive currency, personal "500 ብር አበድረኝ"/"ብር ወደሃል" rejected, trusted package `cn.tydic.ethiopay` (with/without currency), unknown package rejected, null/empty text and null `StatusBarNotification` safe, unique id per event. **Owner run:** `flutter build apk --config-only` once (creates `android/gradlew`), then `cd android && ./gradlew :app:testDebugUnitTest` → expect 7 test classes, `CaptureQueueTest` 15/15. If `QuotaPauseTest` fails with "Method … not mocked", report it — do not add `isReturnDefaultValues` without review.
- [x] **O129** 🟢 | Order: 7 | Found in: owner phone test of SIDE `O125` (`flutter run`) | Date: 2026-11-18 → **closed 2026-11-27 on owner instruction** (owner-stated: done; not re-run by the AI)
      **Flutter 3.50 refuses the project's Gradle 9.1.0.** The owner's `flutter run` (Flutter 3.50.0 / Dart 3.14.0) failed: "Your project's Gradle version (9.1.0) is lower than Flutter's minimum supported version of 9.3.1" (`android/gradle/wrapper/gradle-wrapper.properties:5` `gradle-9.1.0-all.zip`, unchanged since the first commit `ddaeac7`). Workaround today, no file change: `flutter run --android-skip-build-dependency-validation`. Fix idea (not done): that one line → `gradle-9.3.1-all.zip` (AGP 9.0.1 / Kotlin 2.3.20 unchanged); the owner builds and checks the phone (no Dart/Kotlin change). Owner 2026-11-18 «መዝግበው»: register only — the work still needs approval. Not part of `O125`.
      **Status 2026-11-27 — closed on owner instruction («ዝጋው ስለሰራነው»):** the owner upgraded on branch `fix/o132-multi-sms-burst` in commit `487e886` — `gradle-wrapper.properties` → `gradle-9.5.0-all.zip`, `android/settings.gradle.kts` → AGP `9.3.1` + Kotlin `2.4.20` (Flutter 3.50.1 minimums; goes beyond the 9.3.1-only idea above). ⚠️ At closing time `main` (`5923cde`) still has `gradle-9.1.0`: the fix reaches `main` only when the owner merges that branch, which also brings the O132 code. Build / `flutter run` without `--android-skip-build-dependency-validation`: owner-stated, not run by the AI (Rule 14).


> ℹ️ 2026-11-05: O42, O47, O55 and O80 moved to ✅ Completed below (rows unchanged except O80 status).

> ℹ️ Before 2026-10-14 this register was empty:
>
> All **43 items that were known on 2026-10-11** — those in `STEP2-OPEN_ISSUES.md` plus the owner's list of 2026-10-11 — were tested against the four criteria above, and **none passed**: each one touches auth · payment storage/scope · sync · security, or waits on an owner decision, a sample, or a phone test. So they all live in [`SIDE_TASKS.md`](SIDE_TASKS.md).
>
> (`O31`–`O35`, registered on 2026-10-11/12, are documentation items and also live in `SIDE_TASKS`. For the current totals see the table at the bottom of this file.)
>
> **An empty register is valid.** A new small issue gets added here. Every issue is done **one at a time, in order**; before work starts the owner is told and their approval is awaited (not only for 3–5 — the same holds for a single item).

---

## ✅ Completed

> A row is never deleted. ☑ means **the owner's phone test passed**, with a commit hash.

- [x] **O42** 🟢 | Order: 1 | Found in: Documentation — `.kiro` root cleanup | Date: 2026-10-14 → **done 2026-10-15** · `ec42ad3` (docs only — 8 references now `archive/…`; history text unchanged; no phone test applies)
      `COMPLETE_PROJECT_STATUS.md` and `WHERE_WE_ARE.md` moved to `.kiro/archive/` on 2026-10-14, but `MASTER_GUIDE.md` still cites their **old root paths in 8 places**. Listed by section, because line numbers shift (numbers valid 2026-10-14): header "የሚተካቸው" (5) · §0.3 stale table (54, 55) · §2.3.1 (154) · §3.3.1 (213) · §4.1 (283) · §4.2 (295) · §8.2 "⚠️ ታሪክ ብቻ" (758). Mostly names or history only — fix the path, never rewrite the history. Note: **`MASTER_GUIDE.md` only** — leave the historical `reviews/*.md` and `archive/WHERE_WE_ARE.md` itself untouched. The `.kiro/README.md` FCM wording is a separate open item in [MASTER_GUIDE §5.0.F](../MASTER_GUIDE.md) → not registered here.
- [x] **O47** 🟢 | Order: 2 | Found in: Step 4 / Task 4 review | Date: 2026-10-15 → **done 2026-10-15** · `e3798d3` (merged in PR #4; docs only — no phone test applies)
      [`STEP4-TASK4.md`](STEP4-TASK4.md) §4 (row 🧪) tells the owner to run `git apply step4_task4_employee_form_and_limits.patch`, but **no patch by that name ever existed** — the file that was briefly at the repo root was `step4_task4_employee_form_and_limits_numbers_fixed.patch`, and it is gone as of 2026-10-15. The work is already committed (`3b96e59`), so the instruction should just say so and keep only the two verification commands (`flutter test test/task4_employee_request_form_test.dart` · `flutter analyze`). Note: **one file**, wording only — no ID, no result claim and no other row is changed; the ✅/📋 verification split stays exactly as written.
- [x] **O55** 🟠 | Order: 3 | Found in: owner phone test of `O43` (PR #7) | Date: 2026-10-16 → **done 2026-10-21** · `2275153`
      `lib/owner_screens/manage_employees_page.dart` `_onAddEmployeePressed()` (:76-78) does `if (_employees.length >= _employeeLimit) return;` — at the limit the "ሰራተኛ ጨምር" button only turns grey with a 🔒 and **does nothing**; it never offers Premium. Dashboard (`showPremiumDialog`) and Home (`showPaymentLimitExceededSheet`) already show the upgrade prompt. Fix: at the limit call `showPaymentLimitExceededSheet(... usedCount: _employees.length, limitCount: _employeeLimit, isPremium: _isPremiumUser, isHardBlock: true, onSeePlans: → PaymentPremiumPage)`, same as `today_payments_page.dart` `_onAddEmployeeFromHome()`. 1 file, no rules/auth/payment change; numbers from Entitlements (Rule 13). **Status 2026-10-16: code written** (`fix/o55-manage-employees-premium-prompt`); Owner phone test found payment wording and grey Free CTA incorrect; owner approved expanded scope for employee-specific sheet text, Entitlements-backed benefits, blue Free CTA and disabled grey/locked Premium-at-cap CTA in Manage Employees (Home employee prompt aligned). **Correction code written**, static checks only; Flutter/Gradle/device retest pending, checkbox stays unchecked.
      ✅ Owner phone test 2026-10-21 (build `2275153`): employee-specific Premium prompt shown at the limit.
- [x] **O80** 🟢 | Order: 4 | Found in: Step 4 / Task 6 part B2-1 (docs) | Date: 2026-10-26 → **done 2026-11-05** (docs only — no phone test applies; commit hash: add after the owner commits the R4 diff)
      [`STEP4-TASK6.md`](STEP4-TASK6.md) header line "Status" still says "part A code written (2026-10-21) … Parts B and C not started". Parts A v6, B1, B2-1, B2-2 exist as diffs (not phone-tested). One line, docs only; status authority stays `PROGRESS.md`. Note: owner told 2026-10-26
      **Status 2026-10-26 — done in the docs (no phone test applies):** header line corrected; diff `paybirr-O79-O80-2026-10-26.diff`.
      **Status 2026-11-03:** `STEP4-TASK6.md` header updated again (parts A + B in code, part C scope → §7q). Not ticked: no commit hash yet.
      **Status 2026-11-05:** the header had gone stale again (still said "in progress … part C not started" although Task 6 closed in §8c). Corrected in the R4 diff: closed 2026-11-05, `O105` pending, Task 7 ⏸️ V2 → [STEP4-TASK_R4](STEP4-TASK_R4.md)

---

## 🔗 Other registers — links only

> 🚫 **The content of these is not copied here.**

| Register | What it holds |
|---|---|
| [`SIDE_TASKS.md`](SIDE_TASKS.md) | Work found outside MASTER_GUIDE — **54 active · 5 done** (counted 2026-10-16: 46 `O` · 6 `R` · 2 `S` open; done = `S1` `O2` `O12` `O16` `O44`) |
| [`RUNTIME_DATA_POLICY.md`](../RUNTIME_DATA_POLICY.md) §10 · §11 | `G1`–`G27` gaps · `Q-D1`–`Q-D11` — the authority on **POLICY vs GAP** |
| [`DEFERRED_TASKS.md`](../DEFERRED_TASKS.md) | #1 Gradle/APK · #2 Rules Playground · #3 crash-loop worker |
| [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md) | `S1-1`…`S2-10` (Stage 1/2) — a **separate ID system** |
| [`PROGRESS.md`](../PROGRESS.md) | **the only** authority for "where are we" |