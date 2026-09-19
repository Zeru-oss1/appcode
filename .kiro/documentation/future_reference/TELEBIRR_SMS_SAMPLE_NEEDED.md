# 🚨 Telebirr SMS Sample Needed

## Why
The Telebirr parser has **NEVER been tested with real SMS**.  
All patterns are "educated guesses" and may be completely wrong.

## What We Need

ከሲም1 → ሲም2 Telebirr transfer ስታደርግ የሚመጣውን **እውነተኛ SMS** ሙሉ በሙሉ copy paste ያድርጉልኝ።

### Example (what we THINK it says):
```
You received 50.00 Birr from Abebe Kebede
Ref: TXN123456789
Balance: 1,250.00 Birr
Date: 05/09/2026 15:30
```

### Or Amharic version:
```
50.00 ብር ተቀበሉ ከ አበበ ከበደ
ማጣቀሻ: TXN123456789
ቀሪ ሂሳብ: 1,250.00 ብር
ቀን: ፭/፱/፪ሺ፲፮
```

## Current Status
✅ SMS package check disabled (will accept from ANY app)
✅ Sender "127" trusted
❓ Parser regex UNVERIFIED (may fail completely)

## Next Steps
1. Share REAL Telebirr SMS text here
2. I will update regex patterns to match EXACTLY
3. Rebuild and test again

