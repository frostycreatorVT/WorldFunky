# World Funky - build WorldFunky_Single.exe with IExpress.
#
# Usage (from the project root):
#   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/windows_single/make_single_exe.ps1
#
# The script zips the release bin/ contents, embeds the ZIP plus launch.vbs in
# an IExpress package and writes export/release/windows/WorldFunky_Single.exe.

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $scriptDir)
$bin = Join-Path $root 'export\release\windows\bin'
$outDir = Join-Path $root 'export\release\windows'
$finalExe = Join-Path $outDir 'WorldFunky_Single.exe'
$stage = Join-Path $outDir 'single_payload'

if (-not (Test-Path (Join-Path $bin 'WorldFunky.exe'))) {
	throw "Missing $bin\WorldFunky.exe. Build the Windows release first."
}

if (Get-Process -Name WorldFunky -ErrorAction SilentlyContinue) {
	throw 'WorldFunky.exe is running. Close the game before packaging.'
}

if (Test-Path $stage) {
	Remove-Item $stage -Recurse -Force
}
New-Item -ItemType Directory -Path $stage -Force | Out-Null

$payload = Join-Path $stage 'WorldFunky_Payload.zip'
Write-Host 'Compressing release files...'
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($bin, $payload, [System.IO.Compression.CompressionLevel]::Optimal, $false)

Copy-Item (Join-Path $scriptDir 'launch.vbs') (Join-Path $stage 'launch.vbs') -Force

$sedPath = Join-Path $stage 'WorldFunky_Single.sed'
$sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$finalExe
FriendlyName=World Funky
AppLaunched=wscript.exe //B //Nologo launch.vbs
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
SourceFiles=SourceFiles
[Strings]
FILE0="WorldFunky_Payload.zip"
FILE1="launch.vbs"
[SourceFiles]
SourceFiles0=$stage\
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
Set-Content -Path $sedPath -Value $sed -Encoding ASCII

if (Test-Path $finalExe) {
	Remove-Item $finalExe -Force
}

$iexpress = Join-Path $env:WINDIR 'System32\iexpress.exe'
if (-not (Test-Path $iexpress)) {
	throw 'iexpress.exe was not found in System32.'
}

Write-Host 'Building WorldFunky_Single.exe with IExpress...'
$proc = Start-Process -FilePath $iexpress -ArgumentList @('/N', '/Q', $sedPath) -Wait -PassThru
if ($proc.ExitCode -ne 0) {
	throw "iexpress failed with exit code $($proc.ExitCode)."
}
if (-not (Test-Path $finalExe)) {
	throw "IExpress did not create $finalExe."
}

$info = Get-Item $finalExe
Write-Host ("Created {0} ({1:N1} MB)" -f $info.FullName, ($info.Length / 1MB))
