# Runs the Firestore rules tests on the emulator.
# The emulator needs Java 25+, Flutter stays on Java 17, so Java 25 is used
# only inside this script. Run from anywhere: powershell -File run-tests.ps1
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:JAVA_HOME = 'D:\dev\jdk-25'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
if (-not (Test-Path node_modules)) { npm install --no-audit --no-fund }
npm test
