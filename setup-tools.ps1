# PaisaPal tool setup for Windows.
# Checks what is installed, then asks before every change. Anything but "y" skips that step.
# Downloads come only from Google (Flutter, Android) and Microsoft (Java).
# Everything goes in one folder, D:\dev. No admin rights needed. Safe to run again.
param([string]$Dev = 'D:\dev')

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Project    = $PSScriptRoot
$Flutter    = Join-Path $Dev 'flutter'
$Jdk        = Join-Path $Dev 'jdk-17'
$Sdk        = Join-Path $Dev 'android-sdk'
$Downloads  = Join-Path $Dev 'downloads'
$FlutterBat = Join-Path $Flutter 'bin\flutter.bat'
$SdkManager = Join-Path $Sdk 'cmdline-tools\latest\bin\sdkmanager.bat'
$Repo       = 'https://dl.google.com/android/repository/'
$Report     = Join-Path $Project 'setup-report.txt'

function Say($text, $color = 'Gray') {
    Write-Host $text -ForegroundColor $color
    Add-Content -Path $Report -Value $text -Encoding UTF8
}
function Ask($what) {
    Write-Host ''
    $yes = (Read-Host "$what [y/N]") -match '^\s*y(es)?\s*$'
    $answer = 'no'; if ($yes) { $answer = 'yes' }
    Add-Content -Path $Report -Value "$what -> $answer" -Encoding UTF8
    return $yes
}
function Get-Download($url, $file, $algorithm, $expected) {
    New-Item -ItemType Directory -Force $Downloads | Out-Null
    & "$env:SystemRoot\System32\curl.exe" -L --fail --retry 3 -o $file $url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $url" }
    $actual = (Get-FileHash $file -Algorithm $algorithm).Hash
    if ($actual -ne $expected) { throw "The download does not match its published checksum, so it was not used: $file" }
    Say '  Checksum matches.' Green
}
function Expand-Zip($zip, $target) {
    New-Item -ItemType Directory -Force $target | Out-Null
    & "$env:SystemRoot\System32\tar.exe" -xf $zip -C $target
    if ($LASTEXITCODE -ne 0) { throw "Could not unzip $zip" }
}
function Get-AndroidList {
    New-Item -ItemType Directory -Force $Downloads | Out-Null
    $xmlFile = Join-Path $Downloads 'android-repository.xml'
    & "$env:SystemRoot\System32\curl.exe" -sSL --fail -o $xmlFile "${Repo}repository2-3.xml"
    if ($LASTEXITCODE -ne 0) { throw 'Could not get the list of Android tools.' }
    $doc = New-Object System.Xml.XmlDocument
    $doc.Load($xmlFile)
    return , $doc
}
function Get-NewTemp($name) {
    $path = Join-Path $Downloads ("$name-" + (Get-Date -Format 'yyyyMMddHHmmss'))
    New-Item -ItemType Directory -Force $path | Out-Null
    return $path
}
function Get-State($path) { if (Test-Path $path) { 'found' } else { 'not installed' } }

Set-Content -Path $Report -Value "PaisaPal setup, $(Get-Date -Format 'yyyy-MM-dd HH:mm')" -Encoding UTF8

try {
    # ---- Checks only, nothing changes here ----
    Say 'Checking your laptop' Cyan
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { throw 'Git was not found on your PATH. Flutter needs it. Install Git for Windows, open a new terminal and run this again.' }
    Say "  Git:         $(& git --version)"
    if ($Dev -match '\s') { throw "The tools folder must not contain spaces: $Dev" }
    $drive = Get-PSDrive -Name $Dev.Substring(0, 1)
    $free = [math]::Round($drive.Free / 1GB)
    Say "  Free space:  $free GB on $($Dev.Substring(0, 2))"
    if ($free -lt 12) { throw 'Please free up space first. About 12 GB is needed.' }
    $other = Get-Command flutter -ErrorAction SilentlyContinue
    if ($other -and $other.Source -notlike "$Flutter*") { throw "Another Flutter is already installed at $($other.Source). Stopping so the two do not clash." }
    Say "  Flutter:     $(Get-State $FlutterBat)"
    Say "  Java 17:     $(Get-State (Join-Path $Jdk 'bin\java.exe'))"
    Say "  Android SDK: $(Get-State $SdkManager)"

    # ---- 1. Flutter ----
    if (-not (Test-Path $FlutterBat)) {
        $list = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
        $rel = $list.releases | Where-Object { $_.hash -eq $list.current_release.stable -and $_.channel -eq 'stable' -and $_.dart_sdk_arch -ne 'arm64' } | Select-Object -First 1
        if (-not $rel) { throw 'Could not find the current stable Flutter version.' }
        if (Ask "1. Download Flutter $($rel.version) (over 1 GB) into ${Flutter}?") {
            if (Test-Path $Flutter) { throw "$Flutter exists but is incomplete. Rename it and run this again." }
            $zip = Join-Path $Downloads (Split-Path $rel.archive -Leaf)
            Get-Download "$($list.base_url)/$($rel.archive)" $zip 'SHA256' $rel.sha256
            Say '  Unzipping. This takes a few minutes.'
            $temp = Get-NewTemp 'flutter'
            Expand-Zip $zip $temp
            Move-Item (Join-Path $temp 'flutter') $Flutter
            Say '  Flutter is in place.' Green
        }
    }

    # ---- 2. Java 17, kept private to Flutter ----
    if (-not (Test-Path (Join-Path $Jdk 'bin\java.exe'))) {
        if (Ask "2. Download Microsoft OpenJDK 17 (about 200 MB) into ${Jdk}? Your other Java versions are not changed.") {
            if (Test-Path $Jdk) { throw "$Jdk exists but is incomplete. Rename it and run this again." }
            $url = 'https://aka.ms/download-jdk/microsoft-jdk-17-windows-x64.zip'
            New-Item -ItemType Directory -Force $Downloads | Out-Null
            $sumFile = Join-Path $Downloads 'jdk-17.sha256.txt'
            & "$env:SystemRoot\System32\curl.exe" -sSL --fail -o $sumFile "$url.sha256sum.txt"
            if ($LASTEXITCODE -ne 0) { throw 'Could not get the Java checksum.' }
            $sum = ((Get-Content $sumFile -Raw).Trim() -split '\s+')[0]
            $zip = Join-Path $Downloads 'jdk-17.zip'
            Get-Download $url $zip 'SHA256' $sum
            $temp = Get-NewTemp 'jdk'
            Expand-Zip $zip $temp
            Move-Item (Get-ChildItem $temp -Directory | Select-Object -First 1).FullName $Jdk
            Say '  Java 17 is in place.' Green
        }
    }

    # ---- 3. Android command line tools ----
    if (-not (Test-Path $SdkManager)) {
        $xml = Get-AndroidList
        # 22.0 first: some Flutter versions misread the licence status with 23 and later.
        $archive = $null
        foreach ($name in 'cmdline-tools;22.0', 'cmdline-tools;latest') {
            $archive = $xml.SelectSingleNode("//*[local-name()='remotePackage'][@path='$name']//*[local-name()='archive'][*[local-name()='host-os']='windows']/*[local-name()='complete']")
            if ($archive) { break }
        }
        if (-not $archive) { throw 'Could not find the Android command line tools.' }
        $size = [math]::Round([long]$archive.size / 1MB)
        if (Ask "3. Download the Android command line tools ($size MB) into ${Sdk}?") {
            $zip = Join-Path $Downloads $archive.url
            Get-Download "$Repo$($archive.url)" $zip 'SHA1' $archive.SelectSingleNode("*[local-name()='checksum']").InnerText
            $temp = Get-NewTemp 'android'
            Expand-Zip $zip $temp
            $parent = Join-Path $Sdk 'cmdline-tools'
            New-Item -ItemType Directory -Force $parent | Out-Null
            Move-Item (Join-Path $temp 'cmdline-tools') (Join-Path $parent 'latest')
            Say '  Android command line tools are in place.' Green
        }
    }

    $ready = (Test-Path $FlutterBat) -and (Test-Path (Join-Path $Jdk 'bin\java.exe')) -and (Test-Path $SdkManager)
    if (-not $ready) { throw 'Stopped here because one of the three tools was skipped. Run this again when you want to continue.' }

    # These two apply to this window only
    $env:JAVA_HOME = $Jdk
    $env:Path = "$(Join-Path $Flutter 'bin');$(Join-Path $Sdk 'platform-tools');$env:Path"

    # ---- 4. Android SDK parts ----
    $api = 36
    $ext = Get-ChildItem (Join-Path $Flutter 'packages\flutter_tools\gradle') -Recurse -Filter 'FlutterExtension.*' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ext -and ((Get-Content $ext.FullName -Raw) -match 'compileSdkVersion[^=\r\n]*=\s*(\d+)')) { $api = $Matches[1] }
    $have = @("android-$api", "android-$api.0") | Where-Object { Test-Path (Join-Path $Sdk "platforms\$_") }
    if (-not $have) {
        $names = @((Get-AndroidList).SelectNodes("//*[local-name()='remotePackage']/@path") | ForEach-Object { $_.Value })
        $platform = @("platforms;android-$api", "platforms;android-$api.0") | Where-Object { $names -contains $_ } | Select-Object -First 1
        $build = $names | Where-Object { $_ -match "^build-tools;$api\.\d+\.\d+$" } | Sort-Object { [version]($_ -replace '^build-tools;', '') } | Select-Object -Last 1
        if (-not $platform -or -not $build) { throw "Could not find the Android $api packages." }
        if (Ask "4. Install Android $api SDK parts? Google's licence is shown first, and you accept it yourself.") {
            & $SdkManager "--sdk_root=$Sdk" 'platform-tools' $platform $build
            if ($LASTEXITCODE -ne 0) { throw 'The Android SDK parts were not installed.' }
            Say '  Android SDK parts are installed.' Green
        }
    }

    # ---- 5. PATH ----
    $wanted = @((Join-Path $Flutter 'bin'), (Join-Path $Sdk 'platform-tools'))
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    $old = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $parts = @($old -split ';' | Where-Object { $_ })
    $missing = @($wanted | Where-Object { $parts -notcontains $_ })
    if ($missing.Count -gt 0) {
        if (Ask "5. Add these to your user PATH, so 'flutter' works in any terminal? $($missing -join ' and ')") {
            $backup = Join-Path $Dev ("path-backup-" + (Get-Date -Format 'yyyyMMddHHmmss') + '.txt')
            Set-Content $backup $old -Encoding UTF8
            $key.SetValue('Path', (($parts + $missing) -join ';'), 'ExpandString')
            # Setting and clearing a temporary variable tells Windows that the PATH changed
            [Environment]::SetEnvironmentVariable('PAISAPAL_SETUP', '1', 'User')
            [Environment]::SetEnvironmentVariable('PAISAPAL_SETUP', $null, 'User')
            Say "  PATH updated. The old value is saved in $backup" Green
        }
    }
    $key.Close()

    # ---- 6. Connect and check ----
    if (Ask '6. Point Flutter to this Java and Android SDK, review the licences and run the check?') {
        & $FlutterBat config --android-sdk $Sdk --jdk-dir $Jdk
        & $FlutterBat doctor --android-licenses
        Say '  Running flutter doctor' Cyan
        & $env:ComSpec /c "`"$FlutterBat`" doctor -v 2>&1" | ForEach-Object { Say "$_" }
    }

    # ---- 7. The app ----
    if (-not (Test-Path (Join-Path $Project 'pubspec.yaml'))) {
        if (Ask "7. Create the Flutter app in ${Project}? Your designs and docs stay as they are.") {
            Push-Location $Project
            try {
                & $FlutterBat create --platforms=android --org com.paisapal --project-name paisapal .
                if ($LASTEXITCODE -ne 0) { throw 'flutter create did not finish.' }
            } finally { Pop-Location }
            Say '  The app is created.' Green
        }
    }
    Say ''
    Say 'Finished. Close and reopen VS Code so it sees the new PATH.' Green
}
catch {
    Say ''
    Say "Stopped: $($_.Exception.Message)" Yellow
}
Write-Host "A record is in $Report"
