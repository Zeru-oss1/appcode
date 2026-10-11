# PayBirr — Copilot instructions

**Before writing any code, read these three files:**

1. `.kiro/PROGRESS.md` — the **last row** tells you where the work stands
2. `AGENTS.md` — the full rulebook (English)
3. `.kiro/MASTER_GUIDE.md` §5 — only the Step/Task you were asked to do

Plus `.kiro/RUNTIME_DATA_POLICY.md` if your task touches storage, sync, offline behaviour, logout, clear-data or retention. Its §10 lists **CURRENT GAPS** — real bugs in today's code. Never copy one, and never treat current buggy behaviour as policy.

**Task registries — mandatory every session:**

> Before starting any task, read .kiro/work/SIDE_TASKS.md and QUICK_TASKS.md.
> Never skip these files.

**Owner approval — mandatory, for ANY task** (owner-stated 2026-10-11): **no task may be worked without telling the owner first.** This is **not limited to a 3–5 item batch** — one registry row, one QUICK_TASKS item, or one MASTER_GUIDE Step/Task all need the same approval.
1. **Notify the owner and show the full list / plan** — enough detail for the owner to decide. Never compress it to one line.
2. **Wait for explicit approval.**
3. Only then start work.

**Out-of-scope finding while working a task:** do not fix it now and do not record it silently.
1. **Tell the owner first, with the full detail** (what · where · why it matters) — never compress it to one line.
2. **Then register it** in `.kiro/work/SIDE_TASKS.md` or `QUICK_TASKS.md` — next free ID, never renumber/merge/delete.
3. **Show the owner exactly what you registered** (ID + the row text you wrote).

⚠️ `.kiro/` holds 110+ other `.md` files. They contradict each other and most are stale. **Do not trust them.**

## Non-negotiable

- **One task only.** Stop and report when it is done.
- **No new ideas, features, or libraries.** Out-of-scope problems get **recorded**, never fixed: append one row (next free ID) to `.kiro/work/SIDE_TASKS.md` or `QUICK_TASKS.md`. Never renumber, merge or delete an ID.
- **Never refactor or rename working code.** Do not touch files the task does not need.
- **Never delete anything without asking.**
- Money is **integer minor units** (`amountMinor`). Never drop a payment silently. Doc ID = `referenceId` (idempotency).
- **No crashes.** Every background callback (`NotificationListenerService`, WorkManager, isolates, MethodChannel, Firestore `snapshots()` with `onError`, SQLite) needs try/catch. An empty `catch (_) {}` is forbidden — log, then fail closed.
- **No heavy work on the UI thread.** Every query needs `LIMIT` + pagination.
- Raw SMS (`localRawPayload`) **never leaves the device** — Play Store policy, app-ban risk.
- Never relax `firestore.rules`. Firebase Spark plan: 50k reads / 20k writes per day.
- Never hardcode `20` `50` `7` `14` `1` `2` — read `entitlements`.
- **Never run** `flutter test/analyze/build` or Gradle. The owner runs those.

## When done

Report using the format in `AGENTS.md`, write `.kiro/work/STEP{n}-TASK{n}.md`, append one row to `.kiro/PROGRESS.md`, add a link in `MASTER_GUIDE.md` §5, and append any out-of-scope finding to `.kiro/work/SIDE_TASKS.md` / `QUICK_TASKS.md`.

Always separate ✅ **verified** from 📋 **claimed**. Never write "100% COMPLETE".
