# PayBirr — Code Audit & Fix Backlog

**Audited:** 2026-09-23 · read-only audit, no code was changed
**Scope:** LoginPage → OTP → ProfileSetup → RoleSelection → OwnerDashboard (complete)
and RoleSelection → EmployeeConnectionPage → (up to, not including) EmployeeMainScreen (complete)
**Not audited yet:** OwnerMainScreen internals, EmployeeMainScreen internals, history/more/drawer pages, payment engine, native Kotlin beyond channel registration.

**Owner of this file:** the non-technical app owner. Any AI picking up this work MUST read §0 and §1 before touching code.

---

## §0 — HOW TO USE THIS FILE (instructions for the implementing AI)

You are implementing fixes from a pre-existing audit. Rules:

1. **Work one issue at a time.** Fix → report what you changed → stop → wait for "next".
   Never batch multiple issues into one edit session.
2. **Follow the order in §2 (Stage 1 → 2 → 3 → 4).** The Stage 1 items are hard blockers:
   until they are done the app cannot complete onboarding at all, so fixing anything
   else first cannot be tested.
3. **Do NOT run `flutter test`, `flutter analyze`, `flutter build`, or any Gradle command.**
   The app owner runs all Flutter/Gradle commands and reports results back to you.
   Do not `firebase deploy` either — tell the owner what to deploy and let them do it.
4. **Copy the existing correct pattern.** Most issues below already have a working
   reference implementation elsewhere in this same repo — the "Fix" line names it.
   Match the local style; do not introduce new packages, new state-management, or refactors.
5. **Keep every change minimal and reversible.** No renames, no file moves, no
   architecture changes. If a fix seems to need a refactor, stop and say so.
6. **Do not delete the Amharic/English string maps.** All user-facing text must exist in
   both `'አማርኛ'` and `'English'`.
7. **After each fix, state in one line: what file, what changed, what the owner should
   tap in the app to verify it.**
8. `.kiro/MASTER_GUIDE.md` is the project's source of truth. Other `.kiro/*` docs
   contradict it and overstate completeness — ignore completion percentages.
9. Mark each issue below `[x]` when done, and append a one-line note. Keep this file updated.

---

## §1 — ROOT CAUSE SUMMARY (read this first)

Three independent defects each, on their own, prevent a business owner from ever
reaching the working app. A fourth prevents every employee from staying logged in.
They are not UI bugs — they are data-contract bugs.

**RC-1 — The `businessId` field is written under the wrong name.**
`createOwnerBusiness` saves the new business id to `users/{uid}.primaryBusinessId`
(`lib/services/firebase_service.dart:492`). Every reader in the app looks for
`users/{uid}.businessId`. Verified by grep over `lib/` + `android/`:
`primaryBusinessId` = **1 write, 0 reads**. Consequence: `AppSession.businessId`
stays empty forever → `main.dart:297` routes the owner back to OwnerDashboardPage
on every launch → infinite onboarding loop.

**RC-2 — The wipe loop amplifies RC-1.**
`mandatorySilentValidation` reads `serverData['businessId']` (always `''`), sees it
differs from the local value, and overwrites the good local value with `''`
(`lib/services/global_error_handler.dart:359,371-375`). It is fired on every PIN
login (`lib/auth_screens/pin_login_screen.dart:124`). So even if a businessId is
restored by hand, the next login erases it. **The same code wipes
`AppSession.businessName` for employees** (line 377-381), because an employee's
`users/{uid}` doc never has a `businessName` — and `main.dart:313` gates the
employee on `businessName`. Result: every employee is thrown back to the
connection screen on their second launch, with no pending invitation left to
accept and no way forward. Permanent lockout.

**RC-3 — Three Firestore queries have no composite index.**
`firestore.indexes.json` defines indexes for `transactions` and `notifications`
only. There is **no `connections` index**. These three queries therefore throw
`FAILED_PRECONDITION` at runtime:
- `firebase_service.dart:722-729` — `employeePhoneNumber` + `ownerUid` + `status` + `orderBy(requestedAt)`
- `firebase_service.dart:807-823` — `employeePhoneNumber` + `status` + `orderBy(requestedAt)`
- `firebase_service.dart:954-960` — `ownerUid` + `orderBy(requestedAt)`
Consequences: the owner cannot add any employee at all; the owner's employee-status
stream dies silently (`owner_dashboard_page.dart:128-130` swallows it into a
`print`) so the "Continue" button stays locked forever; and the employee's
invitation stream dies and is misreported as **"ኢንተርኔት የለም" / "No Internet"**
(`employee_connection_page.dart:93-97`) even on a perfect connection.

**RC-4 — Silent write failures leave `role` as `'pending'`.**
`createUserProfile` / `updateUserProfile` swallow exceptions and return `false`
(`firebase_service.dart:208-211, 374-378`). Every caller ignores the return value
(`profile_setup_screen.dart:145`, `role_selection_page.dart:74`). If the write
fails, `users/{uid}.role` stays `'pending'`, so `hasRole('owner')` in
`firestore.rules:158` denies the connection-request create, and the owner gets a
generic "ስህተት ተፈጥሯል" with nothing to diagnose.

---

## §2 — ISSUE BACKLOG

Severity: **C** = blocks the app · **H** = traps/locks out the user · **M** = wrong behaviour · **L** = polish

### STAGE 1 — Hard blockers. Nothing else is testable until these are done.

- [ ] **S1-1 (C) Add the three missing `connections` composite indexes.** *(do this first — it is config only, no Dart)*
  - Where: `firestore.indexes.json`
  - Needed: (a) `connections`: `employeePhoneNumber` ASC, `status` ASC, `requestedAt` DESC ·
    (b) `connections`: `employeePhoneNumber` ASC, `ownerUid` ASC, `status` ASC, `requestedAt` DESC ·
    (c) `connections`: `ownerUid` ASC, `requestedAt` DESC
  - Fix: add the three entries, then tell the owner to run the deploy themselves.
    The alternative quick path: run the app, read the `FAILED_PRECONDITION` console
    message, and click the auto-generated "create index" link it contains.

- [ ] **S1-2 (C) Rename the business-id field to what every reader expects.**
  - Where: `lib/services/firebase_service.dart:492`
  - Now: `'primaryBusinessId': businessId`
  - Fix: write `'businessId': businessId`. (Optionally write both keys for one release
    so already-registered accounts are not orphaned, but `businessId` MUST be present.)
  - Verify after fix: a newly registered owner reaches OwnerMainScreen and stays there
    after force-closing and reopening the app.

- [ ] **S1-3 (C) Stop the background validator from wiping good local data.**
  - Where: `lib/services/global_error_handler.dart:359-381`
  - Now: any empty/missing server value overwrites the local value.
  - Fix: only overwrite when the server value is non-empty. i.e. for `businessId`,
    `businessName` and `role`, skip the comparison when the server field is empty or
    missing. Never write `''` over a non-empty local value from this function.

- [ ] **S1-4 (C) Surface index/permission stream failures instead of swallowing them.**
  - Where: `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart:128-130`
    and `lib/employee_screens/employee_connection/employee_connection_page.dart:93-97`
  - Now: owner side = bare `print`; employee side = every error becomes the
    "No Internet" screen.
  - Fix: inspect the error. `FirebaseException` with code `failed-precondition`
    (missing index) or `permission-denied` is **not** an offline condition — show a
    distinct, explicit error state with a real message (Rule 15: Explicit Error States).
    Keep the offline screen for genuine network errors only.

- [ ] **S1-5 (C) Honour the return value of the two profile writes.**
  - Where: `lib/services/firebase_service.dart:208-211` and `374-378` (they return `false` on failure);
    callers `lib/auth_screens/profile_setup_screen.dart:145`, `lib/auth_screens/role_selection_page.dart:74`
  - Fix: check the boolean at both call sites. On `false`, show an error and do **not**
    navigate forward. Better: rethrow from the service so the caller sees the real cause.

- [ ] **S1-6 (C) Don't let a native-channel failure abort a successful business registration.**
  - Where: `lib/services/firebase_service.dart:434-439` and `502-505`
  - Now: unguarded `MethodChannel('com.example.paybirr/notification_listener').invokeMethod('setBusinessId', …)`
    inside `createOwnerBusiness`, *after* the Firestore write already succeeded. A native
    failure throws and the whole function reports failure — the business exists in
    Firestore but the app says registration failed.
  - Fix: wrap both calls in `try/catch` and log only. Copy the pattern already used at
    `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart:528-536`.

### STAGE 2 — Things that trap or lock out a real user.

- [ ] **S2-1 (H) Employee is permanently locked out after accepting.**
  - Where: `lib/services/firebase_service.dart:914-917` (accept writes only
    `connectedOwnerUid`), `lib/employee_screens/employee_connection/employee_connection_page.dart:144`
    (local `businessName` comes from a display-only field), `lib/main.dart:313`
    (employee gate is `businessName.isEmpty`), `lib/services/global_error_handler.dart:377-381`
    (wipes it on every PIN login)
  - Chain: employee accepts → only `businessName` marks them as connected locally →
    PIN login wipes it → next launch sends them to EmployeeConnectionPage → the
    invitation stream only queries `status == 'pending'`, and theirs is now `'accepted'`,
    so they see "waiting for the owner to add you" forever → and if the owner re-invites,
    `acceptConnection` returns `false` at line 888-891 because `connectedOwnerUid` is
    already set. Dead end with no exit.
  - Fix (all three parts):
    1. Include `businessId` in the connection document when it is created
       (`firebase_service.dart:756-769` — it currently carries `ownerUid`, `ownerName`,
       `ownerBusinessName`, `ownerPhoneNumber` but **no** `businessId`).
    2. In `acceptConnection`, also write `businessId` and `businessName` to
       `users/{employeeUid}` in the same batch, and persist them to `AppSession`.
    3. In `main.dart`, gate the employee on a durable field (`businessId`), and add a
       recovery path: if the employee has an **accepted** connection, route them to
       EmployeeMainScreen instead of back to the connection screen. Mirror the
       role-empty safety net already at `lib/auth_screens/pin_login_screen.dart:223-239`.

- [ ] **S2-2 (H) Owner can never re-invite an employee they once cancelled.**
  - Where: `lib/services/firebase_service.dart:738-741` vs `firestore.rules:164-179`
  - Now: `createConnectionRequest` "reactivates" a cancelled request by updating
    `status: 'cancelled' → 'pending'`. The security rule allows an update only when
    `resource.data.status == 'pending'`, so this is always `permission-denied`; the
    `catch` returns `null` and the owner just sees a generic failure, forever.
  - Fix (pick one): (a) delete the cancelled doc and create a fresh one — `delete` is
    already permitted for cancelled docs at `firestore.rules:182-183`; or (b) add a
    rule branch allowing the owner to set `cancelled → pending` on their own doc.
    Option (a) needs no rules change and is the safer one.

- [ ] **S2-3 (H) OTP resend breaks verification.**
  - Where: `lib/auth_screens/login/otp_verification_screen.dart:102-141` (esp. the
    self-admitting comment at 119-123), used at `74-77`
  - Now: `widget.verificationId` is `final`; `_resendCode()` receives a **new**
    verificationId from Firebase and throws it away, then `_verifyOTP` keeps using the
    stale one. Any user who taps "Resend" can no longer log in at all.
  - Fix: hold the verificationId in `State` (e.g. `late String _verificationId`,
    initialised from `widget.verificationId` in `initState`), update it on resend, and
    verify against the state field.

- [ ] **S2-4 (H) A failed OTP verify disables the Verify button permanently.**
  - Where: `lib/auth_screens/login/otp_verification_screen.dart:162-165`
  - Now: the `user == null` branch shows an error and `return`s **without** resetting
    `_isLoading = false`, so the button stays disabled and the only way out is killing the app.
  - Fix: reset `_isLoading` before returning. The correct pattern is in the same file at 293-296.

- [ ] **S2-5 (H) "Forgot PIN?" is a dead end.**
  - Where: `lib/auth_screens/pin_login_screen.dart:392-406`
  - Now: shows a snackbar saying "verify by OTP first" and navigates nowhere. Combined
    with `PopScope(canPop: false)` at 292-303 (whose only option is "exit app"), a user
    who forgot their PIN can never recover the account.
  - Fix: navigate to the existing, currently-unreachable `lib/auth_screens/forgot_pin_screen.dart`
    (it is already wired up correctly from
    `lib/auth_screens/login/existing_user_pin_screen.dart:267-291` — copy that call).
  - Careful: `lib/auth_screens/login/login_page.dart:113-143` short-circuits a
    "trusted device" straight back to PinLoginScreen. Do not route Forgot-PIN to
    LoginPage or you create a loop.

- [ ] **S2-6 (H) Owner with a business but no PIN skips PIN entirely.**
  - Where: `lib/main.dart:296-308` (owner) and `312-328` (employee)
  - Now: when `businessId` (owner) / `businessName` (employee) is empty, startup pushes
    straight to OwnerDashboardPage / EmployeeConnectionPage **without** PIN. Anyone
    holding the unlocked phone is inside the account.
  - Fix: route through `PinLoginScreen` first and hand it the onboarding destination,
    the way `AppSession.role.isEmpty` is already handled at `main.dart:280-290`.

- [ ] **S2-7 (H) The employee's "Invitation cancelled" screen is unreachable.**
  - Where: `lib/employee_screens/employee_connection/employee_connection_page.dart:81-91`
    and `346-354`; state declared at line 21
  - Now: nothing ever sets `_ScreenState.expired`. If the owner cancels while the
    employee is looking at the invitation, the stream goes empty, the `else` branch does
    **not** exclude `invitationFound`, and the screen silently drops back to "waiting"
    with no explanation.
  - Fix: when the invitation list becomes empty **and** `_screenState == invitationFound`,
    set `_ScreenState.expired`. The "ግብዣው ተሰርዟል" view already exists and is correct.

- [ ] **S2-8 (H) "Connect" failures all report the same useless message.**
  - Where: `lib/services/firebase_service.dart:826-933` (returns bare `false` for
    every distinct cause: not found 843, not pending 855, already connected 888,
    exception 925) consumed at `employee_connection_page.dart:154-164`
  - Now: cancelled invitation, already-connected-to-another-owner, and a network error
    all show "ግንኙነት መፍጠር አልተሳካም፣ እባክዎ እንደገና ይሞክሩ", so the employee retries forever.
  - Fix: return a reason code instead of `bool`. The repo already has the right shape —
    `PinSecurityService.verifyPinAgainstFirestore` returns
    `{'success': …, 'reason': …}` and `existing_user_pin_screen.dart:111-141` renders
    each reason. Map `not_pending` → the `expired` state, `already_connected` → a
    contact-the-owner message.

- [ ] **S2-9 (H) Double-tapping Continue on role selection double-writes and double-navigates.**
  - Where: `lib/auth_screens/role_selection_page.dart:59-129`
  - Now: no `_isSaving` guard, no spinner, so a slow network invites a second tap →
    two Firestore writes and two pushed screens.
  - Fix: copy the guard from `lib/auth_screens/profile_setup_screen.dart:67-68`.

- [ ] **S2-10 (H) The offline gate's Retry button does nothing.**
  - Where: `lib/main.dart:243` passes `onRetry: () {}` into
    `lib/screens/offline_gate_screen.dart:89`
  - Fix: make Retry actually re-run startup routing (rebuild the future / re-call
    `_determineStartupRoute`). Until then Logout is the only working button on the screen.

### STAGE 3 — Security, money, and data correctness.

- [ ] **S3-1 (H) Premium is hardcoded ON — the paid plan can never be enforced.**
  - Where: `lib/services/app_session.dart:41` (`static bool isPremium = true;`, with a
    `// TODO: Restore to false` at line 39), `66` (defaults back to `true`), `69`
    (`PaymentLimitService().debugSetPremium(true)`); consumed by the employee limits at
    `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart:347-354`
    (`_freePlanLimit = 2`, `_premiumPlanLimit = 4`)
  - Now: every user is premium, so the free-plan limit never applies. Zero revenue.
  - Fix: default `false`, remove the debug override, and derive premium from a
    server-side value (`users/{uid}` or a subscription doc) — never from local prefs
    alone, which a user can edit.

- [ ] **S3-2 (H) The employee cannot read their own owner's info (403 by design).**
  - Where: `lib/services/firebase_service.dart:972-1003` reads `users/{ownerUid}` at
    line 990, but `firestore.rules:68` is `allow read: if isOwner(userId)`
  - Fix: don't read the owner's user doc. Read the fields off the **connection**
    document, which the employee is already allowed to read (`firestore.rules:155`).
    The pattern is already used at `lib/owner_screens/owner_main_screen.dart:129-133`.

- [ ] **S3-3 (H) The PIN is stored in plaintext and compared non-constant-time.**
  - Where: `lib/services/pin_service.dart:44` (`_storage.write(key: _pinKey, value: pin)`)
    and `84` (`storedPin == inputPin`)
  - Fix: store a salted hash (the repo already does PBKDF2 in
    `lib/services/pin_security_service.dart`) and compare digests with a
    constant-time comparison.

- [ ] **S3-4 (H) The PIN lockout fails OPEN, contradicting the stated "Rule 2: Fail Closed".**
  - Where: `lib/services/pin_service.dart:157-161` — the catch block returns
    `LockoutCheckResult(isAllowed: true)` with the comment `// Fail open (allow attempt)`
  - Related: `hasPinForUid` (`pin_service.dart:210-228`) also fails open for legacy
    PINs with no recorded owner uid; the lockout counters live in the same store as the
    PIN (`pin_service.dart:22-25`), so clearing app data resets the attempt count.
  - Fix: deny the attempt on error, and keep the server-side counter in
    `user_security/{uid}` (already implemented) as the authority.

- [ ] **S3-5 (M) `changePin` drops the account binding.**
  - Where: `lib/services/pin_service.dart:254` calls `savePin(newPin)` without `ownerUid`
  - Fix: pass the current uid through, so the new PIN stays bound to the account.

- [ ] **S3-6 (H) Raw phone numbers are printed to the device log.**
  - Where: `lib/services/firebase_service.dart:99, 119, 654-655`; also the whole
    `print(...)` block at `690-790` and `832-835`
  - Fix: replace `print` with `debugPrint` guarded by `kDebugMode`, and never log the
    phone number, uid, or PIN. Do a repo-wide sweep — there are many.

- [ ] **S3-7 (M) The employee's `role` is only saved locally on connect.**
  - Where: `lib/employee_screens/employee_connection/employee_connection_page.dart:146`
    (`AppSession.role = 'employee'`), never pushed to Firestore
  - Now: if `updateUserProfile` failed earlier (see S1-5), `users/{uid}.role` stays
    `'pending'`; the background validator then pulls `'pending'` back down over the
    local `'employee'` and the employee is bounced to RoleSelectionPage on every launch.
  - Fix: write `role: 'employee'` to `users/{employeeUid}` inside the
    `acceptConnection` batch (`firebase_service.dart:894-922`).

- [ ] **S3-8 (M) Phone-number validation disagrees with the security rules.**
  - Where: `lib/services/input_validator.dart:19-20` and
    `lib/auth_screens/login/login_page.dart:68-72` accept only numbers starting `9`
    (or `09`), while `firestore.rules:30-33` accepts any `^\+251[0-9]{9}$`
  - Now: legitimate Safaricom Ethiopia numbers starting `07…` are rejected at the
    login screen even though the backend would accept them.
  - Fix: accept `9` and `7` prefixes in both validators (and `09`/`07` in the
    10-digit form). Keep one shared helper so the two never drift again.

- [ ] **S3-9 (M) The unregistered `native_payment` MethodChannel.**
  - Where: `lib/main.dart:358` and
    `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart:529` use
    `com.example.paybirr/native_payment`, but
    `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt:22-24` registers only
    `…/notification_listener`, `…/encrypted_prefs`, `…/sync_queue`.
  - Fix: either register the channel in `MainActivity.kt` or point these calls at the
    channel that actually exists. (`owner_dashboard_page.dart:528-536` at least wraps
    it in try/catch; `main.dart:358` does not.)

### STAGE 4 — Correctness and polish.

- [ ] **S4-1 (M) Startup routing re-runs on every rebuild.**
  - Where: `lib/main.dart:151-163` — `_resolveHome()` builds a `FutureBuilder` around
    `_determineStartupRoute()` **inside `build()`**, so every rebuild restarts the
    whole routine. Its own doc comment at 142-150 says
    `/// LOCAL-FIRST STARTUP ROUTING (CRITICAL: 0 Firestore Reads)`.
  - Fix: create the future once in `initState` and pass it to the `FutureBuilder`.

- [ ] **M) Dead / misleading code in `main.dart`** — line 215 reads
  `userProfile['businessId']` which nothing writes (see S1-2); line 183
  `currentUser != null &&` is unreachable after the null-return at 172; lines 197-200
  `if (currentUser == null)` likewise; line 20 `_pendingEvents` is always null.

- [ ] **(M) Owner dashboard doesn't restore pending invitations after a restart.**
  - Where: `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart:73` always
    starts from one empty input slot, and the listener at 98-101 only updates rows that
    already have a local `phoneNumber` — so nothing matches after a restart and the
    owner sees an empty form while pending invitations exist server-side.
  - Fix: build the rows *from* the stream, not from local state.

- [ ] **(M) Unsafe `as String` casts.** `owner_dashboard_page.dart:109`,
  `firebase_service.dart:849` and `860`. Use the safe form already at
  `lib/owner_screens/owner_main_screen.dart:100` (`data['status'] as String?`).

- [ ] **(M) Missing `mounted` check after an await.**
  `owner_dashboard_page.dart:196-208` calls `_showSnack`/`setState` after
  `await FirebaseService.getOwnerPhone(...)` with no `mounted` guard. Lines 211-221 in
  the same file do it correctly.

- [ ] **(M) Owner's employee list shows cancelled/rejected rows.**
  `lib/owner_screens/owner_main_screen.dart:127-155` — after handling `'pending'`,
  every other status (accepted, rejected, cancelled) falls through and is added to the list.

- [ ] **(M) Notification permission is never actually requested.**
  `lib/employee_screens/employee_connection/employee_connection_page.dart:194-198` —
  `_handlePermissionContinue()` is two TODOs (`native notification permission`, `FCM token save`)
  and just flips the screen state. The button text promises "ፍቃድ በመስጠት" but nothing is
  requested, so the employee will never receive a payment notification — the app's core
  function. This is a *feature gap*, not a one-line fix; scope it before starting.

- [ ] **(M) `deleteAccount()` leaves `businessId` behind.**
  `lib/services/app_session.dart:128-137` clears `language, fullName, phoneNumber,
  authUid, role, businessName, employeeName` but not `businessId`. The complete version
  is in the same file at 182-188 (`clearAccountScopedLocalState()`) — call that instead.

- [ ] **(M) Orphan PIN verifier if profile creation fails.**
  `lib/auth_screens/profile_setup_screen.dart:131-145` saves the PIN and creates the
  Firestore security record **before** creating the user profile. If the last step
  fails, a verifier exists for a user document that does not.
  - Fix: create the profile first, or roll the verifier back on failure.

- [ ] **(M) The selected language is never persisted.**
  `lib/auth_screens/login/login_page.dart:21` holds `selectedLanguage` in local state
  (setter at 284-285) and never writes `AppSession.language`; the same bug is in
  `lib/employee_screens/employee_connection/employee_connection_page.dart:320`
  (`onLanguageChanged` → `setState` only). Readers such as
  `pin_login_screen.dart:196` then fall back to `'English'`
  (`app_session.dart:29`), so an Amharic user gets an English app after restart.

- [ ] **(L) Null-assert crash on an unexpected language.**
  `lib/auth_screens/role_selection_page.dart:217` — `pageTexts[widget.language]!`.
  Use a fallback instead of `!`.

- [ ] **(L) The profile picture button is fake.**
  `lib/auth_screens/profile_setup_screen.dart:52` —
  `void _pickImage() => setState(() => _hasProfilePicture = true);` sets a flag and
  picks nothing; the camera button is at 304-322.

- [ ] **(L) A `Future` is printed instead of its value.**
  `lib/services/app_session.dart:241` prints `Instance of 'Future<bool>'`. The correct
  `await` is at 146-147 in the same file.

- [ ] **(L) Doc comment contradicts the code.**
  `lib/services/input_validator.dart:66-69` says "Max 15 characters"; line 74 enforces 2-50.

- [ ] **(L) Dead `isOnline` parameter.**
  `lib/employee_screens/employee_connection/waiting_invitation_view.dart:11` declares
  `isOnline` and never reads it; `_buildWaitingView` hardcodes
  "ኢንተርኔት: ተገናኝቷል / Internet: Connected" at 210-215, so the waiting screen always
  claims a live connection.

- [ ] **(L) Inconsistent file location.**
  `lib/employee_screens/widgets/employee_connection/connection_success_view.dart` sits
  in a different folder from its four siblings in
  `lib/employee_screens/employee_connection/`.

- [ ] **(L) Stale business name for the employee.**
  `employee_connection_page.dart:144` copies the display-only `ownerBusinessName`; if
  the owner renames the business the employee keeps the old name. Read it from the
  business doc once `businessId` is available (S2-1).

- [ ] **(L) `_handleGetStarted` depends on in-memory invitation state.**
  `employee_connection_page.dart:200-217` takes `businessName` from
  `_currentInvitation`, which is `null` after any restart → EmployeeMainScreen opens
  with an empty business name. Read from `AppSession` instead.

---

## §3 — RECURRING ANTI-PATTERN (important)

Most of the issues above are **"correct in one place, skipped in another"**: the repo
already contains a working version of the same logic a few files away
(S1-6, S2-3/4/5/8/9, S3-2, and most of Stage 4 all name their own reference
implementation). This means **more instances almost certainly exist in the parts not
yet audited**. When fixing any issue, grep for the same call/pattern repo-wide and fix
every occurrence, rather than only the line cited here.

---

## §4 — VERIFICATION CHECKLIST (for the app owner, after Stage 1 + 2)

1. Register a brand-new owner → reach the working owner screen → force-close → reopen →
   you should land on the PIN screen, not back on registration.
2. As that owner, add an employee phone number → it should not error.
3. Cancel that invitation, then add the same number again → it should work (S2-2).
4. On a second phone, register as employee with that number → the invitation should
   appear automatically, not "No Internet" (S1-1).
5. Accept it → reach the employee screen → force-close → reopen → you should land on
   the PIN screen and then the employee screen, **not** back on "waiting for the
   owner to add you" (S2-1).
6. On the OTP screen, tap "Resend", then enter the new code → it must verify (S2-3).
7. Enter a wrong OTP → the Verify button must still work afterwards (S2-4).
8. Tap "Forgot PIN?" → it must open a recovery screen, not just a toast (S2-5).
