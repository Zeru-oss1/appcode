# Android SMS Listener Setup Guide

## Overview
This guide explains how to set up SMS background listening for PayBirr Android app.

**⚠️ IMPORTANT:** SMS listening only works on Android. iOS doesn't allow apps to read SMS.

---

## Step 1: Add Permissions to AndroidManifest.xml

File: `android/app/src/main/AndroidManifest.xml`

Add these permissions inside `<manifest>` tag:

```xml
<!-- SMS Permissions -->
<uses-permission android:name="android.permission.RECEIVE_SMS" />
<uses-permission android:name="android.permission.READ_SMS" />

<!-- For Android 13+ (API 33+) -->
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
```

---

## Step 2: Create SmsReceiver (Broadcast Receiver)

File: `android/app/src/main/kotlin/com/example/paybirr/SmsReceiver.kt`

```kotlin
package com.example.paybirr

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SmsMessage
import io.flutter.plugin.common.MethodChannel

class SmsReceiver : BroadcastReceiver() {
    companion object {
        var methodChannel: MethodChannel? = null
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Telephony.Sms.Intents.SMS_RECEIVED_ACTION) {
            val bundle = intent.extras ?: return
            val pdus = bundle.get("pdus") as Array<*>? ?: return

            for (pdu in pdus) {
                val smsMessage = SmsMessage.createFromPdu(pdu as ByteArray)
                val sender = smsMessage.displayOriginatingAddress
                val messageBody = smsMessage.messageBody
                val timestamp = smsMessage.timestampMillis

                // Filter only bank SMS
                if (isBankSms(sender)) {
                    // Send to Flutter
                    methodChannel?.invokeMethod("onSmsReceived", mapOf(
                        "sender" to sender,
                        "message" to messageBody,
                        "timestamp" to timestamp
                    ))
                }
            }
        }
    }

    private fun isBankSms(sender: String): Boolean {
        val senderLower = sender.lowercase()
        return senderLower.contains("telebirr") ||
               senderLower.contains("cbe") ||
               sender == "127" ||
               sender == "944" ||
               sender == "8944"
    }
}
```

---

## Step 3: Register Receiver in AndroidManifest.xml

Add inside `<application>` tag:

```xml
<!-- SMS Receiver -->
<receiver
    android:name=".SmsReceiver"
    android:exported="true"
    android:permission="android.permission.BROADCAST_SMS">
    <intent-filter android:priority="999">
        <action android:name="android.provider.Telephony.SMS_RECEIVED" />
    </intent-filter>
</receiver>
```

---

## Step 4: Update MainActivity.kt

File: `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`

```kotlin
package com.example.paybirr

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.paybirr.app/sms_listener"
    private val SMS_PERMISSION_CODE = 100

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        
        // Set channel for SmsReceiver
        SmsReceiver.methodChannel = methodChannel

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkSmsPermission" -> {
                    result.success(hasSmsPermission())
                }
                "requestSmsPermission" -> {
                    requestSmsPermission()
                    result.success(true)
                }
                "startSmsListener" -> {
                    if (hasSmsPermission()) {
                        result.success(true)
                    } else {
                        requestSmsPermission()
                        result.success(false)
                    }
                }
                "stopSmsListener" -> {
                    // Nothing to do - receiver is always active
                    result.success(true)
                }
                "openNotificationSettings" -> {
                    // Not needed for SMS (only for NotificationListenerService)
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun hasSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECEIVE_SMS
        ) == PackageManager.PERMISSION_GRANTED &&
        ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestSmsPermission() {
        val permissions = arrayOf(
            Manifest.permission.RECEIVE_SMS,
            Manifest.permission.READ_SMS
        )
        
        ActivityCompat.requestPermissions(this, permissions, SMS_PERMISSION_CODE)
    }
}
```

---

## Step 5: Test SMS Listener

### Test with Flutter

```dart
// Request permission
final hasPermission = await NotificationListenerService().requestPermission();

if (hasPermission) {
  // Start listening
  await NotificationListenerService().startListening();
  
  // Listen to parsed SMS
  NotificationListenerService().smsReceivedStream.listen((parsedSms) {
    print('Payment detected: ${parsedSms.amountBirr} ETB');
  });
}
```

### Test with Simulated SMS

```dart
// For testing without real SMS
await NotificationListenerService().simulateSms(
  sender: 'Telebirr',
  smsText: 'You have received ETB 500.00 from ABEBE KEBEDE. Ref: TBR123456789',
);
```

---

## Troubleshooting

### Permission not granted
- Make sure you request permission before starting listener
- Check Android version (13+ requires notification permission)

### SMS not detected
- Check sender address in `isBankSms()` method
- Add more bank sender patterns if needed
- Check logcat for debug messages

### Flutter not receiving SMS
- Make sure MethodChannel name matches: `com.paybirr.app/sms_listener`
- Check if `SmsReceiver.methodChannel` is set in MainActivity
- Restart app after code changes

---

## Production Checklist

- [ ] Test with real bank SMS (Telebirr, CBE)
- [ ] Handle permission denied gracefully
- [ ] Add user instructions for SMS permission
- [ ] Test on different Android versions (10, 11, 12, 13+)
- [ ] Test with SIM card removed (should not crash)
- [ ] Test with airplane mode
- [ ] Test background behavior (app in background)

---

## Notes

- **iOS:** SMS reading is not possible on iOS. Owner must manually enter payment details.
- **Permissions:** User must grant SMS permission. Show clear explanation.
- **Battery:** SMS receiver uses minimal battery (event-driven, not polling).
- **Privacy:** Only bank SMS are processed. Other SMS are ignored.
- **Deduplication:** Reference ID is used as document ID to prevent duplicates.

---

**Last Updated:** Phase 3 - Task #4  
**Status:** Ready for implementation
