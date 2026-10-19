# Work found outside MASTER_GUIDE

> **Purpose:** A register of work found while doing a MASTER_GUIDE task that is **outside** that task.
> **Created:** 2026-10-11 (with the owner's one-time permission) · Source: [`STEP2-OPEN_ISSUES.md`](STEP2-OPEN_ISSUES.md) (frozen) + the owner's list of 2026-10-11
> ⚠️ This is a **work tracker** only. It is **not** a source of rules or policy. None of the items below was fixed by this document.

## 🕐 When to do it (WHEN-TO-DO)

| | Rule |
|---|---|
| 🔴 | cross-account data · loss of money/data · security → **stop the current task; make this its own task now.** 🛑 Still tell the owner first (full detail) and wait for approval before starting work — the owner's rule of 2026-10-11 applies to ANY task |
| 🟠 | After **every 2 merged MASTER_GUIDE tasks (at the latest after 3)**, **before** the next one starts — the owner picks **at most one** (or "none right now"). (Owner's change of 2026-10-12; before: after every task) |
| QUICK | → [`QUICK_TASKS.md`](QUICK_TASKS.md). 🛑 **At any count — do not work immediately.** (Since 2026-10-11: **not only for 3–5**) 1. Tell the owner (show the full list — 🚫 do not shorten it to one line) 2. Wait for approval 3. Only then work. One issue = one commit; it is tested; merge |
| 🔎 | If you find an out-of-scope issue: **do not fix it now, and do not record it silently either.** 1. First tell the owner everything (what · where · why — 🚫 do not shorten it to one line) 2. Then register it (next free ID) 3. **Show what you registered** (the ID + the row) |
| Step | A MASTER_GUIDE Step counts as "done" only if its own 🔴/🟠 items are finished **or the owner has explicitly delegated them** |
| Branch | **Only one unmerged branch at a time** (since 2026-10-11; existing ones → `O30`) |

## 📏 ID and row rules

1. **An ID never changes, is never deleted, is never merged.** If two issues look alike — both stay, linked through `Note`.
2. A new issue → **the next free number**. Find it by scanning the highest number used in **both** `SIDE_TASKS.md` and [`QUICK_TASKS.md`](QUICK_TASKS.md) — never trust a number written in this rule. As of **2026-10-16** the highest used is `O55` (in `QUICK_TASKS.md`), so the next free is **`O56`** · `S8` · `R7`. An existing number is never reused.
3. ☑ happens **only after the owner's phone test**, **with a commit hash**. A finished item moves to **✅ Completed** — it is not deleted.
4. ⚠️ `S1`/`S2` in this document are **not the same** as `S1-1`…`S2-10` (= Stage 1/2) in [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md). Do not run a global find-and-replace.
5. `O24` is **unused** (withdrawn 2026-10-11, unverified).

### Format

```
- [ ] **ID** severity | Order: N | Found in: <Step/Task> | Date: YYYY-MM-DD
      One-line description. Note: short note → link
```

---

## 🔴 Urgent

- [ ] **O1** 🔴 | Order: 1 | Found in: Step 2 / session cleanup | Date: 2026-10-07
      Revoke all GitHub tokens shared in chat. Note: owner action outside the repo — immediately
- [ ] **O5** 🔴 | Order: 4 | Found in: Step 2 / PROGRESS 2026-10-03 | Date: 2026-10-07
      Amharic bank SMS is not read; the Amharic "ተልኳል" (sent) can be counted as income. Note: an Amharic sample is needed (Rule 5/6) → [RDP §10](../RUNTIME_DATA_POLICY.md) `G23`
- [ ] **S2** 🔴 | Order: 5 | Found in: Step 2 / sync-hardening §6 | Date: 2026-10-07
      Phone tests remain: **offline→online worker** and **1-birr rejection**. Note: the logout part was tested on 2026-10-10; the two are **not tested** → [SYNC_HARDENING §6](STEP2-TASK_SYNC_HARDENING.md)
- [ ] **O41** 🔴 | Order: 44 | Found in: Step 2 / Junk-SMS phone test | Date: 2026-10-12
      **Fake payment accepted (owner's phone test, 2026-10-12):** the owner saved another phone's number in Contacts under the name `127`, sent a copied Telebirr payment text from it, and Paybirr **stored it as a payment**. Cause: `PaybirrNotificationListenerService.kt` takes the sender from the notification **title** (`EXTRA_TITLE`), which is the **contact name** when the number is saved — not the real SMS address. Title `127` → `providerHint = "telebirr"` → `NativePaymentParser.parseTelebirr` → `PARSED`. A contact name starting with `telebirr` has the same effect (`providerHint.startsWith("telebirr")`). Same test: "500 ብር አበድርኝ" from an ordinary number was **rejected** ✅; a number that only *contains* `127` is not parsed (`PROVIDER_UNSUPPORTED`). Note: **owner's decision 2026-10-12: only sender 127 is accepted; Telebirr app notifications and other names are not read for now** (the package gate already accepts only the default SMS app) → `O17`. The fix needs a real-sender check that a contact name cannot fake — a separate owner-approved 🔴 task. The test row may also be in the cloud because of `O3`; the local test row is not deleted without Rule 4 permission · `O40` · `O17` · `O4`
- [ ] **R7** 🔴 | Order: 56 | Found in: Step 4 / O52 planning — reading `firestore.rules` | Date: 2026-10-18
      `connections` update (employee accept/reject): the rule only checks that the caller writes his **own** uid into `employeeUid`; it never checks that the caller's OTP-verified phone equals `employeePhoneNumber`. Any signed-in user could accept (or reject) another person's pending invitation and become that shop's employee (invitations are readable by every signed-in user → `R4`). Today the impact is small because employees read no shop data, but `O52`/Task 6 give employees access to shop requests/results, so this must be closed first. Fix: require `request.auth.token.phone_number == resource.data.employeePhoneNumber` (rules only, no app code). Emulator 2026-10-18: old rules 3 attacks succeed, new rules 7/7 pass · Rule 12/18 · `R4` · `O52`
      **Status 2026-10-19:** fix merged `273b66b`, rules deployed by owner 2026-10-18. ☐ waits for phone test: invited phone accepts ✅ · another phone cannot accept ❌.

## 🟠 Next

- [ ] **O28** 🟠 | Order: 6 | Found in: Step 2 / owner's list (N12) | Date: 2026-10-11
      Employee logout (`clearSession`) — G1 covered the owner **only**. Note: **must be done before any employee-feature testing or release.** `employee_more_dialogs.dart:92` calls `clearSession()`; coverage by G1's teardown is not confirmed
      **Checked 2026-10-19 (`6a4fc61`):** still open. `clearSession()` stops listeners but does **not** call Firebase `signOut`, bump `scopeGeneration`, or clear `businessId` (comment: same-device session lock). Owner decision needed: should employee logout be a full sign-out like the owner's (G1)?
      **Status 2026-10-19 — code written (owner decision: full sign-out like the owner):** employee More page + drawer now have "አፑን ቆልፍ" (`lockApp`, PIN) and "ከአካውንት ሙሉ በሙሉ ውጣ" (`signOutFully`, OTP to return, employee wording); old `showLogoutConfirmDialog` removed (owner-approved); `offline_gate_screen` logout → `signOutFully()`. Not phone-tested → [work doc](STEP4-TASK_O52_PART2.md) · `O57`
- [ ] **O56** 🟠 | Order: 57 | Found in: Step 4 / O52 part 1 code reading | Date: 2026-10-18
      Re-inviting an employee after the owner cancelled: `createConnectionRequest` (`lib/services/firebase_service.dart`, "Check 3") updates the cancelled `connections` doc back to `status: 'pending'`, but `firestore.rules` lets the owner change status only pending→cancelled, so the update is denied and the owner sees "error, try again". That query (`employeePhoneNumber`+`ownerUid`+`status`+`orderBy requestedAt`) also has no composite index. Note: found by reading only, **not tested on a phone**. Likely fix: create a new invitation instead of reviving the old one (no rule relaxation) · `R7` · `O52`
      **Status 2026-10-19 — code written:** "Check 3" (revive cancelled) removed from `createConnectionRequest`; re-invite after cancel creates a new invitation. Rules unchanged; emulator: revive denied / fresh invite allowed. Not phone-tested → [work doc](STEP4-TASK_O52_PART2.md)
- [ ] **R4** 🟠 | Order: 7 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07
      Any signed-in user can read `connections` (it contains `employeePhoneNumber`). Note: privacy → [RDP §10](../RUNTIME_DATA_POLICY.md) `G7`
- [ ] **R3** 🟠 | Order: 8 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07
      It is not confirmed who increments `todayEventCount`; if nobody does, the daily limit never works. Note: verify first → [RDP §10](../RUNTIME_DATA_POLICY.md) `G2`
- [ ] **R6** 🟠 | Order: 9 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07
      Rules Playground test (owner allow / employee deny / cross-business deny). Note: simulator error line 244 → [DEFERRED_TASKS](../DEFERRED_TASKS.md) #2
- [ ] **O3** 🟠 | Order: 10 | Found in: Step 2 / Task 6 scope | Date: 2026-10-07
      Currently **every** payment is uploaded (including `senderName`); `FirestoreSyncWorker` **violates decision D27**. Note: the decision exists (D27, 2026-10-01); the fix is a separate, owner-approved Task 6 → [MASTER_GUIDE §5.5.3](../MASTER_GUIDE.md)
- [ ] **O17** 🟠 | Order: 11 | Found in: Step 2 / owner's list (N1) | Date: 2026-10-11
      Narrow the sender filter to **127 only**; skip Telebirr promo/PIN messages. Note: `TRUSTED_SENDERS` currently accepts **8 senders** (`PaybirrNotificationListenerService.kt:41`); **a real 127 sample is needed first** · `O4` · [RDP §10](../RUNTIME_DATA_POLICY.md) `G25`
- [ ] **O11** 🟠 | Order: 12 | Found in: Step 2 / DEFERRED_TASKS #1 | Date: 2026-10-07
      Gradle heap + APK build. Note: owner's build → [DEFERRED_TASKS](../DEFERRED_TASKS.md) #1
- [ ] **O4** 🟠 | Order: 13 | Found in: Step 2 / SMS-filter | Date: 2026-10-07
      Untested: changing the default SMS app, phone restart, the Telebirr *app* notification. Note: test together with `O17`
- [ ] **O7** 🟠 | Order: 14 | Found in: Step 2 / PROGRESS D16 | Date: 2026-10-07
      That `clearSession()` callers call `stop()` still needs an analyze/device test. Note: code written 2026-10-09 (choke point, try/catch) → [LOGOUT_LISTENER_STOP](STEP2-TASK_LOGOUT_LISTENER_STOP.md) · [RDP §10](../RUNTIME_DATA_POLICY.md) `G18`
- [ ] **O13** 🟠 | Order: 15 | Found in: Step 2 / G1 review | Date: 2026-10-09
      H1 — the `[MANDATORY]` validation was seen in the log writing `businessId=""` (`lib/services/global_error_handler.dart`; `primaryBusinessId` vs `businessId`). Note: a proposed diff exists; that it was applied and tested is not confirmed. Own review and approval
- [ ] **O14** 🟠 | Order: 16 | Found in: Step 2 / owner's report | Date: 2026-10-09
      PIN reset: the terminal says `PIN saved securely`, but the UI does not accept it; long spinner on login/new PIN. Note: root cause not yet confirmed. A separate PIN/UX task
- [ ] **O27** 🟠 | Order: 17 | Found in: Step 2 / owner's list (N11) | Date: 2026-10-11
      `FirestoreSyncManager.kt:239` → `"userUid" to resolvedBusinessId` — the **businessId** goes into a field named `userUid`. Note: in **one** place in the repo only; since it is a Firestore field, verify against rules/schema (sync path)
- [ ] **O23** 🟠 | Order: 18 | Found in: Step 2 / owner's list (N7) | Date: 2026-10-11
      Other `NativePaymentDatabase` functions that have no owner scope. Note: example: `getFailedEvents()` (`:768`) has no scope; `getFailedEventsForOwner(businessId, authUid, limit)` (`:529`) has · `O25` · [RDP §10](../RUNTIME_DATA_POLICY.md) `G8`
- [ ] **O26** 🟠 | Order: 19 | Found in: Step 2 / owner's list (N10) | Date: 2026-10-11
      The Dart foreground legacy save path in `notification_listener_service.dart` (owner-only; stops when the scope is empty). **Verify the location** — details not confirmed
- [ ] **O22** 🟠 | Order: 20 | Found in: Step 2 / owner's list (N6) | Date: 2026-10-11
      LoginPage trusted-device OTP skip / a possible redirect loop after sign-out. **Verify the location** — not seen in testing
- [ ] **O20** 🟠 | Order: 21 | Found in: Step 2 / owner's list (N4) | Date: 2026-10-11
      After the new build, the **first** login with an existing number went to profile setup; the second was correct. **Verify the location** — a retest is needed
- [ ] **O33** 🟠 | Order: 36 | Found in: Step 2 / documentation review | Date: 2026-10-12
      The 🔴 rule (in the WHEN-TO-DO table above and its copy in `QUICK_TASKS.md`) said "stop the current task and handle it now" but did not say the owner must be told first and must approve. That conflicted with the owner's rule of 2026-10-11 "owner approval for ANY task". Note: the wording was fixed in both places in the 2026-10-12 documentation-fix change (stop → tell the owner in full → wait for approval → then work). A search of `AGENTS.md`, `CLAUDE.md`, `AI_CONTEXT.md`, `copilot-instructions.md` and the steering file found no other copy of the 🔴 rule. Stays open until the owner confirms the wording after merge · documentation only
- [ ] **O34** 🟠 | Order: 37 | Found in: Step 2 / documentation review | Date: 2026-10-12
      The 2026-10-10 G1 owner decision (Lock app ≠ Logout, full sign-out rules, acceptance tests) is written only in the frozen `STEP2-OPEN_ISSUES.md` (`## G1 owner decision`), with a summary in `AGENTS.md`. It is not in `MASTER_GUIDE.md` or `RUNTIME_DATA_POLICY.md` (§10 still lists `G1` as an open gap), and `AGENTS.md` still tells every Step 2 session to read the frozen file. Note: the owner decides where the decision should live long-term · related `O29` · documentation only
- [ ] **O37** 🟠 | Order: 40 | Found in: Step 2 / R1+R2 code reading | Date: 2026-10-12
      `firestore.rules` `users/{userId}` update rule does **not** protect `isPremium`, `premiumPlan` or `premiumExpiresAt`. `lib/services/payment_limit_service.dart` reads premium from `users/{uid}` (`_checkPremiumValid`), so an owner could switch on premium features in the app himself (e.g. premium banks in `bank_filter_service.dart`). Note: the server daily limit uses the **business** document (`R2`), not this one. A separate rules task after `R1`+`R2`; **owner decides 🟠 or 🔴** · `O36`
- [ ] **O40** 🟠 | Order: 43 | Found in: Step 2 / Junk-SMS test preparation (code reading at `8319015`) | Date: 2026-10-12
      `PaybirrNotificationListenerService.kt` `isTrustedSender()` accepts a sender when its normalized title **contains** any of `127`, `8432`, `telebirr`, `cbe`, `awash`, `abyssinia`, `boa`, `dashen` (`clean.contains(it)`), not an exact match. So a private number such as `0912 70…` (contains `127`) or a contact saved under a name containing `cbe`/`boa` passes the sender gate, and its text reaches the parser. `MASTER_GUIDE.md` §3.4.2 says this was fixed with a strict `^127…$` regex — the current code does not do that (code vs document conflict; code is trusted, the conflict is registered). Note: whether a fake text from such a sender can be parsed as income (`PARSED`) is **not confirmed**; a non-parsed message is stored locally as dead-letter and not uploaded (`O18`). Measured by the Step 2 "Junk SMS rejection" phone test. **Owner decides 🟠 or 🔴** · `O17` · `O4`
- [ ] **O48** 🟠 | Order: 49 | Found in: Step 4 / owner's `flutter test` run 2026-10-15 | Date: 2026-10-15
      **7 tests have been failing for the wrong reason since at least 2026-09-04** (`4a536c0`, the last commit to touch the file). `test/notification_queue_processor_test.dart` installs its mock handler on `MethodChannel('paybirr/notifications')`, but `NotificationListenerService` really uses `MethodChannel('com.example.paybirr/notification_listener')` (`notification_listener_service.dart:60-62`). The mock therefore never intercepts and every call dies with `MissingPluginException(No implementation found for method getQueuedNotifications …)`. Owner's run 2026-10-15: **141 passed · 7 failed**, all 7 in this one file. What those 7 are supposed to guard is on the money path: max-retry (3) then delete, `PlatformException` handling, empty-queue handling, `incrementRetryCount` on parse failure (Rule 6 · Rule 8). So that behaviour is currently **unverified — the suite says "unknown", not "correct"**. Note: **not** caused by Step 4 Task 2/Task 4/`O44` — neither this test nor `notification_listener_service.dart` was touched by them (`git log 11440ab..HEAD` empty for both). One file and the channel string, but kept out of QUICK because correcting the name may expose **real** retry/delete failures that then need the owner's decision (Rule 4 before any delete-path change) · `O7` · `O8`
- [ ] **O43** 🟠 | Order: 45 | Found in: Step 4 / Task 4 review (P7/P8 scope check at `3b96e59`) | Date: 2026-10-15
      The P7/P8 fix landed in `manage_employees_page.dart` **only**; the same wrong employee limits (`_freePlanLimit = 2`, `_premiumPlanLimit = 4`) plus `PaymentLimitService().isPremium` still drive the "add employee" gate in `owner_dashboard_page.dart:347-352` (`_addEmployeeSlot`) and `today_payments_page.dart:55-56,212,220` ("ሰራተኛ ይመዝግቡ"). Manage Employees now shows `1 / 1` and blocks, while those two screens still allow 2 (free) / 4 (premium) — a user-visible contradiction **and a D9 (Free = 1) bypass from another screen**. `debugSetPremium()` (P8's pattern) also still runs in production paths: `owner_main_screen.dart:63` · `owner_more_page.dart:74` · `app_session.dart:102,134,385`. Note: `PREMIUM_SPEC.md` §9 named `manage_employees_page.dart:32-33` / `:50` only, so Task 4 itself is complete **as specified**; this is the remaining part of the same three-premium-flag problem (PREMIUM_SPEC §2.1). Line numbers valid 2026-10-15. Not device-tested. **Owner decides 🟠 or 🔴** · `O37`
      **Status 2026-10-16:** 📋 code written, not closed — both gates now read `EntitlementsService().current.maxEmployees` (branch `fix/o43-employee-limit`). ☑ only after owner phone test. `O49` (legacy `isPremium = true`) deliberately left open: removing it would show premium shops as Free on Home/Drawer/More/bank chips until those screens move to `EntitlementsService`.
- [ ] **O49** 🟠 | Order: 50 | Found in: Step 4 / Task 4 fix — premium question from owner | Date: 2026-10-16
      `lib/services/app_session.dart:62` starts the old premium flag as `static bool isPremium = true;` (left "for testing"), and `:102`/`:134` push it into `PaymentLimitService().debugSetPremium(...)`. It is **not** read from Firebase. The old screens that still use `PaymentLimitService().isPremium` (`owner_dashboard_page.dart` · `today_payments_page.dart`, see `O43`) therefore treat **every free user as premium** → up to 4 employees can be added. The phone, not Firebase, decides premium there. Line numbers valid 2026-10-16. Not device-tested. **Owner may raise to 🔴** · `O43` · `O37`
      **Status 2026-10-19:** remainder written in `6a4fc61` (owner screens + shared transaction service read `EntitlementsService`; `AppSession.isPremium` false since `91abb08`). Critic-reviewed; not phone-tested. ☐ waits for phone test: Free shows 20/7 days, Premium 50/14, expired → Free.
- [ ] **O52** 🟠 | Order: 53 | Found in: Step 4 / Task 4 fix — owner question 2026-10-16 | Date: 2026-10-16
      The employee pending queue (`_pendingQueue` in `employee_home_tab.dart`) lives **in memory only**. Closing the app, a phone restart or an aggressive background killer (Tecno/Infinix/Xiaomi) erases every waiting request, including ones the employee chose [እሺ] for. The request also never leaves the phone today, so the owner side cannot see it. Planned home: **Task 6** — write each request to `businesses/{businessId}/paymentRequests/{requestId}` (the `PaymentRequest` model already targets that path; `firestore.rules` has no rule for it yet → needs a business-scoped, active-membership rule, Rule 12/18) and restore the employee's active requests with one bounded read on reopen. Owner says it must be fixed; Task 6 must not ship without it · `O50` · RDP §8.7
      **Status 2026-10-18 — part 1 of 2 written (not merged/tested on phone):** rules for `paymentRequests` (active accepted invitation + verified phone + same owner; server `createdAt`; 1,000–5,000,000 int; employee cancel only; list ≤10) + `ownerBusinessId` on new invitations + `PaymentRequestService` (create / cancel as transactions; one bounded restore read of newest pending, no listener). Emulator 40/40 after critic fixes. **Part 2 (wiring into `employee_home_tab.dart`) waits until the "Separate clocks" work there is merged.** Invitations sent before this change carry no `ownerBusinessId` → owner removes the employee and re-invites · `R7`
      **Status 2026-10-19 — part 2 + server "Separate clocks" written (not phone-tested, rules not deployed):** `employee_home_tab.dart` creates on server first, restores on open, cancels on [ይቅር]/swipe (after Undo). Server 3-active cap via `businesses/{id}/requestSlots/{uid}_{1..3}` (re-take when the request is no longer pending — cancelled/matched/confirmed/rejected, owner decision 2026-10-19 — or `request.time > createdAt + 30m`); `isActiveEmployee` now also requires `ownerBusinessId == businessId`. Emulator 23/23 → [work doc](STEP4-TASK_O52_PART2.md)
- [ ] **O54** 🟠 | Order: 55 | Found in: owner decision while testing `O43` | Date: 2026-10-16
      **Owner decision 2026-10-16 — reverses D25 grandfather (`PREMIUM_SPEC.md` §6.1):** when premium expires (`premiumExpiresAt` passed or tier back to free), the **first-connected employee stays and the 2nd employee is removed** (stops getting payment results / access to the shop); then the owner sees a **card**: "you are back on the Free plan" + a short Free-vs-Premium difference list (employees 1/2 · payments/day 20/50 · history 7/14 days · banks 2/5 — values read from `Entitlements`, never hardcoded, Rule 13). Reason (owner): otherwise a one-month purchase permanently keeps extra employees. Needed work: (1) pick "first" by connection accept time (`respondedAt`), deterministic; (2) revoke the 2nd: owner may `delete` an accepted `connections` doc (`firestore.rules:181`) but the employee's `users.connectedOwnerUid` stays → employee app must detect and leave the shop scope (Rule 18 / RDP-62) and its pending requests end without touching any payment (Rule 6); (3) who runs it: owner app on next open (works on Spark, but only when the owner opens the app) or a scheduled Cloud Function (reliable; needs Blaze — `O53`); (4) never delete payment records or the employee's account (Rule 4). Touches access/security → not QUICK. Not started · `O43` · `O53` · `O50`

## 🟡 Low

- [ ] **O59** 🟡 | Order: 60 | Found in: Step 4 / O52 part 2 critic review | Date: 2026-10-19
      Restored requests are filtered and timed with the phone clock: `PaymentRequestService.loadActive` keeps only `isActiveAt(DateTime.now())`, and `employee_home_tab.dart` `_restorePendingRequests` compares `DateTime.now()` with the server `createdAt`. A phone clock >30 min ahead hides still-active requests (their server slots stay held, so the employee may see an empty queue yet get "max 3"); a clock behind keeps expired cards on screen longer. Bounded by the 30-min server expiry; admission itself is server-time (slots). Fix needs a server-time source (e.g. read back the server `createdAt` after create to learn the clock offset = 1 extra read per request) → owner decision · `O52`
      **Status 2026-10-19 — owner: fix it; code written:** `PaymentRequestService.serverClockOffset()` (forced ID-token refresh → server `iat`; no Firestore read/write); `loadActive(clockOffset:)` filters by server time; restored `createdAt`/`expiresAt` are shifted into the phone's clock frame so existing timers stay right. Offline/failure → phone clock (old behaviour, logged). Not tested → [work doc](STEP4-TASK_O52_PART2.md)
- [ ] **O57** 🟡 | Order: 58 | Found in: Step 4 / O28 (owner request 2026-10-19) | Date: 2026-10-19
      Owner wants the owner app to show an employee as "offline" when the employee locks/signs out. Not built today: employee/owner `isOnline` values are hard-coded and nothing writes presence or `lastSeen`. Needs rules, Spark-quota-safe writers (lock/sign-out/background) and an owner-side read. Owner said: do not build now, register only · `O28`
- [ ] **O53** 🟠 ✅ owner decided 2026-10-16: **Blaze + Cloud Functions + FCM + (c) in-app catch-up** | Order: 54 | Found in: Step 4 / Task 4 fix — owner question 2026-10-16 | Date: 2026-10-16
      Notifying the employee while the app is **closed** ("በ30 ደቂቃ ውስጥ ከተረጋገጠ እናሳውቆታለን") needs a push (FCM) sent **from a server**. `MASTER_GUIDE.md` §2.2 settled "Firestore transport (FCM አይደለም) — FCM → V2" and "No Cloud Functions in V1 — Spark (free)"; FCM sends require Cloud Functions → **Blaze (paid)** plan, and the send key cannot safely live inside the app. Options for the owner: (a) keep V2, and change the dialog wording so it does not promise a closed-app notice; (b) move to Blaze + Cloud Functions + FCM for V1 (cost + new infrastructure — reverses a §2.2 decision); (c) V1 in-app only: when the app is reopened, show requests that matched while it was closed (needs `O52`). Not a code bug; a product/cost decision · `O52`
      **Decision (owner, 2026-10-16):** option (b)+(c). Before any code: owner moves the project to Blaze (needs an international Visa/Mastercard). Guards from day one: Cloud Functions spend cap (Preview; does **not** cover Firestore, can lag minutes) · $1 budget alert · `maxInstances` 1–2 · no self-triggering functions. Push payload = short `notification` + requestId only, **never** raw SMS (Rule 11). Starts **after Task 6** (needs `O52`). Spark-only foreground watcher (d) rejected.
- [ ] **O50** 🟡 | Order: 51 | Found in: Step 4 / Task 4 fix — premium question from owner | Date: 2026-10-16
      `firestore.rules` `businesses/{businessId}` `allow get`/`list` require `resource.data.ownerId == request.auth.uid` (owner only). The employee's phone therefore cannot read the shop's `subscriptionTier`/`premiumExpiresAt`, so `EntitlementsService` on the employee side always falls back to Free (20/day) even for a premium shop. Invisible today because the employee daily counter is still 0 (`R3`/`O36`); Task 6 (counter) must solve it without relaxing rules (Rule 12). Not device-tested · `R3` · `O36`
      **Status 2026-10-19:** written in `6a4fc61` — a connected employee may `get` `businesses/{id}` only through an accepted, OTP-phone-matched invitation (`users/{uid}.entitlementConnectionId`), with a `hasOnly` field allow-list. **Wider than the 2026-10-18 owner decision** (shop name only): the doc also holds `ownerPhoneNumber`, `todayEventCount`, premium fields; owner accepted the reviewed commit 2026-10-19. Emulator 21/21 (`test/firestore_entitlements`). Deploy state not recorded. ☐ waits for phone test: employee sees owner's plan; employee of another shop cannot.
- [ ] **O51** 🟡 | Order: 52 | Found in: Step 4 / Task 4 fix — premium question from owner | Date: 2026-10-16
      `firestore.rules:254` daily-limit check uses only `subscriptionTier == 'premium'` and ignores `premiumExpiresAt`. After expiry, as long as the owner has not set the tier back to `free`, the server allows 50 while the app (`Entitlements`) says 20 → app and server disagree. Operational workaround: owner resets `subscriptionTier` to `free` on expiry. Not emulator-tested · `R2` · `O44`
- [ ] **O8** 🟡 | Order: 22 | Found in: Step 2 / PROGRESS B1 | Date: 2026-10-07
      Notification insert runs on the main thread. Note: speed — Rule 9 / C2
- [ ] **S3** 🟡 | Order: 23 | Found in: Step 2 / sync-recovery | Date: 2026-10-07
      There is no way to resend payments that are `failed` (for example blocked by the daily limit). Note: owner's decision; they are **not deleted** (Rule 6)
- [ ] **O15** 🟡 | Order: 24 | Found in: Step 2 / external audit | Date: 2026-10-09
      Another AI's 29-issue audit — the full list is not verified against `fcb6399`. Note: the 29 still need to be registered and verified **individually**. Known mapping only: 1→`O13` · 16→`O12` · 7→`G9` (fixed) · 15→RDP-50. 🚫 Do not create `E1–E29`
- [ ] **O18** 🟡 | Order: 25 | Found in: Step 2 / owner's list (N2) | Date: 2026-10-11
      Non-payment messages are stored: a wrong-PIN message is stored in SQLite `dead_letter` (`AMOUNT_MISSING`); it is not shown and not uploaded. Note: `NativePaymentDatabase.kt:246,311` · `FirestoreSyncManager.kt:128`. **Owner's decision: keep or discard?** Mostly solved by `O17`
- [ ] **O19** 🟡 | Order: 26 | Found in: Step 2 / owner's list (N3) | Date: 2026-10-11
      On a shared phone, the local payments of other accounts stay hidden **with no time limit**. Note: **owner's decision needed**. The earlier handoff said "at least 7 days". Retention rule → [RDP §7](../RUNTIME_DATA_POLICY.md) (D26)
- [ ] **O35** 🟡 | Order: 38 | Found in: Step 2 / documentation review | Date: 2026-10-12
      In `PROGRESS.md` the log table has its header at line 23, but only the first 9 rows (2026-09-22 … 2026-09-27 / 5.1.2, lines 25–33) sit under it. The other 31 rows (from 2026-09-27 / 5.1.3 at line 58 to the newest) come **after** the "## እንዴት ይሞላል" section with no table header, so a Markdown viewer shows them as plain text, not as a table (the raw text is unchanged, so AI readers are probably not affected). Note: no row was edited or moved (rows are append-only). **Owner's decision:** (a) leave it — new rows keep being appended at the end, as AGENTS.md says; or (b) a one-time layout repair that moves the "🐛" and "እንዴት ይሞላል" sections **above** `## መዝገብ`, changing no row text — but it shifts line numbers that older work docs cite · documentation only
- [ ] **O36** 🟡 | Order: 39 | Found in: Step 2 / R1+R2 code reading | Date: 2026-10-12
      `lib/services/payment_limit_service.dart` reads, writes and **batch-deletes** `users/{uid}/payments` (old payments: Free 7 days / Premium 14 days). `firestore.rules` has no rule for that path, so the catch-all denies it and every error is swallowed silently (`catch (_) {}`). Its limits (Free 25 / Premium 60) also differ from `firestore.rules` (20 / 50). Note: used by 8 screens (`git --no-pager grep`, 2026-10-12); whether `initialize()` is ever called is **not confirmed**. Today no data is deleted (rules block it); if a rule is ever opened, the delete would break Rule 4/6 → owner's decision before any change · `O37` · `R3`
- [ ] **O38** 🟡 | Order: 41 | Found in: Step 2 / R1+R2 code reading | Date: 2026-10-12
      `lib/services/sync_queue_service.dart` (Dart sync path, `_syncEventToFirestore`) runs one transaction that updates `todayEventCount`/`lastSyncTimestamp` on `businesses/{id}` **and** writes to `businesses/{id}/payment_events` (underscore). `firestore.rules` only allows `paymentEvents`, so the whole transaction is always denied → the counter is never increased (this is why `R3` is true). Its "create business" branch also lacks `businessId`/`isPremium` → denied. `_checkDailyLimit` runs one count query per event (cost) and fails open. Real payments sync through Kotlin `FirestoreSyncManager.kt` (`paymentEvents`). Note: is this Dart path still called? **not confirmed**. After `R2`, the client can never change the counter → the `R3` fix must not rely on this code · `R2` · `R3`
- [ ] **O39** 🟡 | Order: 42 | Found in: Step 2 / R1+R2 review | Date: 2026-10-12
      `FirestoreSyncManager.kt` publishes with `set(docData, SetOptions.merge())` to `businesses/{id}/paymentEvents/{referenceId}`. If that document already exists (e.g. a re-send after a lost reply), the write counts as an **update**, and `firestore.rules` has `update: false` for `paymentEvents` → permission denied; the row stays pending and is retried (extra writes, log noise; the payment itself is already in the cloud). Note: existing behavior, **not caused by `R1`/`R2`**; not tested on the phone. Owner's decision before any change (e.g. treat "already exists" as synced) · `S3`
- [ ] **O45** 🟡 | Order: 47 | Found in: Step 4 / Task 2 review (model parse paths at `3b96e59`) | Date: 2026-10-15
      All four new models swallow parse failures silently: `catch (_) { return null; }` in `lib/models/entitlements.dart:122` · `payment_request.dart:195` · `payment_event.dart:168` · `claim.dart:133`. They do fail closed ✅, but nothing is logged, so a malformed `paymentEvents` document disappears from the model layer with **no trace** — Rule 8 requires "always log, then fail closed", and Rule 6 says a payment must never vanish quietly. Same shape in the field-level early returns (`rawAmount is! int → null`). Note: 4 files, so not QUICK. Not device-tested; no payment is known to have been lost this way — the gap is the missing log, which would make such a loss invisible. Owner decides whether `debugPrint` (sanitized `runtimeType` only, RDP-21 — never the document body) is enough · `O18`
- [ ] **O46** 🟠 | Order: 48 | Found in: Step 4 / Task 2+4 review (repo root scan) | Date: 2026-10-15
      `.worktrees/verify-parent-472982240` is a **git worktree checkout** (a nested git directory), and commit `bcb0425` ("deocument edit", 2026-10-15) committed it into `main` as a **gitlink** — `git ls-files .worktrees/` shows one entry whose content is a commit pointer to `11440ab`, not a file. There is no `.gitmodules`, so git now reports a submodule-shaped entry that nothing defines: a fresh `git clone` gets an empty `.worktrees/verify-parent-472982240` directory, and submodule-aware tooling or CI can fail on it. `.gitignore` does not cover `.worktrees/`. Note: this was swept in **together with the `O43`/`O44` registry edit** in the same commit; the registry change itself is correct. Fixing means removing a tracked path from the working tree (and the owner may or may not want history rewritten) → **Rule 4 permission required before any removal**; adding `.worktrees/` to `.gitignore` also needs the owner's approval. Same shape as `O31` (`paybirr-safe-diagnostics.txt`), but that one is only untracked · `O31` · `O30`

## 🟢 Minor

- [ ] **O58** 🟢 | Order: 59 | Found in: Step 4 / O28 | Date: 2026-10-19
      `lib/auth_screens/login/login_page.dart:95` comment says "after a normal logout, Firebase Auth stays signed in (see owner_drawer.dart / employee_more_dialogs.dart)" — no longer true: both owner (G1) and employee (O28) logout now fully sign out. Comment only; no behaviour impact · `O28`
- [ ] **O6** 🟢 | Order: 27 | Found in: Step 2 / Task 9 | Date: 2026-10-07
      Remote Config `regex_telebirr_received` does not exist. Note: the app uses its own regex. Task 9 → [RDP §10](../RUNTIME_DATA_POLICY.md) `G20`
- [ ] **R5** 🟢 | Order: 28 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07
      The `paymentEvents` comment says "Owner and employees"; the rule allows the owner only. Note: document/comment only; but the file is security → not QUICK
- [ ] **O25** 🟢 | Order: 29 | Found in: Step 2 / owner's list (N9) | Date: 2026-10-11
      Unused legacy `getFailedEvents()` (`NativePaymentDatabase.kt:768`). Note: `MainActivity.kt:137` uses the **scoped** one. **Deleting needs Rule 4 permission** · `O23`
- [ ] **O21** 🟢 | Order: 30 | Found in: Step 2 / owner's list (N5) | Date: 2026-10-11
      Employees are listed only when a payment exists. **Verify the location** — check when employee work starts
- [ ] **O29** 🟢 | Order: 31 | Found in: Step 2 / G1 documentation follow-up | Date: 2026-10-11
      G1 documentation follow-up: RDP-25a (Lock ≠ Logout) · RDP-28 correction (full sign-out → OTP required) · include RDP-30/`G8` · replay rule (`postTime` before binding → drop + log) · §4.1 note · `work/STEP2-TASK_G1_CAPTURE_SCOPE.md`. Note: **registering only** — not done in this task. `RUNTIME_DATA_POLICY.md` was not touched
- [ ] **O30** 🟢 | Order: 32 | Found in: Step 2 / branch count | Date: 2026-10-11
      Existing local branches: `backup-d16` · `g1-test` · `diag/step2-swipe-away-routing` · `feature/owner-local-totals` · `fix/step2-sms-source-filter` · `fix/step2-swipe-away-diagnostics` · `fix/step2-sync-hardening` (+ `cline/732e7`, `laser-air` in another worktree). Note: **owner's decision. They are not deleted.** The "one branch" rule applies from 2026-10-11
- [ ] **O31** 🟢 | Order: 34 | Found in: Step 2 / documentation work (git cleanup) | Date: 2026-10-11
      `paybirr-safe-diagnostics.txt` (159,853 bytes · 3,480 lines) at the repo root is **not tracked** (untracked), and `.gitignore` **does not cover it** (`git check-ignore` = exit 1). The content is a `PaybirrCaptureDiag` log. Note: **out of scope** (not an `O30` branch matter). ⚠️ It is **not confirmed** whether it contains raw SMS/identity — verify first; the owner's permission is needed before adding it to `.gitignore`; **deleting needs Rule 4 permission** → [PRIVACY](STEP2-TASK_SWIPE_AWAY_ROUTING_DIAGNOSTICS.md)
- [ ] **O32** 🟢 | Order: 35 | Found in: Step 2 / documentation review | Date: 2026-10-12
      The "Where we are now" box in `PROGRESS.md` says the registry task is on branch `docs/side-and-quick-tasks` and is **not merged**, but those commits are already on `origin/main` (`61ef031` … `5dbf74b`). Note: the box text was corrected in the 2026-10-12 documentation-fix change (log rows are never edited). Stays open until the owner confirms after merge; then it moves to Completed with the commit hash · documentation only

## ⏸️ Waiting

- [ ] **O10** ⏸️ | Order: 33 | Found in: Step 2 / merge to main | Date: 2026-10-07
      The Step 2 checkbox in `MASTER_GUIDE.md` §5 has not been touched yet. Note: merged 2026-10-08 (`8449b7e`). 🚫 **The checkbox is not touched until `S2` passes** → [MERGE_TO_MAIN](STEP2-TASK_MERGE_TO_MAIN.md)

---

## ✅ Completed

> A row is never deleted. ☑ means **the owner's phone test passed**, with a commit hash.

- [x] **S1** 🔴 | Order: — | Found in: Step 2 / sync-hardening | Date: 2026-10-07 → **done 2026-10-10** · `7a2f01a`
      Kotlin compile / Gradle / build. ✅ The owner built `7a2f01a` and ran it on the phone (2026-10-10)
- [x] **O2** 🟠 | Order: — | Found in: Step 2 / ledger signal | Date: 2026-10-07 → **done 2026-10-10** · `7a2f01a`
      `packageName` shadowing — the refresh broadcast was sent to the SMS app. ✅ Phone log (2026-10-10): both `UI_LEDGER_SIGNAL_SENT` **and** `UI_LEDGER_SIGNAL_FORWARDED` (`callback=210`) → [LEDGER_SIGNAL_PACKAGE_FIX](STEP2-TASK_LEDGER_SIGNAL_PACKAGE_FIX.md)
- [x] **O12** 🔴 | Order: — | Found in: Step 2 / G1 review | Date: 2026-10-09 → **done 2026-10-10** · `7a2f01a`
      G1 — stale cross-account native scope. ✅ The owner tested it on the phone (2026-10-10): lock — capture continues · full sign-out — capture stops · OTP is required after sign-out · switching SIM1/SIM2 on one phone **showed no cross-account payments**. Note: RDP document correction → `O29`
- [x] **O16** 🟠 | Order: — | Found in: Step 2 / G1 review | Date: 2026-10-09 → **done 2026-10-10** · `7a2f01a`
      Drawer and More logout — "Lock app" is separated from "Full sign out". ✅ Tested on the phone together with `O12` (2026-10-10)
- [x] **O44** 🟡 | Order: 46 | Found in: Step 4 / Task 2 review | Date: 2026-10-15 → **done 2026-10-15** · `1c836c3`
      `EntitlementsService.init()` now starts at session confirmation (`AppSession._startPaymentListeners` from `ensureOwnerCaptureScope()`), so premium limits load without opening Manage Employees. ✅ Owner reported `flutter analyze` and the phone tests all worked (2026-10-15; no log excerpt attached) → [work doc](STEP4-TASK_ENTITLEMENTS_SESSION_START.md)
- [x] **R1** 🔴 | Order: 2 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07 → **closed 2026-10-18** · registry reconciliation
      `businesses/{id}` read: `isOwnerQuery()` lets any signed-in user who runs a `limit ≤ 10` query read **other** businesses' documents. Note: separate rules task · Rule 18 isolation → [RDP §10](../RUNTIME_DATA_POLICY.md) `G7`
      **Closed by explicit owner instruction on 2026-10-18 as registry reconciliation. Fix present in commit 00f7166 and current source (firestore.rules lines 283-288: get/list require resource.data.ownerId == request.auth.uid, list limited to 10 docs, old permissive isOwnerQuery() path absent). Source inspection only; this documentation update does not establish deployment, emulator-test or phone-test success.**
- [x] **R2** 🔴 | Order: 3 | Found in: Step 2 / reading `firestore.rules` | Date: 2026-10-07 → **closed 2026-10-18** · registry reconciliation
      When an owner updates his own business document, only `isPremium` is protected; he can change `subscriptionTier`, `todayEventCount` and `lastSyncTimestamp` → bypass the daily limit + pretend to be premium (50). Note: separate rules task · Rule 13
      **Closed by explicit owner instruction on 2026-10-18 as registry reconciliation. Fix present in commit 00f7166 and current source (firestore.rules lines 293-306: create rule prevents pre-setting subscriptionTier/lastSyncTimestamp/todayEventCount; update rule protects these three plus ownerId/businessId/createdAt/isPremium via affectedKeys() check). Source inspection only; this documentation update does not establish deployment, emulator-test or phone-test success.**

---

## 🔗 Other registers — links only

> 🚫 **The content of these is not copied here.** They conflict. Links only.

| Register | What it holds |
|---|---|
| [`RUNTIME_DATA_POLICY.md`](../RUNTIME_DATA_POLICY.md) §10 · §11 | `G1`–`G27` current gaps · `Q-D1`–`Q-D11` open approvals — the authority on **POLICY vs GAP** |
| [`DEFERRED_TASKS.md`](../DEFERRED_TASKS.md) | #1 Gradle/APK · #2 Rules Playground · #3 crash-loop worker verification |
| [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md) | `S1-1`…`S2-10` (Stage 1/2) — a **separate ID system** |
| [`STEP2-OPEN_ISSUES.md`](STEP2-OPEN_ISSUES.md) | 🧊 frozen 2026-10-11. `S4` `S5` `S6` `S7` `O9` (information — no work required) + `## G1 owner decision` remain there |
| [`PROGRESS.md`](../PROGRESS.md) | **the only** authority for "where are we" — the last row |
| [`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §5.0 | decisions (`D1`–`D27`) — **this document does not carry decisions** |
