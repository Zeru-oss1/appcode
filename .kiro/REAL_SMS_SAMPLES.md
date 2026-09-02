# Real SMS Samples - Payment Notifications

**Source:** User-provided actual bank notifications  
**Date:** 2026-09-02

---

## ✅ Sample 1: CBE Payment (Incoming)

**Sender:** Unknown (CBE)  
**Date:** Unknown

```
Dear Abebaw Abebe Mekonnen You have received ETB 500.00 from account 1**6547 (Habtom H/mariam W/tinsae) to your account 1**5758. Your current balance is ETB503.50. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxGJJ56FW8k1chTMv  for feedback: https://forms.gle/kGNGQpG3mQCCk3iD6
```

**Analysis:**
- Provider: **CBE** (Commercial Bank of Ethiopia)
- Direction: Incoming payment (received)
- Amount: ETB 500.00
- Sender: Habtom H/mariam W/tinsae (account 1**6547)
- Receiver: Abebaw Abebe Mekonnen (account 1**5758)
- Balance: ETB 503.50
- Transaction ID: None explicit (receipt link: v2-hfHCxGJJ56FW8k1chTMv)
- Format: English
- Structure: "You have received ETB X from account Y (Name) to your account Z"

**Key indicators:**
- ✅ "Commercial Bank" / "CBE"
- ✅ "received"
- ✅ "ETB"
- ✅ "balance"
- ✅ Sender name in parentheses
- ✅ Receipt URL: mbreciept.cbe.com.et

---

## ✅ Sample 2: Telebirr Payment (Outgoing - Amharic)

**Sender:** Unknown (Telebirr / Ethio Telecom)  
**Date:** 02/09/2026 12:26:23

```
ውድAbebaw  
ወደ DANIEL BELACHEW(2519****9783) 50.00 ብር በ 02/09/2026 12:26:23  ልከዋል። የሂሳብ እንቅስቃሴ ቁጥርዎ DI22DJ1HG6 ነዉ። የአገልግሎት ክፍያው 0.87 ብር ፤ የአገልግሎት ክፍያው 15% VAT 0.13 ብር ነዉ።  አሁን ያለዎት ቀሪ ሂሳብ 67.31 ብር ነው። የክፍያ መረጃዎን ለማግኘት ማስፈንጠርያውን ይጫኑ፡ https://transactioninfo.ethiotelecom.et/receipt/DI22DJ1HG6  
በቴሌብር ስለተገለገሉ እናመሰግናለን   
ኢትዮ ቴሌኮም
```

**Analysis:**
- Provider: **Telebirr** (Ethio Telecom)
- Direction: Outgoing payment (sent)
- Amount: 50.00 ብር
- Sender: Abebaw (implied)
- Receiver: DANIEL BELACHEW (2519****9783)
- Transaction ID: DI22DJ1HG6
- Service fee: 0.87 ብር
- VAT: 0.13 ብር
- Balance: 67.31 ብር
- Format: Amharic
- Structure: "ወደ [Name](Phone) [Amount] ብር ... ልከዋል"

**Key indicators:**
- ✅ "ቴሌብር" (Telebirr)
- ✅ "ኢትዮ ቴሌኮም" (Ethio Telecom)
- ✅ "ብር"
- ✅ "ልከዋል" (sent)
- ✅ "ቀሪ ሂሳብ" (balance)
- ✅ Transaction number explicit
- ✅ Receipt URL: transactioninfo.ethiotelecom.et

**NOTE:** This is OUTGOING (not incoming). PayBirr should NOT capture outgoing payments.

---

## ✅ Sample 3: Telebirr Payment (Incoming - English)

**Sender:** Unknown (Telebirr)  
**Date:** 29/08/2026 08:08:28

```
Dear Abebaw   
You have received ETB 300.00 from ADNEW NESRO(2519****5865)  on 29/08/2026 08:08:28. Your transaction number is DHT29836OW. Your current E-Money Account balance is ETB 303.97.  
Thank you for using telebirr  
Ethio telecom
```

**Analysis:**
- Provider: **Telebirr** (Ethio Telecom)
- Direction: Incoming payment (received)
- Amount: ETB 300.00
- Sender: ADNEW NESRO (2519****5865)
- Receiver: Abebaw (implied)
- Transaction ID: DHT29836OW
- Balance: ETB 303.97
- Format: English
- Structure: "You have received ETB X from [Name](Phone) on [Date]"

**Key indicators:**
- ✅ "telebirr"
- ✅ "Ethio telecom"
- ✅ "received"
- ✅ "ETB"
- ✅ "E-Money Account balance"
- ✅ Transaction number explicit
- ✅ Phone number format: 2519****XXXX

---

## 🔍 Pattern Analysis

### CBE Format (Incoming):
```
Dear [Receiver Name] You have received ETB [Amount] from account [Account] ([Sender Name]) to your account [Account]. Your current balance is ETB [Balance]. Thanks for Banking with CBE.
```

### Telebirr Format (Incoming - English):
```
Dear [Receiver Name]
You have received ETB [Amount] from [Sender Name]([Phone])  on [Date]. Your transaction number is [TxnID]. Your current E-Money Account balance is ETB [Balance].
Thank you for using telebirr
Ethio telecom
```

### Telebirr Format (Outgoing - Amharic):
```
ውድ[Receiver Name]
ወደ [Recipient Name]([Phone]) [Amount] ብር በ [Date] ልከዋል። የሂሳብ እንቅስቃሴ ቁጥርዎ [TxnID] ነዉ። ... ቀሪ ሂሳብ [Balance] ብር ነው።
በቴሌብር ስለተገለገሉ እናመሰግናለን
ኢትዮ ቴሌኮም
```

---

## 🚨 Critical Observations

### 1. Provider Identification

**CBE:**
- "CBE"
- "Commercial Bank"
- "Banking with CBE"
- URL: mbreciept.cbe.com.et

**Telebirr:**
- "telebirr"
- "Ethio telecom" / "ኢትዮ ቴሌኮም"
- "ቴሌብር"
- URL: transactioninfo.ethiotelecom.et

### 2. Direction (Incoming vs Outgoing)

**Incoming:**
- "You have received"
- "ተቀበሉ"

**Outgoing:**
- "ልከዋል" (sent)
- PayBirr should **NOT capture outgoing**

### 3. Sender Name MANDATORY

All samples have sender name:
- CBE: "(Habtom H/mariam W/tinsae)"
- Telebirr: "ADNEW NESRO", "DANIEL BELACHEW"

### 4. Transaction ID

- CBE: **No explicit transaction ID** (only receipt URL hash)
- Telebirr: Explicit (DI22DJ1HG6, DHT29836OW)

### 5. Phone Numbers

- Telebirr uses phone: 2519****XXXX format
- CBE uses account: 1**XXXX format

---

## ⚠️ Missing Information

### Unknown:
1. **SMS Sender ID** - What shows as sender in SMS app?
   - Is it "127"?
   - Is it "CBE"?
   - Is it "Telebirr"?
   - Is it a phone number?

2. **Notification Source** - How does Android see it?
   - Package name?
   - Notification title?
   - Notification extras?

3. **Outgoing vs Incoming Detection**
   - Can we detect direction reliably?
   - Should PayBirr capture outgoing?

### Action:
- 🔴 Test on real device (Sub-Task 1.4.8)
- 🔴 Capture SMS sender metadata
- 🔴 Verify notification source info

---

## 📋 Implications for Routing

### Current routing logic needs:

1. **"127" keyword alone NOT sufficient**
   - No "127" in any sample
   - Must use "telebirr" or "Ethio telecom"

2. **CBE detection requires:**
   - "CBE" or "Commercial Bank" or URL pattern

3. **Telebirr detection requires:**
   - "telebirr" or "Ethio telecom" or "ኢትዮ ቴሌኮም" or "ቴሌብር"

4. **Structure validation:**
   - Must have "received" or "ተቀበሉ" (incoming only)
   - Must have sender name
   - Must have amount

---

## ✅ Updated Provider Indicators

### Telebirr:
```
- "telebirr" (case insensitive)
- "ethio telecom"
- "ኢትዮ ቴሌኮም"
- "ቴሌብር"
- URL: "transactioninfo.ethiotelecom.et"
```

### CBE:
```
- "cbe" (case insensitive)
- "commercial bank"
- "banking with cbe"
- URL: "mbreciept.cbe.com.et"
```

### NOT reliable alone:
```
❌ "127" - not in samples
❌ "birr" / "ብር" - too generic
❌ "ETB" - too generic
```

---

**Status:** Real samples documented  
**Next:** Update routing logic based on actual patterns
