<#
  run_sas.ps1 - run the team's SAS programs on this Windows machine.

  All NN_*.sas programs run in ONE SAS session, in file-name order, so WORK
  datasets created by 01_prep.sas are visible to later programs. The job fails
  if the SAS log has any ERROR line (or WARNING, if FAIL_ON_WARNING=yes).

  The education ETL runs last. -EducationOnly skips the legacy sample.
  Output folder ci_out\ (kept as job artifacts):
    sas.log, sas.lst, results.html + graphs, summary.txt, junit.xml

  Settings (GitHub Actions repository variables or environment variables):
    SAS_EXE          full path to sas.exe (default: standard SAS 9.4 location)
    FAIL_ON_WARNING  "yes" to fail on WARNING lines too
#>
param(
    [ValidateSet('unit','ci','dev','performance')][string]$ProfileName='ci',
    [ValidateRange(2000,2100)][int]$Year=2026,
    [ValidateRange(1,2147483646)][int]$Seed=2026,
    [ValidateSet('none','score','orphan','duplicate','blank','stat')][string]$Fault='none',
    [string]$SourceLibrary,
    [string]$PreviousRun,
    [switch]$EducationOnly,
    [ValidatePattern('^[a-f0-9]{32}$')][string]$JobId,
    [ValidateRange(0,3)][int]$Retries=1,
    [ValidateSet('none','once','always','publish','statistics')][string]$RecoveryFault='none',
    [switch]$Rollback
)
$ErrorActionPreference = 'Stop'
$python = $env:STAT_PYTHON
if (!$python -and $env:pythonLocation) { $python = Join-Path $env:pythonLocation 'python.exe' }
if (!$python -and (Test-Path "$HOME\.local\bin\python3.15.exe")) { $python = "$HOME\.local\bin\python3.15.exe" }
if (!$python) { $python = 'python.exe' }

if ($Rollback -and !$JobId) { throw 'Rollback requires the current JobId and year.' }
$env:EDU_JOB = $JobId.ToLowerInvariant()
$env:EDU_SETTINGS = @{
    ProfileName=$ProfileName; Year=$Year; Seed=$Seed; Fault=$Fault
    EducationOnly=[bool]$EducationOnly; PreviousRun=$PreviousRun; SourceLibrary=$SourceLibrary
} | ConvertTo-Json -Compress
$mode = if ($Rollback) { 'rollback' } else { 'run' }
& $python -I (Join-Path $PSScriptRoot 'recovery.py') $mode $Retries $RecoveryFault
exit $LASTEXITCODE
