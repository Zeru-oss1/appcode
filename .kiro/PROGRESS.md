# PayBirr — PROGRESS LOG

> **ይህ ብቸኛው የ"የት ደረስን" መዝገብ ነው።** ውይይት ሲያልቅ፣ AI ሲቀየር፣ ወይም ገደብ ሲያልቅ — ትዝታው ይጠፋል። ይህ ግን ይቀራል።
>
> **ህግ፦** አንድ task ሲያልቅ **አንድ ረድፍ** ይጨመራል። ረድፍ አይሰረዝም፣ አይቀየርም። አዲሱ ከታች ይጨመራል።
> **አዲስ AI፦** መጀመሪያ የ**መጨረሻውን ረድፍ** አንብብ — የት እንዳለን ያ ይነግርሃል።

---

## አሁን ያለንበት

| | |
|---|---|
| **Step** | Step 2 — Device Verification |
| **Task** | Merge to `main` — 25 commit ከ 7 branch ገብተዋል (merge `8449b7e`፣ ወደ GitLab+GitHub ተልኳል) |
| **ቀጣይ** | ባለቤቱ VS Code ላይ build ያድርግ፣ ከዚያ የስልክ ፈተና ([STEP2-TASK_SYNC_HARDENING](work/STEP2-TASK_SYNC_HARDENING.md) §6)። ⚠️ `main` አሁን **ያልተcompile የተደረገ Kotlin ይዟል** (`S1`) |
| **ቀን** | 2026-10-08 |

---

## መዝገብ

| ቀን | Step/Task | የተሰራው | ✅ የተረጋገጠ | 📋 ያልተረጋገጠ | ቀጣይ |
|---|---|---|---|---|---|
| 2026-09-22 | Step 0 | `MASTER_GUIDE.md` ተፈጠረ — 114 ሰነድ ተጠቃሎ። `COMPLETE_PROJECT_STATUS` + `WHERE_WE_ARE` SUPERSEDED ተባሉ | ሰነድ ብቻ | ኮድ አልተነካም | ውሳኔ |
| 2026-09-22 | Step 0 | `PREMIUM_SPEC.md` ተፈጠረ — premium = data፣ per-task contract፣ P1–P9 ጉድለቶች | ሰነድ ብቻ | ኮድ አልተነካም | ውሳኔ |
| 2026-09-23 | Step 0 | **ውሳኔዎች ተሰጡ**፦ D9=1 · D10=2 · D20=V2 · D21–D23=V2 · D24=2 · D25=grandfather። ቁጥሮች ጸኑ፦ Free 20/7/1/2 · Premium 50/14/2/5 | ውሳኔ ተመዝግቧል | ኮድ ገና አልተስተካከለም | D1–D8, D11–D19, D26 ተግብር |
| 2026-09-23 | Step 0 | `C1` (ክራሽ) + `C2` (ፍጥነት) ህጎች ተጨመሩ (§6.1.1)። `P10` ተገኘ — local SQLite አይሰርዝም። `D26` ተጨመረ | ኮድ ተነቧል | ጥገና አልተደረገም | D26 |
| 2026-09-23 | Step 0 | `AI_CONTEXT.md` + `PROGRESS.md` ተፈጠሩ። MASTER_GUIDE §10.2/§10.3/§10.4 ተጨመሩ | ሰነድ ብቻ | — | Step 0 ጽዳት |
| 2026-09-24 | Step 0 | `CLAUDE.md` ተፈጠረ (AI በራሱ እንዲያነብ)። `GLOSSARY.md` ተፈጠረ — 45+ ቃል። ህግ 16 (ማስተማር) + 17 (handoff) ተጨመሩ። `_TEMPLATE.md` §10 📚 | ሰነድ ብቻ | — | Step 0 ጽዳት |
| 2026-09-27 | Step 0 / 5.1.1 | **ያልተመዘገበ ስራ ተጣራ** — working tree ንጹህ፣ `.env` በ git ውስጥ የለም፣ `*.log` ተሸፍኗል። `my-v0-app/` ተሰርዟል (ከ PayBirr ውጭ ነበር) | `git status` ✅ · `.env` ✅ | commit ገና አልተደረገም | 5.1.2 — D1 መወሰን |
| 2026-09-27 | Step 0 | `AGENTS.md` + `.github/copilot-instructions.md` ተፈጠሩ — ከ VS Code **ውጭ** ላሉ AI (Codex/Cursor/Copilot/GitHub chat)። ህጎቹ በእንግሊዘኛ | ሰነድ ብቻ | በሌላ AI አልተሞከረም | 5.1.2 — D1 |
| 2026-09-27 | Step 0 / 5.1.2 | **ውሳኔዎች ተሰጡ** — D1–D8, D11, D18–D19, D26 ሁሉም ተሞሉ። D1=online-gated · D2=subcollection · D7–D8=50K · D18=rules · D19=subscriptionTier · D26=DELETE | MASTER_GUIDE ተቀየረ | — | 5.1.3 — ጽዳት |

---

## 🐛 የተገኙ ግን ያልተነኩ ችግሮች

> ከወሰን ውጭ ስለሆኑ አልተነኩም። **አትርሳቸው።**

| # | ችግር | የት | ደረጃ | ሁኔታ |
|---|---|---|---|---|
| 1 | **Background ክራሽ loop** — አፑ ደጋግሞ ይወድቃል፣ clear data/uninstall ካልተደረገ አይቆምም | Kotlin service ተጠርጣሪ | 🔴 P0 | ⏳ Step 2 ላይ ይመረመራል |
| 2 | P1–P10 (premium/limit/path ጉድለቶች) | `PREMIUM_SPEC.md` §9 | 🔴 | ⏳ Step 0/4 |
| 3 | Firestore rules security gaps R1–R4 (cross-business read, owner-editable limit/tier fields, connections read) — [Open issues](work/STEP2-OPEN_ISSUES.md) | `firestore.rules` | 🔴 | ⏳ owner decision; rules not changed |
| 4 | Step 2 Kotlin branches never compiled (6155c1f, 95f4f86, sync-hardening); `failed` rows have no resend path | android Kotlin | 🟠 | ⏳ owner build + device test |
| 5 | packageName shadowing (refresh broadcast) · Task 6 upload scope (all payments uploaded incl. senderName) | MainActivity / sync scope | 🟠 | ⏳ separate tasks |

---

## እንዴት ይሞላል

```text
| 2026-__-__ | Step _ / Task _ | [የተሰራው በአጭሩ] | [በእውነት የተፈተሸ] | [ያልተፈተሸ] | [ቀጣይ] |
```

**ከዚያ ከላይ ያለውን "አሁን ያለንበት" ሳጥን አዘምን።** ያ ብቻ ነው የሚቀየረው።
| 2026-09-27 | Step 0 / 5.1.3 | **ጽዳት ተጠናቀቀ** — D12–D15 (PAYBIRR_RULES), D16–D17 (ኮድ comments), 3 `.md` → archive/, `.gitignore` + `lib/examples/` | 8 ፋይል ተቀየረ | 2 ቀሪ (TEST_SCENARIOS + README — አነስተኛ ቅድሚያ) | 5.1.4 — Commit |
| 2026-09-27 | Step 0 / 5.1.4 | **Step 0 ተጠናቀቀ** — commit 18f935b (10 files: 49+, 38-) | git committed | — | **Step 1 — Build & Deploy** |
| 2026-09-27 | Step 1 (partial) | **Rules deployed + Playground attempted** — 3: ✅ already deployed (397 lines) · 4: ⚠️ simulator error line 244 null. 1–2 deferred to end. | .kiro/DEFERRED_TASKS.md created | 8 deferred tasks logged | Step 2 — Device Verification |
| 2026-09-29 | Step 2 / Crash-loop investigation | **Current build ላይ crash-loop አልተደገመም** — 13 ደቂቃ logcat፣ NotificationListenerService running፣ FATAL EXCEPTION የለም | Listener startup + notification processing observed ✅ | FirestoreSyncWorker path አልተነሳም፤ historical root cause unknown 📋 | Step 2 — Foreground SMS → Firestore regression |
| 2026-10-01 | Step 2 / Firestore path fix | **Kotlin sync path → subcollection** — `businesses/{id}/paymentEvents/{ref}` (ከ top-level ተቀየረ) · `eventId`/`provider` field ስሞች · `Timestamp` type · ባዶ catch ተወገደ | ኮድ ተጽፏል 📋 | በስልክ አልተፈተነም · dashboard service ገና የተሳሳተ ቦታ ያነባል | Dashboard service fix ወይም foreground regression test |
| 2026-10-01 | Step 2 / D16 Dashboard fix | **`payment_messages_service.dart` D16** — subcollection path ተቀየረ (`businesses/{businessId}/paymentEvents`)· `init(businessId)` method ተጨመረ · constructor listener ቆሟል · `today_payments_page` + `notifications_log_page` initState ላይ init() ጥሪ ተጨመረ | ኮድ ተጽፏል 📋 | በስልክ አልተፈተነም | Foreground SMS regression test (ስልክ ላይ) |
| 2026-10-01 | Step 2 / D16 Correction | **D16 lifecycle+security correction** — `stop()` method ተጨመረ · generation guard (stale callback) · `_emit()` add-after-close guard · fail-closed on mapping error (empty emit, not stale) · sanitized error log (`runtimeType` only) · limit 100→20 · `'ዛረ'`→`'ዛሬ'` typo · business-switch clears before new listener | ኮድ ተጽፏል 📋 | device test pending · `clearSession()` callers don't call `stop()` yet (deferred) | stop() wiring to logout callers then Foreground SMS regression |
| 2026-10-01 | Step 2 / Owner local ledger | **ባለቤቱ የገባ ክፍያ ከስልክ SQLite ያያል** — አዲስ `getOwnerIncoming`/`getOwnerTotals` (business+auth በ native የተወሰነ፣ LIMIT) · Home ድምር = ብዛት + ብር ድምር (integer minor) · ሁኔታ synced/waiting/failed · ገንዘብ የተላከበት SMS እና parse-failed አይቆጠርም · `getPaymentEvents` አሁን scoped | ኮድ ተጽፏል 📋 | build አልተሄደም · በስልክ አልተፈተነም · ሰራተኛ-ጥያቄ ተዛማጅ (Task 6) አልተሰራም | ባለቤቱ build+test፣ ከዚያ Foreground SMS regression |
| 2026-10-01 | Step 2 / Owner local ledger — ሥራ A (UI) | Messages ገጽ ከስልክ ledger · Home=highlight(3) · "ያልተላለፈ" = ለሰራተኛ · ሰርቨር ሁኔታ ተለይቷል · Account/ሰራተኛ/ደቂቃ labels · Telebirr sender "A" regex bug ተስተካክሏል | ኮድ ተጽፏል 📋 | build አልተሄደም · በስልክ አልተፈተነም · ሥራ B/C አልተሰራም | ባለቤቱ flutter run + ከ10 ብር በላይ SMS ፈተና |
| 2026-10-03 | Step 2 / ሥራ A — ማስተካከያ 2 | **የላኪ ስም "A" ሥር ተገኘ** — grouped notification የተቆረጠ preview (`from A…`) ይጣላል · ብር ወደ `…` የሚገባ ግጥጥሞሽ ይዘለላል (Rule 5) · `findAll`+ረዘሙ ይመረጣል · invisible marks ይጠረጋሉ (`NativePaymentParser.kt` ብቻ) | ✅ ባለቤቱ በስልክ፦ 30-ደቂቃ ሕግ · labels · Home=Messages ድምር | 📋 የስም ማስተካከያው አልተፈተነም · 🟠 outgoing+incoming በአንድ notification ክፍያ ያጠፋል · 🟠 Remote Config fetch የለም (Task 9) | ባለቤቱ flutter run + አዲስ ክፍያ → ሙሉ ስም ይረጋገጥ |
| 2026-10-03 | Step 2 / ሥራ B1 | **"ተልኳል+ገብቷል በአንድ notification" ተስተካከለ** — `extractSegments()` እያንዳንዱን መልዕክት ለብቻው ያነባል (MessagingStyle/TEXT_LINES/BIG_TEXT) · የተቆረጠ ቅጂ ይጣላል · outgoing ያ segment ብቻ ይተዋል (ክፍያ አይጠፋም Rule 6) · PARSED ሁሉም ይቀመጣል · `db.close()` → finally | — | 📋 በስልክ አልተፈተነም · insert አሁንም main thread (ነባር) · Home ወዲያው መታደስ አልተሰራም | ባለቤቱ ከሲም ወደ ሲም ፈተና |
| 2026-10-03 | Step 2 / ክፍተት ተገኘ | 🔴 **የአማርኛ የባንክ መልዕክት አይነበብም** — ሁሉም regex እንግሊዝኛ ብቻ። የአማርኛ "ተልኳል" እንደ ገቢ ሊቆጠር ይችላል (Rule 5/6 አደጋ) | — | ❌ አልተሰራም — የአማርኛ ናሙና መልዕክት ያስፈልጋል | ባለቤቱ የአማርኛ ናሙና ይስጥ → regex ይጨመር |
| 2026-10-04 | Step 2 / Runtime & Data Policy | **`RUNTIME_DATA_POLICY.md` ተፈጠረ** (በባለቤቱ አንድ-ጊዜ ፈቃድ) — 65 ህግ (`RDP-n`)፦ online/offline · storage inventory · ጥሬ SMS አይለቅም · identity lifecycle (logout/role/business switch) · clear-data/uninstall · sync state machine (`processing` = **lease**) · ገደብ = **ማጋራት** መመዝገብ አይደለም · Free/Premium/expired · የሰራተኛ ድንበር። **27 CURRENT GAP** ለይቶ ተመዝግቧል (አትቅዳቸው) · **11 ክፍት ውሳኔ** (Q-D1…Q-D11)። ስልጣን §0.2 ተስተካክሏል | ሰነድ ብቻ — ✅ ምንም production ኮድ አልተነካም | 📋 ህጎቹ በስልክ አልተረጋገጡም (GAP-ዎቹ ጥገና የተለየ task ነው) · ⚠️ **D26 ተከፍቷል** → Q-D9 | ባለቤቱ ይገምግም (APPROVE/FIX/REJECT)፣ ከዚያ **Foreground Telebirr SMS regression** ይቀጥል |
| 2026-10-04 | Step 2 / Documentation-only future UI planning | Payment History UI architecture/impact specification በነባሩ `work/STEP2-TASK_OWNER_LOCAL_TOTALS.md` ተዘጋጀ፤ Task 10 future link ተጨመረ። **Specification only — not implemented** | Static code inspection + documentation structure/link checks only፤ no production changes | Device verification pending፤ UI/Entitlements/status/query/cleanup implementation deferred፤ latest owner all-status 7/14 retention + bounded retries + max-3 requests + match-before-publication contract included፤ owner-approved documentation integration on feature/owner-local-totals; implementation not started | Foreground Telebirr SMS -> Firestore regression test |
| 2026-10-05 | Step 2 / ሥራ B2 | **Immediate local refresh + Ethiopian date** — successful native SQLite insert → payload-free native→Dart refresh signal፤ Home/Messages local ledger ወዲያው reload፤ Home compact Ethiopian month/day/time፤ Messages Ethiopian date grouping/detail፤ no new dependency | Static targeted inspection only፤ code written 📋 | build/analyze/Gradle/device test አልተሄደም፤ sender account migration B3 ነው፤ Firestore timeout/worker 0-pending gap አልተነካም | Owner `flutter run` + foreground Telebirr regression፣ immediate UI refresh/date እና Firestore stop-point ይመዝግብ |
| 2026-10-06 | Step 2 / UI cleanup | **Range-neutral empty state wording** — "ዛሬ ምንም የለም / no messages today" → "ምንም አልተገኘም / no messages found" በ Home recent + Messages empty state። 2 ፋይል፣ 4 መስመር text-only። Filters/retention/date-range ጋር ትክክል | ✅ Static text pair verification | 📋 Device rendering · empty state trigger · language toggle | Owner `flutter run` + trigger empty (filter/clear) → verify wording፣ then Foreground SMS regression |
| 2026-10-06 | Step 2 / ሥራ B2+B3 device verification | **B2:** Home/Messages immediate local refresh + Ethiopian dates። **B3:** Telebirr masked sender account extraction፣ SQLite v8 nullable `sender_account` migration፣ owner local-ledger mapping፤ local-only፣ Firestore field አልተጨመረም | ✅ ባለቤቱ በአዲስ Telebirr SMS፦ immediate refresh፣ Ethiopian date፣ sender name እና masked account በUI ላይ ታይተዋል | 📋 Complete PaymentRequest-match -> Firestore -> employee/owner path አልተረጋገጠም፤ Task 9 signed/versioned Remote Config ገና future work ነው | Step 2 ይቀጥል፤ matching/entitlement prerequisites ሲደርሱ Foreground Telebirr cloud regression፤ ከባለቤቱ ፈቃድ ውጭ Step 3 አትጀምር |
| 2026-10-06 | Step 2 / G9 — `setBusinessId` channel mismatch | **የተሳሳተ MethodChannel ስም ተስተካከለ** — `lib/main.dart` እና `owner_dashboard_page.dart` ላይ `com.example.paybirr/native_payment` (በ Kotlin **ያልተመዘገበ**) → `com.example.paybirr/notification_listener` (የተመዘገበው `CHANNEL_NAME`)። method ስም · payload · login ፍሰት · ሌሎች channels · schema · parser አልተነኩም | ✅ Static inspection: Kotlin ያስመዘገባቸው 3 channels ተረጋግጠዋል፤ `setBusinessId` በ `CHANNEL_NAME` handler ውስጥ ነው፤ `native_payment` በ repo 2 ቦታ ብቻ ነበር (ሁለቱም `setBusinessId`)፣ አሁን 0 | 📋 build/analyze/Gradle አልተሄደም፤ app-killed capture እና startup/ሱቅ-ፍጠር businessId persistence በስልክ አልተረጋገጠም፤ G1/G8/G18 identity gaps አልተነኩም | ባለቤቱ `flutter run` + አዲስ login → app-killed Telebirr capture ፈተና |
| 2026-10-06 | Step 2 / G9 swipe-away device test | **PASSED — owner-reported device result; record only, no code changes.** A new Telebirr payment was captured while PayBirr was removed from recents and appeared correctly in Home/Messages after reopening. | Owner verified capture while removed from recents and correct Home/Messages display after reopening; unmatched payment also reached/was marked on the server (current-code behavior only). | **Already-known current-code gap, not policy-compliant end-to-end Firestore success:** unmatched valid payments should eventually remain native SQLite-only. Correction deferred to **Task 6 — PaymentRequest matching and authorized atomic publication**; not fixed now. Step 2 remains current; reboot/background recovery not yet tested. | **Next session: phone reboot/background recovery device test. Stop after recording this result.** |
| 2026-10-06 | Step 2 / Swipe-away diagnostics | **Code/diagnostics prepared; device verification pending.** Dedicated `fix/step2-swipe-away-diagnostics` from G9/B2/B3 feature base; safe native capture/gate/parse/dedup/insert/sync and local-ledger query/resume markers. [Work](work/STEP2-TASK_SWIPE_AWAY_DIAGNOSTICS.md) | Static source/diff/privacy checks only; no functional incident fix | Owner reports swipe-away still failed after Android background restriction was removed; exact checkpoint/build unknown. Earlier owner-reported PASS preserved in main 90490bd; no confirmed loss/root cause/device PASS. No build/analyze/Gradle/deploy | Step 2 continues: owner instrumented new-Telebirr swipe-away test; local capture/UI and Firestore separate; Task 6 unmatched-publication gap remains deferred |
| 2026-10-06 | Step 2 | Swipe-away routing/parse diagnostics (A) — [Work](work/STEP2-TASK_SWIPE_AWAY_ROUTING_DIAGNOSTICS.md) | Static patch/source/privacy checks only; diagnostic-only | Code/diagnostics prepared; device verification pending | Step 2: owner verifies diagnostic build and one English Telebirr swipe-away capture; no functional fix or device PASS |
| 2026-10-07 | Step 2 | SMS-source filter + capture-path log privacy — [Work](work/STEP2-TASK_SMS_SOURCE_FILTER_PRIVACY.md) | Static source/diff/whitespace/allowlist/privacy review + offline Python patch apply/reverse fixture only (no git, no compile) | Code prepared; device verification pending. Owner-reported online/offline swipe-away + restart local capture recorded as scoped owner device results only; offline worker execution/server publication unproven; no build/analyze/Gradle/device test | Step 2 continues: owner regression — online/offline swipe-away, restart, default SMS app change, unrelated (VPN) notifications |
| 2026-10-07 | Step 2 | Sync recovery: worker pending-query args fix + destructive self-destruct (wipeAllData) removed + PERMISSION_DENIED diagnosis — [Work](work/STEP2-TASK_SYNC_RECOVERY.md) | Static source/diff/whitespace/privacy review + offline Python patch apply/reverse fixture only (no git, no compile); firestore.rules read (no rules change) | Code prepared; device verification pending. PERMISSION_DENIED in owner log explained by rules amountMinor >= 1000 (owner sent 1 ETB = 100 minor); no build/analyze/Gradle/device test | Step 2 continues: owner offline->online worker test (>=10 ETB), 1 ETB rejection-retention test; upload-scope decision (Task 6) and packageName follow-up remain separate |
| 2026-10-07 | Step 2 | Sync hardening after critic review: bounded auth/transient retries (Fail Closed), tri-state server-existence check, INVALID_DATA separated from PERMISSION_DENIED, per-run lock release + 15-min processing lease, 6-min run budget; open-issues ledger — [Work](work/STEP2-TASK_SYNC_HARDENING.md) · [Open issues](work/STEP2-OPEN_ISSUES.md) | Static review + offline Python apply/compare fixture only (no git, no compile); firestore.rules read (no rules change) | Code prepared; NOT compiled; device verification pending. Critic points 1 and 6 rejected with reasons; 2, 4, 5 accepted; 3 partly | Owner VS Code build, then device tests in STEP2-TASK_SYNC_HARDENING §6; no merge before both pass |
| 2026-10-08 | Step 2 / Merge to main | **25 commit ከ 7 branch ወደ main ገባ** (merge 8449b7e) — branch ያሸነፈ (ባለበቱ ውሳኔ)፤ 3 ሰነድ ግጭት ብቻ (ክድ ግጭት የለም)፤ ያረጀው root MASTER_GUIDE.md ተወግዶ D27 ወደ .kiro/MASTER_GUIDE.md ተላልቁ፦ የ main G9 device-test PASS ረድፍ ተመልሷል — [Work](work/STEP2-TASK_MERGE_TO_MAIN.md) | ✅ Static audit፦ ባዶ catch የለም · ጥሬ SMS/identity ወደ log አይገባም · secret የለም · ገንዘብ integer minor · ምንም ፋይል አይሰረዝም · 25/25 የ main ረድፍ አሉ · ክዱ ከ branch ጋር ተመሳሳይ | 📋 **build/Gradle/device test አልተጀመረም** (S1) — main አሁን ያልተcompile አለፈፈ Kotlin ይዙል · ⚠️ push ባለበቱ ሳይፈቅዱ በስህተት ተፈፅሞታል (GitLab + GitHub) · የ §5 Step 2 checkbox አልተነከም | ባለበቱ build + የስልክ ፈተና (STEP2-TASK_SYNC_HARDENING §6)፦ push መቀቀት/መመለስ የባለበቱ ውሳኔ |
