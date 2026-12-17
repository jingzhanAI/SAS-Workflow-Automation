# End-to-end recovery in a disposable release. No production release pointers.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$runner = Join-Path $repo 'ci\run_sas.ps1'
$release = Join-Path $repo ("ci_out\release-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $release | Out-Null
foreach ($item in 'config','main.sas','macros','src','reports','expected') {
    Copy-Item -LiteralPath (Join-Path $repo $item) -Destination $release -Recurse
}
$year = 'ci_out\education\2026'
$first = [guid]::NewGuid().ToString('N')
$second = [guid]::NewGuid().ToString('N')
function Invoke-RecoveryCase([string]$label,[string]$id,[string[]]$extra,[bool]$success) {
    $profileName = if ($id -eq $second) { 'dev' } else { 'unit' }
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $runner -EducationOnly -ProfileName $profileName -JobId $id @extra
    if (($LASTEXITCODE -eq 0) -ne $success) { throw "$label unexpected result: $output" }
    $state = Get-Content ci_out\job_status.json -Raw | ConvertFrom-Json
    if ($state.job.job_id -ne $id) { throw "$label wrong job" }
    Write-Host "PASS $label $($state.job.status) $($state.job.step)"
    return $state
}
function Assert-Pointer([string]$id) {
    if ((Get-Content "$year\LATEST.txt" -Raw) -ne $id) { throw 'Unexpected annual pointer' }
}
Push-Location $release
try {
    $a = Invoke-RecoveryCase 'auto retry' $first @('-RecoveryFault','once') $true
    if ($a.job.attempt -ne 2 -or 'retry' -notin $a.audit.event) { throw 'Retry missing' }
    Assert-Pointer $first
    $b = Invoke-RecoveryCase 'stats interrupt' $second @('-RecoveryFault','statistics') $false
    if ($b.job.step -ne 'statistics') { throw 'Incorrect validation resume point' }
    $data = "$year\$second\data.csv"
    $hash = (Get-FileHash $data).Hash
    $b = Invoke-RecoveryCase 'retry exhausted' $second @('-RecoveryFault','always','-Retries','1') $false
    if ($b.job.step -ne 'reports' -or $b.job.attempt -ne 3) { throw 'Unbounded or missing retry' }
    Assert-Pointer $first
    $b = Invoke-RecoveryCase 'stop before publication' $second @('-RecoveryFault','publish') $false
    if ($b.job.step -ne 'publish' -or (Test-Path "$year\$second\warehouse.ready")) { throw 'Published incomplete job' }
    Assert-Pointer $first
    $pdf = "$year\$second\reports\executive.pdf"
    $pdfHash = (Get-FileHash $pdf).Hash
    $b = Invoke-RecoveryCase 'resume publication' $second @() $true
    Assert-Pointer $second
    if (@($b.audit | Where-Object { $_.step -eq 'sas' -and $_.event -eq 'started' }).Count -ne 1 -or
        (Get-FileHash $data).Hash -ne $hash -or (Get-FileHash $pdf).Hash -ne $pdfHash) {
        throw 'A completed stage was rerun'
    }
    $dup = Invoke-RecoveryCase 'duplicate' $second @() $true
    if ($dup.job.attempt -ne $b.job.attempt -or $dup.audit[-1].event -ne 'duplicate_noop') { throw 'Duplicate execution' }
    $null = Invoke-RecoveryCase 'reject changed seed' $second @('-Seed','9') $false
    $rates = @(Import-Csv "$year\$second\admissions.csv")
    if ($rates.Count -ne 50 -or @($rates.band | Sort-Object -Unique).Count -ne 5) { throw 'Admissions coverage failed' }
    $districtGraduates = ($rates | Measure-Object graduates -Sum).Sum
    $enrolled = @(Import-Csv $data)
    $estimate = ($enrolled | ForEach-Object { [math]::Round([int]$_.seniors * [double]$_.graduation_rate) } | Measure-Object -Sum).Sum
    if ($estimate -ne $districtGraduates) { throw 'Graduates do not reconcile' }
    $null = Invoke-RecoveryCase 'rollback' $second @('-Rollback') $true
    Assert-Pointer $first
    $null = Invoke-RecoveryCase 'repeat rollback' $second @('-Rollback') $true
    Assert-Pointer $first
    Add-Content "$year\$first\data.csv" 'corrupted'
    $bad = Invoke-RecoveryCase 'reject tampering' $first @() $false
    if ($bad.audit[-1].detail -notmatch 'Checkpoint mismatch') { throw 'Tampering went undetected' }
    $sample = Join-Path $repo 'ci_out\dev-reports'
    New-Item -ItemType Directory -Path $sample -Force | Out-Null
    Copy-Item -Path "$year\$second\reports\*" -Destination $sample -Force
    Copy-Item -LiteralPath "$year\$second\admissions.csv" -Destination $sample -Force
} finally { Pop-Location }
