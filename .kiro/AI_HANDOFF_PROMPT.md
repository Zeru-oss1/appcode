# ለቀጣዩ AI የሚሰጥ መመሪያ (Copy → Paste)

ይህን ገጽ ከፍተህ ከታች ያለውን ሳጥን **ሙሉ በሙሉ ቀድተህ** (copy) ለአዲሱ AI አስገባ።
በአንድ ጊዜ አንድ ችግር ብቻ እንዲሰራ ተጽፎአል። "ቀጥል" እያልክ አንድ በአንድ ታሰራዋለህ።

---

## ሳጥን 1 — የመጀመሪያው መልእክት (አንድ ጊዜ ብቻ)

```
This is a Flutter + Firebase app called PayBirr. I am the owner of the app and I am
NOT a programmer, so explain every step in simple language and never assume I can
read code.

A full read-only audit of this codebase already exists in this repo at:

    .kiro/AUDIT_FINDINGS.md

Do this now, in this exact order:

1. Read .kiro/AUDIT_FINDINGS.md completely, including section §0 (the rules you must
   follow) and §1 (the root causes). Also read .kiro/MASTER_GUIDE.md — that file is
   the project's source of truth. Ignore any completion percentages in other .kiro
   files; they are wrong.

2. Do NOT start coding yet. First reply to me with:
   - a 5-line plain-language summary of what is actually broken,
   - which single issue you will fix first and why,
   - exactly what you are going to change, in one paragraph, before you change it.

3. Then wait for me to say "yes, go ahead".

Hard rules for this whole project:
- Fix exactly ONE issue from the backlog at a time. After each one, stop and report.
  Never batch several issues into one edit.
- Follow the order in §2: Stage 1 first, then Stage 2, then 3, then 4. Stage 1 items
  are blockers - nothing else can be tested until they are done.
- NEVER run `flutter test`, `flutter analyze`, `flutter build`, `flutter run`, or any
  Gradle command. I run all of those myself on my machine and I will paste you the
  output. The same applies to `firebase deploy` - tell me the command and let me run it.
- Keep every change as small as possible. No refactors, no renamed files, no moved
  files, no new packages, no new state-management library. If a fix seems to require a
  refactor, stop and tell me instead of doing it.
- Most of these bugs already have a correct version somewhere else in this same repo.
  The backlog names that reference file and line for each issue. COPY the existing
  correct pattern instead of inventing a new one.
- All user-facing text must exist in both 'አማርኛ' and 'English'. Never delete an
  Amharic string.
- After each fix, tell me in one line: which file you changed, what changed, and what
  I should tap in the app to check that it worked.
- Update .kiro/AUDIT_FINDINGS.md: tick the checkbox [x] for the issue you just fixed
  and add a one-line note.

Start with step 1 now.
```

---

## ሳጥን 2 — ከዚያ በኋላ በየተራው የምትልከው

አንድ ችግር ጨርሶ ሲያሳውቅህ፣ በቃ ይሄን ብቻ ላክ፦

```
Good. Now fix the next issue in the backlog order and stop again when it is done.
```

ኮዱን ከቀየረ በኋላ አንተ `flutter run` አድርገህ ስትሞክር ስህተት ካየህ፦

```
I ran the app and got this. Diagnose it before changing anything, tell me the cause
in one sentence, then propose the smallest possible fix and wait for my yes:

<here paste the red error text from your terminal>
```

AI ሰፋ ያለ ለውጥ ማድረግ ሲጀምር (ብዙ ፋይል ሲቀያይር)፦

```
Stop. That is more than one issue. Undo anything outside the single issue we agreed
on, and show me only the minimal change for that one issue.
```

---

## ማስታወሻ

- አዲሱ AI ይህን repo **በኮምፒውተርህ ላይ** ማየት መቻል አለበት (Claude Code፣ Cursor፣ ወይም ተመሳሳይ)።
- በChatGPT/browser ውስጥ ከሆነ `.kiro/AUDIT_FINDINGS.md` ፋይሉን **ከፍተህ ሙሉ ጽሑፉን** አስገባለት፣
  ከዚያ ከላይ ያለውን ሳጥን 1 ላክ።
- ከመጀመሪያ **Stage 1** ብቻ ትኩረት አድርግ። ስድስቱ Stage 1 ችግሮች እስካልተጠገኑ ድረስ ሌላውን
  መሞከር አይቻልም።
