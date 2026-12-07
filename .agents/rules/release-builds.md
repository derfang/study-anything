---
trigger: always_on
description: Procedures for compiling, packaging, and storing release artifacts in the releases folder for Android and Windows.
---

## Release Builds & Packaging Invariant

Whenever building release artifacts for the StudyAnything app:

### 1. Artifact Placement in `releases/`
Always copy and package the compiled release binaries into their respective platform subdirectories in `releases/`. If only one platform is built, only update that platform's release folder.

#### For Android Release Builds:
After running `flutter build apk --release`:
1. Ensure `releases/Android/` exists.
2. Copy the APK:
   ```powershell
   Copy-Item "build\app\outputs\flutter-apk\app-release.apk" -Destination "releases\Android\app-release.apk" -Force
   ```
3. Create the compressed ZIP bundle:
   ```powershell
   Compress-Archive -Path "releases\Android\app-release.apk" -DestinationPath "releases\Android\StudyAnything_Android.zip" -Force
   ```

#### For Windows Release Builds:
1. Compile Windows release:
   ```powershell
   flutter build windows --release
   ```
2. Ensure `releases/Windows/` exists.
3. Package the complete release folder into `releases\Windows\StudyAnything_Windows.zip`:
   ```powershell
   $dest = "releases\Windows\StudyAnything_Windows.zip"
   if (Test-Path $dest) { Remove-Item $dest -Force }
   Compress-Archive -Path "build\windows\x64\runner\Release\*" -DestinationPath $dest
   ```

### 2. Build Cache & Disk Space Reclaim Procedure
- **Incremental Builds Invariant**: Do **not** automatically run `flutter clean` after routine builds unless explicitly requested.
- **Strict Safety Invariants (DO NOT TOUCH)**:
  - **NEVER** delete or alter `releases/` when cleaning caches.
  - **NEVER** touch local progress/course files, assets, or source code.
