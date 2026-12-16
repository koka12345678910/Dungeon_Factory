# Copies the playtest log from a connected phone (debug build, USB debugging on).
# Usage: powershell -ExecutionPolicy Bypass -File tools\pull_analytics.ps1 [-Name tester1] [-Adb path\to\adb.exe]
# The log goes to build\analytics\<name>-<date>.jsonl (the build folder is not committed).
param(
	[string]$Name = "phone",
	[string]$Adb = "",
	[string]$Package = "com.dungeonfactory.prototype"
)

if (-not $Adb) {
	$found = Get-Command adb -ErrorAction SilentlyContinue
	if ($found) { $Adb = $found.Source }
	else {
		foreach ($root in @($env:ANDROID_HOME, "$env:LOCALAPPDATA\Android\Sdk", "${env:ProgramFiles(x86)}\Android\android-sdk")) {
			if ($root -and (Test-Path "$root\platform-tools\adb.exe")) { $Adb = "$root\platform-tools\adb.exe"; break }
		}
	}
}
if (-not $Adb) { Write-Error "adb not found. Pass -Adb <path to adb.exe>."; exit 1 }

$devices = @(& $Adb devices | Where-Object { $_ -match "\tdevice$" })
if ($devices.Count -ne 1) { Write-Error "Connect exactly one phone with USB debugging allowed (found $($devices.Count))."; exit 1 }

$folder = Join-Path (Split-Path $PSScriptRoot -Parent) "build\analytics"
New-Item -ItemType Directory -Force $folder | Out-Null
$target = Join-Path $folder ("{0}-{1}.jsonl" -f $Name, (Get-Date -Format "yyyyMMdd-HHmm"))

# Start-Process redirection keeps the bytes as they are (PowerShell 5.1 pipes would re-encode them).
$raw = "$target.raw"
foreach ($file in @("events.old.jsonl", "events.jsonl")) {
	Start-Process -FilePath $Adb -ArgumentList "exec-out run-as $Package cat files/analytics/$file" `
		-RedirectStandardOutput "$raw.$file" -NoNewWindow -Wait
}
# Keep only event lines: a missing old file or an app that is not installed prints an error instead.
$utf8 = New-Object System.Text.UTF8Encoding $false
$lines = @(foreach ($file in @("events.old.jsonl", "events.jsonl")) {
	[System.IO.File]::ReadAllLines("$raw.$file", $utf8) | Where-Object { $_.StartsWith("{") }
	Remove-Item "$raw.$file"
})

if ($lines.Count -eq 0) {
	Write-Error "No events. Is the debug build installed and was the game started?"
	exit 1
}
[System.IO.File]::WriteAllLines($target, [string[]]$lines, $utf8)
Write-Host "Saved $($lines.Count) events to $target"
