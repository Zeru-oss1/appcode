# Test Kotlin Changes WITHOUT Full Rebuild
# The service runs independently - just restart it!

Write-Host "🔄 Restarting PayBirr app on device..." -ForegroundColor Cyan

# Stop app
adb shell am force-stop com.example.paybirr

# Wait a moment
Start-Sleep -Seconds 2

# Start app
adb shell am start -n com.example.paybirr/.MainActivity

Write-Host "✅ App restarted!" -ForegroundColor Green
Write-Host ""
Write-Host "📱 Now test:" -ForegroundColor Yellow
Write-Host "  1. Send Telebirr from Sim1 → Sim2"
Write-Host "  2. Check if notification appears in app"
Write-Host "  3. Check Firebase Firestore"
Write-Host ""
Write-Host "🔍 Monitor logs:" -ForegroundColor Yellow
Write-Host "  adb logcat | findstr PaybirrNotif"
