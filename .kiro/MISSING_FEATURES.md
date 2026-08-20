# 📋 PayBirr - Missing Features for Production

## 🎯 Overview
This document lists ALL missing features, screens, and functionality needed to make PayBirr production-ready.

---

## 🚨 CRITICAL (Must Have Before Launch)

### **1. Onboarding & First-Time User Experience**

#### **1.1 App Tutorial/Onboarding Screens**
**Status:** ❌ Missing  
**Priority:** Critical

**What's needed:**
- Welcome screens (3-4 slides)
- Feature highlights:
  - Slide 1: "የክፍያ አስተዳደር በቀላሉ" - Payment management made easy
  - Slide 2: "የሰራተኞች ግንኙነት" - Connect with employees
  - Slide 3: "ደህንነታቸው የተጠበቀ" - Secure transactions
  - Slide 4: "የእውነተኛ ጊዜ ማሳወቂያዎች" - Real-time notifications
- Skip/Next buttons
- "Get Started" final button
- Should show ONCE on first install
- Store in AppSession: `hasSeenOnboarding`

**Files to create:**
- `lib/auth_screens/onboarding/onboarding_page.dart`
- `lib/auth_screens/onboarding/onboarding_slide.dart`
- Update `main.dart` to check `hasSeenOnboarding`

---

#### **1.2 Fingerprint/Biometric Authentication**
**Status:** ❌ Missing  
**Priority:** Critical

**What's needed:**
- Biometric login option (fingerprint, Face ID)
- Enable/disable in settings
- Fallback to PIN if biometric fails
- "Use Fingerprint" toggle in settings
- Works for both owner and employee

**Package needed:**
```yaml
local_auth: ^2.1.8
```

**Files to create/modify:**
- `lib/services/biometric_service.dart` (new)
- `lib/auth_screens/pin_login_screen.dart` (add biometric button)
- `lib/shared/more/security/security_settings_page.dart` (add toggle)

**Features:**
- Biometric authentication
- PIN fallback
- Device capability check
- User preference storage

---

#### **1.3 Privacy Policy & Terms of Service**
**Status:** ⚠️ Partial (screens exist but content is placeholder)  
**Priority:** Critical (Legal requirement)

**What's needed:**
- Full privacy policy content (Amharic + English)
- Terms of service content (Amharic + English)
- User must accept on first launch
- Checkbox: "I agree to Terms & Privacy Policy"
- Links in settings to view anytime

**Files to update:**
- `lib/shared/more/about/privacy_policy_page.dart` - Replace placeholder
- `lib/shared/more/about/terms_of_service_page.dart` - Replace placeholder
- Create PDF versions for legal compliance
- Add acceptance checkbox to onboarding

**Content needed:**
- Data collection disclosure
- SMS permission explanation
- Notification permission explanation
- User rights
- Data retention policy
- Contact information

---

### **2. Settings & Preferences**

#### **2.1 Notification Settings**
**Status:** ❌ Missing  
**Priority:** High

**What's needed:**
- Enable/disable push notifications
- Notification categories:
  - Payment notifications (Employee)
  - Connection requests (Owner)
  - Payment confirmations (Employee)
  - System announcements (Both)
- Sound settings
- Vibration toggle
- Do Not Disturb schedule

**Files to create:**
- `lib/shared/more/settings/notification_settings_page.dart`

---

#### **2.2 Language Settings**
**Status:** ⚠️ Partial (login screen only)  
**Priority:** High

**What's needed:**
- Language switcher in settings
- Persist language choice across app
- Apply to all screens immediately
- Support: አማርኛ, English (future: Oromiffa, Tigrinya)

**Files to create:**
- `lib/shared/more/settings/language_settings_page.dart`
- Update `AppSession` to store language preference
- Add language change listener

---

#### **2.3 Sound & Background Settings**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- Sound effects toggle (button clicks, success sounds)
- Background/Theme settings:
  - Light mode (default)
  - Dark mode (future)
  - System default
- Animation speed
- Reduce motion (accessibility)

**Files to create:**
- `lib/shared/more/settings/appearance_settings_page.dart`
- `lib/services/sound_service.dart`

---

### **3. Help & Support**

#### **3.1 Contact Support**
**Status:** ⚠️ Partial (sheet exists but not functional)  
**Priority:** High

**What's needed:**
- Email support: support@paybirr.com
- Phone support: +251 XXX XXX XXX
- WhatsApp support button
- In-app chat (future)
- Support ticket system (future)

**Files to update:**
- `lib/shared/more/help/shared_help_support_card.dart`
- Add actual contact methods
- Email compose intent
- Phone dial intent
- WhatsApp deep link

---

#### **3.2 Tutorial Videos**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- YouTube tutorial videos:
  - "How to add employees" (Owner)
  - "How to verify payments" (Employee)
  - "How to use premium features" (Owner)
  - "How to read reports" (Owner)
- Video player in-app or open YouTube app
- Video thumbnails
- Video descriptions

**Files to create:**
- `lib/shared/more/help/tutorial_videos_page.dart`
- Video list with thumbnails
- YouTube deep links

---

#### **3.3 Feedback System**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- "Give us feedback" button
- Star rating (1-5 stars)
- Text feedback form
- Send to Firebase/Backend
- "Thank you" confirmation
- Option to include screenshot

**Files to create:**
- `lib/shared/more/help/feedback_page.dart`
- `lib/services/feedback_service.dart`
- Firestore collection: `feedback`

---

#### **3.4 Buy Me Coffee / Tip Jar**
**Status:** ❌ Missing  
**Priority:** Low

**What's needed:**
- "Support the developer" button
- Donation options:
  - 10 Birr
  - 50 Birr
  - 100 Birr
  - Custom amount
- Payment via Telebirr/Chapa
- "Thank you" message after donation

**Files to create:**
- `lib/shared/more/support/buy_coffee_page.dart`
- Integration with payment gateway

---

#### **3.5 FAQ (Frequently Asked Questions)**
**Status:** ❌ Missing  
**Priority:** High

**What's needed:**
- Categorized FAQ:
  - Getting Started
  - Payment Verification
  - Employee Management
  - Security & Privacy
  - Premium Features
  - Troubleshooting
- Search functionality
- Expandable/collapsible answers
- "Was this helpful?" buttons

**Files to create:**
- `lib/shared/more/help/faq_page.dart`
- `assets/faq_data.json` (content)

**Sample FAQs:**
```yaml
Getting Started:
  - How do I add my first employee?
  - How do I verify a payment?
  - What is the verification code?

Security:
  - Is my PIN stored securely?
  - Can employees access my business data?
  - How do I change my PIN?

Troubleshooting:
  - Why didn't I receive the OTP?
  - Employee can't see connection request
  - Payment not showing in history
```

---

### **4. Account Management**

#### **4.1 Delete Account**
**Status:** ⚠️ Partial (dialog exists but not functional)  
**Priority:** Critical (GDPR/Legal requirement)

**What's needed:**
- Full account deletion flow:
  1. Warning screen (explain consequences)
  2. Disconnect all employees first (Owner)
  3. Disconnect from owner first (Employee)
  4. Enter PIN to confirm
  5. Final confirmation
  6. Delete all user data from Firestore
  7. Delete authentication account
  8. Logout and return to login

**Data to delete:**
- User profile
- Connections
- Payment history
- Messages
- Settings

**Files to update:**
- `lib/employee_screens/more/employee_more_dialogs.dart` (employee)
- `lib/owner_screens/more/widgets/account_settings_card.dart` (owner)
- `lib/services/firebase_service.dart` (add deleteAccount method)

---

#### **4.2 Account Recovery**
**Status:** ❌ Missing  
**Priority:** High

**What's needed:**
- Forgot PIN recovery:
  - Send OTP to phone
  - Verify OTP
  - Create new PIN
- Email recovery option (future)
- Security questions (future)

**Files to create:**
- `lib/auth_screens/account_recovery/forgot_pin_flow.dart`
- Update `forgot_pin_screen.dart` to be functional

---

#### **4.3 Change Phone Number**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- Change phone number flow:
  1. Enter new phone number
  2. Send OTP to new number
  3. Verify OTP
  4. Enter PIN to confirm
  5. Update Firestore
  6. Update Firebase Auth
  7. Notify connected users

**Files to create:**
- `lib/shared/more/account/change_phone_page.dart`

---

### **5. Premium Features (Missing Functionality)**

#### **5.1 Premium Payment Gateway**
**Status:** ⚠️ UI exists but not functional  
**Priority:** High

**What's needed:**
- Payment integration:
  - Telebirr API
  - Chapa API
  - CBE Birr (future)
- Payment flow:
  1. Choose plan (Monthly/Yearly)
  2. Choose payment method
  3. Redirect to payment gateway
  4. Verify payment status
  5. Activate premium
  6. Send confirmation

**Files to update:**
- `lib/owner_screens/payment_premium_page.dart`
- `lib/services/payment_service.dart` (new)
- Backend: Cloud Functions for payment verification

---

#### **5.2 Premium Features Access Control**
**Status:** ⚠️ Partial (limits in place but not enforced)  
**Priority:** High

**What's needed:**
- Enforce premium limits:
  - Employee limit (2 free, 4 premium)
  - Payment history (7 days free, 14 days premium)
  - Reports (basic free, advanced premium)
- Show upgrade prompts
- Grace period after subscription ends
- Downgrade behavior

**Files to update:**
- All screens with premium features
- Add server-side validation (Cloud Functions)

---

### **6. SMS & Notifications**

#### **6.1 SMS Background Service**
**Status:** ❌ Missing  
**Priority:** Critical (Core Feature)

**What's needed:**
- Android SMS listener service
- Parse incoming SMS from banks:
  - Telebirr
  - CBE
  - Awash Bank
  - Dashen Bank
- Extract: sender name, amount, reference ID, timestamp
- Create PaymentEvent in Firestore
- Send push notification to owner

**Files to create:**
- `lib/services/sms_listener_service.dart`
- `android/app/src/main/kotlin/.../SmsReceiver.kt`
- `lib/models/sms_parser_models.dart`

**Permissions needed:**
```xml
<uses-permission android:name="android.permission.RECEIVE_SMS" />
<uses-permission android:name="android.permission.READ_SMS" />
```

---

#### **6.2 Push Notifications (FCM)**
**Status:** ❌ Missing  
**Priority:** Critical

**What's needed:**
- Firebase Cloud Messaging setup
- Push notification types:
  - Connection request received
  - Connection accepted/rejected
  - New payment detected (Owner)
  - Payment confirmed (Employee)
  - Payment rejected (Employee)
  - System announcements
- Notification tap actions (deep links)
- Notification icon and sound

**Files to create:**
- `lib/services/notification_service.dart`
- `lib/services/fcm_handler.dart`
- Update `main.dart` to initialize FCM

**Backend:**
- Cloud Functions to send notifications

---

### **7. Payment Flow (Phase 3)**

#### **7.1 Payment Request & Claim System**
**Status:** ❌ Not started  
**Priority:** Critical (Core Feature)

**What's needed:**
- Employee creates PaymentRequest:
  - Amount
  - Sender name
  - Verification method
- Owner phone receives SMS → creates PaymentEvent
- PaymentEvent contains:
  - Bank name
  - Sender name
  - Amount
  - Reference ID
  - Timestamp
- Claim mechanism:
  - Employee sees unmatched PaymentEvents
  - Employee claims payment
  - Owner verifies sender name matches
  - Owner confirms/rejects

**Files to create:**
- `lib/models/payment_models.dart`
- `lib/services/payment_service.dart`
- `lib/employee_screens/claim_payment_page.dart`
- `lib/owner_screens/verify_payment_page.dart`

**Firestore collections:**
- `paymentRequests/{requestId}`
- `paymentEvents/{eventId}`
- `claims/{claimId}`

---

#### **7.2 Payment History & Reports**
**Status:** ⚠️ UI exists with dummy data  
**Priority:** High

**What's needed:**
- Replace dummy data with Firestore
- Filter by:
  - Date range
  - Employee
  - Bank
  - Status
- Export to:
  - PDF
  - Excel
  - CSV
- Daily/Weekly/Monthly reports
- Revenue analytics
- Employee performance

**Files to update:**
- `lib/owner_screens/today_payments_page.dart`
- `lib/owner_screens/reports_page.dart` (create)

---

### **8. Data & Analytics**

#### **8.1 Offline Mode**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- Cache data locally (SQLite/Hive)
- Sync when online
- Offline indicators
- Queue operations when offline
- Conflict resolution

**Packages needed:**
```yaml
sqflite: ^2.3.0
# or
hive: ^2.2.3
```

---

#### **8.2 Performance Optimization**
**Status:** ❌ Not done  
**Priority:** Medium

**What's needed:**
- Image optimization
- Lazy loading
- Pagination (payment history)
- Caching strategies
- Memory leak prevention
- Performance monitoring

---

### **9. Testing & Quality Assurance**

#### **9.1 Unit Tests**
**Status:** ❌ Missing  
**Priority:** High

**What's needed:**
- Test coverage for:
  - Services (PIN, Firebase, Validation)
  - Models
  - Utilities
- Target: 70%+ code coverage

---

#### **9.2 Integration Tests**
**Status:** ❌ Missing  
**Priority:** Medium

**What's needed:**
- Test complete flows:
  - Login → Dashboard
  - Add employee → Accept connection
  - Create payment → Verify payment

---

#### **9.3 Widget Tests**
**Status:** ❌ Missing  
**Priority:** Low

**What's needed:**
- Test critical widgets
- UI interaction tests
- Accessibility tests

---

### **10. Deployment & DevOps**

#### **10.1 App Store Preparation**
**Status:** ❌ Not started  
**Priority:** Critical

**What's needed:**
- Google Play Store:
  - App screenshots (8+ images)
  - Feature graphic
  - App icon (512x512)
  - Privacy policy link
  - App description (Amharic + English)
  - Release notes
- App signing
- ProGuard rules
- Version code management

---

#### **10.2 iOS Support**
**Status:** ❌ Not tested  
**Priority:** High (if targeting iOS)

**What's needed:**
- Test on iOS simulator
- Fix iOS-specific issues
- Apple Developer account
- App Store Connect setup

---

#### **10.3 Error Monitoring**
**Status:** ⚠️ Partial (ErrorHandler exists)  
**Priority:** High

**What's needed:**
- Firebase Crashlytics setup
- Sentry integration (alternative)
- Error tracking dashboard
- User feedback on errors

---

## 📊 Summary by Priority

### **CRITICAL (Must have before launch):**
1. ✅ Biometric authentication
2. ✅ Privacy Policy & Terms (legal)
3. ✅ Delete account (GDPR)
4. ✅ SMS background service (core feature)
5. ✅ Push notifications (core feature)
6. ✅ Payment request & claim system (core feature)
7. ✅ App Store preparation

### **HIGH (Should have soon):**
8. ✅ Onboarding screens
9. ✅ Notification settings
10. ✅ Language settings
11. ✅ Contact support (functional)
12. ✅ FAQ page
13. ✅ Account recovery
14. ✅ Premium payment gateway
15. ✅ Payment history (real data)
16. ✅ Unit tests

### **MEDIUM (Nice to have):**
17. ✅ Sound settings
18. ✅ Tutorial videos
19. ✅ Feedback system
20. ✅ Change phone number
21. ✅ Offline mode
22. ✅ Performance optimization

### **LOW (Future enhancements):**
23. ✅ Buy me coffee
24. ✅ Widget tests
25. ✅ Dark mode
26. ✅ Multiple languages (Oromiffa, Tigrinya)

---

## 🎯 Recommended Implementation Order

### **Week 1-2: Critical Security & Legal**
1. Privacy Policy & Terms content
2. Biometric authentication
3. Delete account (functional)
4. Account recovery

### **Week 3-4: Core Payment Features (Phase 3)**
5. SMS background service
6. Payment models & claim system
7. Push notifications
8. Payment history (real data)

### **Week 5: User Experience**
9. Onboarding screens
10. FAQ page
11. Notification settings
12. Language settings

### **Week 6: Support & Polish**
13. Contact support (functional)
14. Tutorial videos
15. Feedback system
16. Sound settings

### **Week 7: Premium & Monetization**
17. Premium payment gateway
18. Premium access control
19. Reports & analytics

### **Week 8: Testing & Launch**
20. Unit tests
21. Integration tests
22. Performance optimization
23. App Store preparation
24. LAUNCH 🚀

---

## 📝 Notes

**Current Status:** Phase 2 complete (Employee connection)  
**Next Priority:** Phase 3 (Payment flow) OR Critical features (Biometric, Privacy, Delete account)

**User's Question Addressed:**
- ✅ Fingerprint → Missing, needs implementation
- ✅ Privacy Policy → Partial, needs real content
- ✅ Onboarding Tutorial → Missing, needs implementation
- ✅ Contact Support → Partial, needs to be functional
- ✅ Tutorial Videos → Missing, needs creation
- ✅ Feedback System → Missing, needs implementation
- ✅ Buy Coffee → Missing, nice-to-have
- ✅ Delete Account → Partial, needs to be functional
- ✅ FAQ → Missing, critical for support
- ✅ Sound Settings → Missing, good UX feature
- ✅ Background Service → Missing, critical for SMS

**Additional Missing Features Identified:**
- ✅ Language settings (persistent)
- ✅ Notification settings (granular)
- ✅ Account recovery (forgot PIN)
- ✅ Change phone number
- ✅ Offline mode
- ✅ Premium payment gateway (functional)
- ✅ SMS listener service (CRITICAL)
- ✅ Push notifications (CRITICAL)
- ✅ Testing (unit, integration)
- ✅ App Store assets

---

**Last Updated:** January 2026  
**Document Owner:** Development Team  
**Purpose:** Track all missing features for production readiness
