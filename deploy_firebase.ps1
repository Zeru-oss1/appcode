# Firebase Deployment Script for PayBirr
# Run this after: flutterfire configure --project=paybirr

Write-Host "🔥 Firebase Deployment for PayBirr" -ForegroundColor Cyan
Write-Host "====================================`n" -ForegroundColor Cyan

# Check if firebase CLI is installed
Write-Host "✓ Checking Firebase CLI..." -ForegroundColor Yellow
$firebaseVersion = firebase --version 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Firebase CLI not installed!" -ForegroundColor Red
    Write-Host "Install with: npm install -g firebase-tools" -ForegroundColor Yellow
    exit 1
}
Write-Host "✓ Firebase CLI version: $firebaseVersion`n" -ForegroundColor Green

# Check if user is logged in
Write-Host "✓ Checking Firebase login..." -ForegroundColor Yellow
$loginCheck = firebase login:list 2>&1
if ($loginCheck -match "No authorized accounts") {
    Write-Host "❌ Not logged in to Firebase!" -ForegroundColor Red
    Write-Host "Run: firebase login" -ForegroundColor Yellow
    exit 1
}
Write-Host "✓ Firebase login OK`n" -ForegroundColor Green

# Check if firebase_options.dart exists
Write-Host "✓ Checking Firebase configuration..." -ForegroundColor Yellow
if (-not (Test-Path "lib/firebase_options.dart")) {
    Write-Host "❌ firebase_options.dart not found!" -ForegroundColor Red
    Write-Host "Run: flutterfire configure --project=paybirr" -ForegroundColor Yellow
    exit 1
}
Write-Host "✓ Firebase configuration OK`n" -ForegroundColor Green

# Deploy Firestore rules
Write-Host "📤 Deploying Firestore rules..." -ForegroundColor Yellow
firebase deploy --only firestore:rules
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Failed to deploy Firestore rules!" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Firestore rules deployed`n" -ForegroundColor Green

# Deploy Firestore indexes
Write-Host "📤 Deploying Firestore indexes..." -ForegroundColor Yellow
firebase deploy --only firestore:indexes
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Failed to deploy Firestore indexes!" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Firestore indexes deployed`n" -ForegroundColor Green

# Deploy Storage rules
Write-Host "📤 Deploying Storage rules..." -ForegroundColor Yellow
firebase deploy --only storage:rules
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ Failed to deploy Storage rules!" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Storage rules deployed`n" -ForegroundColor Green

Write-Host "====================================`n" -ForegroundColor Cyan
Write-Host "✅ All Firebase rules deployed successfully!" -ForegroundColor Green
Write-Host "`n🎯 Next steps:" -ForegroundColor Cyan
Write-Host "  1. Verify rules in Firebase Console" -ForegroundColor White
Write-Host "  2. Test authentication flow" -ForegroundColor White
Write-Host "  3. Test data creation and reading" -ForegroundColor White
Write-Host "`n💡 Firebase Console:" -ForegroundColor Cyan
Write-Host "  https://console.firebase.google.com/project/paybirr`n" -ForegroundColor Blue
