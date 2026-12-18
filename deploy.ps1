# Naseh Build & Deploy Script

Write-Host "Starting Build Process..."

# 1. Build Flutter Web
Write-Host "Building Flutter Web..."
flutter build web --release

if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter build failed!"
    exit $LASTEXITCODE
}

# 2. Copy Naseh Tasks Module to Build Folder
Write-Host "Syncing Naseh Tasks module..."
if (Test-Path "naseh_tasks") {
    $dest = "build\web\naseh_tasks"
    if (!(Test-Path $dest)) {
        New-Item -ItemType Directory -Path $dest -Force
    }
    Copy-Item -Path "naseh_tasks\*" -Destination $dest -Recurse -Force
    Write-Host "Naseh Tasks synced to build folder."
} else {
    Write-Host "Warning: naseh_tasks folder not found. Skipping sync."
}

# 3. Deploy to Firebase
Write-Host "Deploying to Firebase Hosting..."
firebase deploy

if ($LASTEXITCODE -eq 0) {
    Write-Host "Successfully deployed! Your updates are live."
    Write-Host "Tasks available at: /naseh_tasks/index.html"
} else {
    Write-Host "Firebase deployment failed!"
}
