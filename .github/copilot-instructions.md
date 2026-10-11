# PayBirr — Copilot instructions

**Before writing any code, read these three files:**

1. `.kiro/PROGRESS.md` — the **last row** tells you where the work stands
2. `AGENTS.md` — the full rulebook (English)
3. `.kiro/MASTER_GUIDE.md` §5 — only the Step/Task you were asked to do

Plus `.kiro/RUNTIME_DATA_POLICY.md` if your task touches storage, sync, offline behaviour, logout, clear-data or retention. Its §10 lists **CURRENT GAPS** — real bugs in today's code. Never copy one, and never treat current buggy behaviour as policy.

**Task registries — mandatory every session:**

> Before starting any task, read .kiro/work/SIDE_TASKS.md and QUICK_TASKS.md.
> If you find a problem outside your current task: register it there, do NOT fix it now.
> Never skip these files.
> 🛑 **Before working a QUICK_TASKS batch (3–5 items) — do NOT start.** 1. Notify the owner with the list. 2. Wait for approval. 3. Only then work the batch.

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
