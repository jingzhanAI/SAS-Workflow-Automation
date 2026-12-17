# Offline SAS integration tests. No deployment, GitHub credentials or production paths.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$runner = Join-Path $repo 'ci\run_sas.ps1'
$release = Join-Path $repo ("ci_out\release-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $release -Force | Out-Null
Push-Location $repo
try {
    Copy-Item -Path "[0-9][0-9]_*.sas" -Destination $release
    Copy-Item -Path main.sas,config,macros,src -Destination $release -Recurse -Force
} finally { Pop-Location }

function Invoke-EducationCase([string]$label, [string[]]$options, [string]$expectedFailure) {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $runner @options
    $code = $LASTEXITCODE
    $line = $output | Where-Object { $_ -like 'Education run: *' } | Select-Object -First 1
    if (-not $line) { throw "$label did not start. $output" }
    $folder = $line.Substring('Education run: '.Length)
    $checks = @(Import-Csv (Join-Path $folder 'checks.csv'))
    $csv = Join-Path $folder 'data.csv'
    if (-not (Test-Path "$folder\sas.log")) { throw "No archived log for $label" }
    [xml]$xml = Get-Content ci_out\junit.xml -Raw
    if ($expectedFailure) {
        $failed = @($checks | Where-Object { $_.status -eq 'FAIL' })
        if ($code -eq 0 -or $expectedFailure -notin $failed.check_name -or
            (Test-Path $csv) -or [int]$xml.testsuite.failures -eq 0) {
            throw "$label did not block as expected. $output"
        }
    } else {
        if ($code -ne 0 -or $checks.Count -ne 29 -or [int]$xml.testsuite.failures -ne 0) {
            throw "$label failed. $output"
        }
        $rows = @(Import-Csv $csv)
        foreach ($r in $rows) {
            if ([int]$r.assessments -ne 4 * [int]$r.students -or
                [double]$r.avg_score -lt 0 -or [double]$r.avg_score -gt 100 -or
                [double]$r.pass_rate -lt 0 -or [double]$r.pass_rate -gt 1 -or
                [double]$r.attendance_rate -lt 0 -or [double]$r.attendance_rate -gt 1 -or
                ([int]$r.seniors -eq 0) -ne [string]::IsNullOrEmpty($r.graduation_rate)) {
                throw "Invalid school metrics in $csv"
            }
        }
    }
    Write-Host "PASS $label (exit $code) $folder"
    return $folder
}

Push-Location $release
try {
    $smoke = Invoke-EducationCase 'full-release' @('-ProfileName','ci') ''
    if (@(Get-ChildItem -Filter '??_*.sas').Count -ne
        @(Select-String -Path ci_out\summary.txt -Pattern '^PASS  \d\d_').Count) {
        throw 'Legacy program count changed'
    }
    $unit = @('-ProfileName','unit','-EducationOnly','-Year','2025')
    $first = Invoke-EducationCase 'unit' $unit ''
    $second = Invoke-EducationCase 'repeat' $unit ''
    $replay = Invoke-EducationCase 'replay' ($unit + @('-SourceLibrary',"$first\raw")) ''
    $hashes = @(@($first,$second,$replay) | ForEach-Object {
        (Get-FileHash -LiteralPath "$_\data.csv").Hash
    } | Sort-Object -Unique)
    if ($hashes.Count -ne 1) { throw 'Repeat or source replay changed the output' }
    $null = Invoke-EducationCase 'duplicate' ($unit + @('-Fault','duplicate')) 'stage.dup_enrollment'
    $null = Invoke-EducationCase 'score' ($unit + @('-Fault','score')) 'stage.bad_assessments'
    $null = Invoke-EducationCase 'orphan' ($unit + @('-Fault','orphan')) 'stage.bad_links'
    if ((Get-Content ci_out\education\2025\LATEST.txt -Raw) -ne (Split-Path $replay -Leaf) -or
        (Get-Content ci_out\education\2026\LATEST.txt -Raw) -ne (Split-Path $smoke -Leaf)) {
        throw 'A failed run or a different year replaced a published partition'
    }
    Write-Host 'PASS annual partition isolation'
} finally { Pop-Location }
