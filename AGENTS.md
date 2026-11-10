# AGENTS.md — PayBirr

> 🇪🇹 **ለባለቤቱ፦** ይህ ፋይል ከ VS Code **ውጭ** ላሉ AI ነው (Codex · Cursor · Copilot · Jules · GitHub-connected chat)።
> በእንግሊዘኛ የተጻፈው **ሆን ተብሎ ነው** — አብዛኛው AI በእንግሊዝኛ ህግን በተሻለ ይከተላል።
> ሙሉው መመሪያ በአማርኛ [`CLAUDE.md`](CLAUDE.md) እና [`.kiro/AI_CONTEXT.md`](.kiro/AI_CONTEXT.md) ላይ ነው።

---

## 🛑 STOP — read these BEFORE starting any work (only what is listed — do not read all 110+ `.md` files)  before anything do not work more than one branch firstly check it.

1. **`.kiro/PROGRESS.md`** — the **last row only**. It tells you where the work stands.
2. **`.kiro/work/SIDE_TASKS.md` + [`QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md)** — read both in full (they are short). Never skip them.
3. **`.kiro/MASTER_GUIDE.md` §5** — only the Step/Task you were asked to do. §0.2 is the authority order if documents conflict.
4. **`.kiro/RUNTIME_DATA_POLICY.md`** (§0.2 + §10) — **only if** the task touches storage, sync, offline, logout, clear-data or retention.
5. **`CLAUDE.md`** — the full rulebook (Amharic).
6. **`.kiro/PREMIUM_SPEC.md`** (§4) — **only if** the task touches premium, `entitlements`, or the 20/50/7/14 limits. Skip otherwise.
7. **`.kiro/AI_CONTEXT.md`** — **do not read it whole** (356 lines, mostly repeats this file). Read **§5** (report format) when you finish a task, **§7** when you hand off, and **§7.4** (three golden rules: never two AIs on one task · never work without reading `PROGRESS.md` · reject new ideas/refactors outside the task) always. Read other sections only if they agree with `MASTER_GUIDE.md` and the last `PROGRESS.md` row; if they disagree, `MASTER_GUIDE.md` §0.2 wins.
   ⚠️ **No status in `AI_CONTEXT.md`:** §8 no longer carries a status table — the stale one (background crash loop, "never tested on a device") was removed on 2026-10-14. Take the current status **only** from the last [`PROGRESS.md`](.kiro/PROGRESS.md) row. The prices in **§3** (299/2,999 birr) are mock, not decided. Never copy status or numbers from this file.
8. **`.kiro/README.md`** — if you are a new AI, read it once to understand the app's purpose (what PayBirr is and is not).
   ⚠️ Known error: it says FCM. V1 uses **Firestore listeners**; FCM is V2. Where it conflicts with `MASTER_GUIDE.md` or `PREMIUM_SPEC.md`, those win. Take no limits or plan numbers from it.

Only after reading these, start work.

> 📌 **Owner's standing guidance (v3 short), 2026-11-08 — applies to every task, idea and review:** the full text is in [`CLAUDE.md` → «የባለቤቱ ቋሚ መመሪያ (v3 አጭር)»](CLAUDE.md), kept verbatim. Where it is stricter than this file, it wins. Key points: answer in plain Amharic with `file:line` evidence · `git fetch` (read-only) and state the `main` commit + branch · 360° table `situation → risk → guard → test` · plan + approval before code · do **not** run `kotlinc`, an emulator, `flutter test/analyze/build` or Gradle (only `dart format -o none`, `node --check`, `git diff --check`) · money/fraud/rules/security changes get one review round by `opus 5.5` · no push/PR/merge/deploy — deliver **one** `.diff` checked with `git apply --check` on a clean base. PayBirr reads **notifications** only (NotificationListenerService); it never reads the SMS inbox.

> 🤝 **Owner's standing rule, 2026-11-10 — explain simply before and after every task:** full text in [`CLAUDE.md` → «ከስራ በፊትና በኋላ በቀላሉ አስረዳ»](CLAUDE.md). **Before** touching code, tell the owner in plain Amharic: (1) what the problem is, (2) what you will do, (3) what changes afterwards as a `now → after` table, (4) what will **not** change — then ask whether your idea matches theirs and wait for explicit approval. Add nothing the owner did not ask for; if the plan must change mid-task, stop and ask. **After** the task, before the §5 report: what changed (`before → now`, same as the approved plan?), what did not change, and any deviation (or "none"). **Delivery (owner 2026-11-10, replaces the v3 "no push · one `.diff`" point):** commit and push **only to your own work branch** — never to `main`, no PR/merge/deploy — then give the owner the branch name and step-by-step VS Code commands (pull → check → merge → push) written for someone with no coding knowledge. Only the owner merges into `main`.

⚠️ `.kiro/archive/COMPLETE_PROJECT_STATUS.md` and `.kiro/archive/WHERE_WE_ARE.md` are stale (archived 2026-10-14). Do not trust them.

> 🗂️ **The owner's own wording, kept verbatim** (same requirement as item 2 above — not a second list):
>
> Before starting any task, read .kiro/work/SIDE_TASKS.md and QUICK_TASKS.md.
> Never skip these files.

📢 **Owner approval — mandatory, for ANY task** (owner-stated 2026-10-11): **not a single task may be worked without telling the owner first.** This is **not limited to a 3–5 item batch** — one registry row, one QUICK_TASKS item, or one MASTER_GUIDE Step/Task all need the same approval.
1. **Notify the owner and show the full list / plan** — give enough detail for the owner to decide. 🚫 Do **not** compress it to one line.
2. **Wait for explicit approval.**
3. Only then start work.

🔎 **Out-of-scope finding while working a task (MASTER_GUIDE / Step / any task):** do **not** fix it now, and do **not** record it silently.
1. **Tell the owner first, with the full detail** (what · where · why it matters) — 🚫 do **not** compress it to one line.
2. **Then register it** in [`.kiro/work/SIDE_TASKS.md`](.kiro/work/SIDE_TASKS.md) or [`.kiro/work/QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md) — next free ID, never renumber/merge/delete.
3. **Show the owner exactly what you registered** (the ID and the row text you wrote) — nothing is ever filed behind the owner's back.

➕ **Required for every Step 2 session:** read [`.kiro/work/STEP2-OPEN_ISSUES.md`](.kiro/work/STEP2-OPEN_ISSUES.md) (🧊 frozen 2026-10-11 — active items are in the registries above), including [the latest owner G1 decision](.kiro/work/STEP2-OPEN_ISSUES.md#g1-owner-decision). Owner decision dated 2026-10-10: **App Lock is NOT Logout** (keep authenticated owner/business binding and authorized capture; PIN-gated UI). **Full Sign out IS Logout** (Firebase signOut; revoke active native/in-memory capture/sync scope; preserve tenant-scoped local payment records).

**G1 result — owner-stated, 2026-10-11:** G1/O12 (+O16) is merged in `7a2f01a` and was **device-tested by the owner on 2026-10-10**: lock keeps capture · full sign-out stops capture · OTP is required after sign-out · SIM1/SIM2 switching on the same phone showed no cross-account payments. `S1` and `O2` also closed on `7a2f01a` (owner build + device log `UI_LEDGER_SIGNAL_SENT` and `UI_LEDGER_SIGNAL_FORWARDED`, `callback=210`). `S2` stays open — only the logout part was tested; **offline→online worker and the 1-birr rejection were not tested**. O13/H1 follows separately; O14 PIN UX and O15 external audit remain deferred. `RUNTIME_DATA_POLICY.md` alignment is **O29 — not done**. Do not attribute the 15 rows to A without record-level evidence. Read the linked decision for exact warnings, scope, races and acceptance tests. This is documentation/owner-decision routing, not proof of implementation or blanket approval for unrelated tasks.

➕ **Also required if your task touches storage, sync, offline behaviour, logout, clear-data or retention:**
**`.kiro/RUNTIME_DATA_POLICY.md`** — the authority for runtime and data behaviour. Its §10 lists **CURRENT GAPS**: real bugs in today's code. 🚫 Never copy a gap, and never treat current buggy behaviour as policy.

⚠️ There are **110+ other `.md` files** under `.kiro/`. They contradict each other and most are stale. **Do not trust them.** Authority order is in `MASTER_GUIDE.md` §0.2.

---

## What PayBirr is

A payment-verification app for Ethiopian shops. Flutter + Firebase + Android (Kotlin).

A customer pays via Telebirr/CBE. The **owner's** phone receives the bank SMS. The app reads that notification in the background, parses it, and shows the confirmation to the **employee**, who never reads SMS.

🚫 It is **not** a wallet, a payment gateway, or a processor. It never holds or moves money. **It reads and verifies. Nothing else.**

---

## 🔴 Hard rules — non-negotiable

### Scope
1. **One task only.** Do not start the next one. When it's done, stop and report.
2. **Never introduce new ideas, features, libraries, or dependencies.** Build only what `MASTER_GUIDE.md` §5 describes. If you find a problem outside your task's scope — **report it, do not fix it**.
3. **Never refactor, rename, or restructure working code.** Do not touch files your task does not require.
4. **Never delete anything** (file, collection, field, schema) without asking first.

### Money
5. Money is **integer minor units** (`amountMinor`). `double` is for display only. A rounding error is wrong birr, which is lost trust.
6. **Never silently drop a payment.** Once parsed, always write locally first, then attempt sync.
7. **Never double-count a payment.** Firestore doc ID = `referenceId` (idempotency). The same SMS arriving twice must not become two sales.

### Crashes & performance
8. **No crashes.** The app runs in the background — when it crashes there, Android restarts it, it crashes again, and the loop only stops on clear-data/uninstall. **There is an active crash loop right now.**
   Every one of these must be wrapped in try/catch: `NotificationListenerService`, WorkManager `doWork()`, background isolates, MethodChannel handlers, Firestore `snapshots()` (an `onError` is mandatory), all SQLite calls.
   🚫 An empty `catch (_) {}` is **forbidden** — it hides the crash and loses money. Always log, then fail closed.
9. **Speed.** No heavy work on the UI thread (parsing, DB cleanup, VACUUM, crypto). Every query needs `LIMIT` + pagination — `SELECT *` without a `LIMIT` is forbidden.
   Budget: startup < 2s · SMS→SQLite < 500ms · history screen < 300ms · battery < 2%/day.
10. **Assume a weak device:** 2GB-RAM Android Go, Tecno/Infinix/Xiaomi (aggressive background killers), intermittent network.

### Security
11. **Private data never leaves the device.** `localRawPayload` (the raw SMS) must never reach Firestore, logs, or crash reports.
    ⚖️ Google Play's `NotificationListenerService` policy: if raw notification content is sent to a server, **the app gets banned**. This is a launch blocker.
12. **Never relax `firestore.rules`.** Business isolation (Rule 18) · owner-only `PaymentEvent` writes (Rule 22) · fail closed.
    ⚠️ Firebase **Spark (free)** plan: 50k reads / 20k writes per day. One leaked listener stalls every shop. Always dispose listeners.

### Premium
13. **Never hardcode `20` `50` `7` `14` `1` `2`.** Read them from `entitlements`. V1 premium differs in **quantity only**, never behavior.

| | Free | Premium |
|---|---|---|
| Employees | 1 | 2 |
| Payments/day | 20 | 50 |
| History | 7 days | 14 days |
| Banks | 2 | 4 |

Manual Entry · Export · Advanced Reports are **V2**. They do not exist in V1.

### Environment
14. **Never run** `flutter test`, `flutter analyze`, `flutter build`, or any Gradle command. The owner runs these.
15. **Never create a new `.md`** under `.kiro/` — the only exceptions are `.kiro/work/STEP{n}-TASK{n}.md`, `.kiro/work/SIDE_TASKS.md`, `.kiro/work/QUICK_TASKS.md`, `.kiro/steering/task-registries.md` and `.kiro/GLOSSARY.md` (append-only).
    > ℹ️ The three registry files were created under a **one-time owner permission dated 2026-10-11** and are now permanently allowed. That permission covers **only** those three files — no other new `.md`.

---

## ✅ When the task is done — all three are mandatory

The owner **does not read code.** They review work by pasting it into another AI. So spell out what you did.

**1. Report**, in this shape:

```
━━ የተጠናቀቀ ስራ ━━
Step / Task:   [Step _ / Task _]

1. What was built   — 2–3 lines, plain language, no jargon
2. Why it was needed
3. ✅ Verified       — actually tested
   📋 Claimed        — code written but NOT tested
   🧪 Owner tests    — numbered steps the owner can run
4. 💎 Premium        — which entitlements were read? any hardcoded numbers?
5. 🔴 Crash/security — where was try/catch added? is fail-closed preserved?
6. ⚠️ Not done
7. 🐛 Found but left alone (out of scope)
8. ➡️ Next
9. 📚 Teaching       — at most 3 concepts actually used, 2 lines each, IN AMHARIC,
                       with an example drawn from PayBirr itself

━━ የተነኩ ፋይሎች ━━
🆕 created:  path — one line
✏️ changed:  path — one line
🗑️ deleted:  path — one line

📋 Files the owner should copy for external review:
   1. path
   2. path
```

**2. Write `.kiro/work/STEP{n}-TASK{n}.md`** using `.kiro/work/_TEMPLATE.md`. The detail lives **there only**.

**3. Record it in two places:**
- `MASTER_GUIDE.md` §5 — tick the checkbox `[x]` and add **only a link** to the work doc
- `.kiro/PROGRESS.md` — append **one row**. Never edit or delete an existing row.
- `.kiro/GLOSSARY.md` — append one line per new term (never rewrite existing rows)
- `.kiro/work/SIDE_TASKS.md` / `QUICK_TASKS.md` — append one row per out-of-scope finding; update only the status of a row you actually worked on. Never renumber, merge or delete an ID.

🚫 **Never write "100% COMPLETE ✅".** Always separate ✅ **verified** (actually run) from 📋 **claimed** (code written only). Do not overstate.

---

## 🔄 Handoff

If the owner says **"አቁም"** or **"handoff"** — even mid-task — you must produce:

1. Exactly where you got to
2. The touched-file list
3. **One sentence the next AI starts from**
4. A row appended to `.kiro/PROGRESS.md`

**Never leave half-finished work unrecorded.**
