# Build Fix Script
# Run this in PowerShell

Write-Host "🔧 Setting JAVA_HOME..." -ForegroundColor Cyan

# Try common Java locations
$javaPaths = @(
    "C:\Program Files\Android\Android Studio\jbr",
    "C:\Program Files\Java\jdk-17",
    "C:\Program Files\Java\jdk-11",
    "C:\Program Files (x86)\Java\jdk1.8.0_*"
)

$javaFound = $false
foreach ($path in $javaPaths) {
    if (Test-Path $path) {
        $env:JAVA_HOME = $path
        $env:PATH = "$path\bin;$env:PATH"
        Write-Host "✅ Found Java at: $path" -ForegroundColor Green
        $javaFound = $true
        break
    }
}

if (-not $javaFound) {
    Write-Host "❌ Java not found. Please install JDK or Android Studio" -ForegroundColor Red
    exit 1
}

Write-Host "🔨 Building APK..." -ForegroundColor Cyan
cd android
.\gradlew assembleDebug

if ($LASTEXITCODE -eq 0) {
    Write-Host "✅ Build successful!" -ForegroundColor Green
    Write-Host "📦 APK: android\app\build\outputs\apk\debug\app-debug.apk" -ForegroundColor Yellow
} else {
    Write-Host "❌ Build failed" -ForegroundColor Red
}
