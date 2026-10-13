# Step 2 — Device verification results and owner-approved handoff

**Date:** 2026-10-13
**Status:** Partial device verification; remaining checks explicitly deferred by owner. Not full Step 2 PASS or production readiness.
**Owner instruction:** Record completed tests, put skipped/remaining checks in DEFERRED_TASKS.md, continue to the next MASTER_GUIDE work. Offline-to-online publication/worker verification will be done with employee request matching rather than repeating unmatched-payment cloud tests now.

## Confirmed local-device results

These are owner-reported results, not independently executed tests. Do not ask the owner to repeat them merely because an older MASTER_GUIDE checkbox is empty.

- [x] Removed from Recent apps -> new real Telebirr SMS captured; payment displayed after reopening. Recorded in PROGRESS.md on 2026-10-06; owner reconfirmed 2026-10-13 at 15:12. This is not Android Force stop.
- [x] Offline SMS -> local capture/display. Earlier result recorded in PROGRESS.md 2026-10-07 and STEP2-TASK_SMS_SOURCE_FILTER_PRIVACY.md section 6. No proof of later worker execution/server publication from this result.
- [x] Phone restart -> local capture/display, as recorded in the same source-filter work document section 6.
- [x] Screen off -> payment arrived and was displayed. Owner explicitly confirmed 2026-10-13 at 15:27. Screen-off capture is not proof of Doze survival.
- [x] Ordinary junk text (owner described it as "500 አበድረኝ") not counted as payment, owner report 2026-10-12. This is a scoped result, not general sender-spoofing protection.
- [x] Reference-less copied-payment-format test: local insertion with MISSING_REFERENCE, not counted as valid income. Owner log 2026-10-13, callback 103. SYNC_HANDOFF/ATTEMPT markers alone do not establish publication.
- [x] Real-sender metadata observation on owner's Samsung: fake contact named 127 -> telMatchesTrusted=false, telOtherNumber=true; owner-identified real 127 -> true/false. This is diagnostic evidence only, not sender enforcement.

## Existing separately confirmed work (not new work in this session)

- S1/O2/O12/O16: owner build/device results tied to commit 7a2f01a, as recorded in SIDE_TASKS.md Completed. Do not broaden O12's owner coverage to unverified employee logout paths.
- R1/R2: main commit 00f7166; emulator 40/40 and owner-confirmed deploy/console/login/business visibility recorded in PROGRESS.md. No new rules deployment in this session.

## Current local build and repository boundary

Owner verified listener blob ca38aeef8917d7c8e42745502ac8667733773a99 on local branch fix/o41-exact-sender and launched the app. Commit/merge/push of this listener change is not confirmed. Documentation is being written to main; no app code is pushed in this handoff. Do not open another code branch until the existing one is resolved with the owner. Never delete the branch or reset the working tree without permission.

## Remaining work

- [ ] O41 real-sender enforcement: deferred, not fixed; see DEFERRED_TASKS.md #4.
- [ ] S2 offline-to-online worker, low-amount rejection/retention and mixed-queue tests: deferred to matching/sharing work; see #5.
- [ ] Other remaining Step 2 checks (Doze, battery, duplicate reference, dead-letter/retry, outstanding listener/path regressions): see #6. None receives a PASS merely from local capture success.
- [ ] Current exact-title/diagnostic branch commit/merge and checklist/log reconciliation: see #7.

## Next authorized work

MASTER_GUIDE section 5.4 — Step 3, Parser Truth: review existing real Telebirr incoming/outgoing samples and current parsers; request only missing samples, particularly Amharic outgoing. Do not repeat completed device checks. No new bank enablement, Remote Config deployment, permission, Firebase rule, data deletion or app change is authorized merely by this handoff. Code changes still require a reviewed diff and owner approval.

## Safety and scope

O3/D27 is still a gap: unmatched payments should remain native SQLite-only; current code uploads all parsed payments. Task 6 must implement eligible request matching, owner authorization, exclusive binding and atomic publication/quota validation; Task 8 must verify employee-safe delivery/status reads. Server acknowledgement does not prove an employee received the payment. Sender/amount/reference parsing is not bank-side payment authentication.

No production code, schemas, entitlements, rules, permissions or stored payments changed in this documentation handoff. Premium/expired/free runtime behavior was not newly tested. Historical PROGRESS rows remain unchanged. This report records evidence and deferrals; it does not imply MASTER_GUIDE checkboxes have already been edited.
