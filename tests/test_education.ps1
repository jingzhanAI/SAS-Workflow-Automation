# Offline SAS integration tests. No deployment, GitHub credentials or production paths.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$runner = Join-Path $repo 'ci\run_sas.ps1'
$release = Join-Path $repo ("ci_out\release-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $release -Force | Out-Null
Push-Location $repo
try {
    Copy-Item -Path "[0-9][0-9]_*.sas" -Destination $release
    Copy-Item -Path main.sas,config,expected,macros,src,reports -Destination $release -Recurse -Force
} finally { Pop-Location }

function Invoke-EducationCase([string]$label, [string[]]$options, [string]$expectedFailure) {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $runner @options
    $code = $LASTEXITCODE
    $line = $output | Where-Object { $_ -like 'Education run: *' } | Select-Object -First 1
    if (-not $line) { throw "$label did not start. $output" }
    $folder = $line.Substring('Education run: '.Length)
    $checks = @(Import-Csv (Join-Path $folder 'checks.csv'))
    $bundle = @(Get-ChildItem "$folder\agents" -Directory)
    if ($bundle.Count -ne 1) { throw "Missing agent export: $label" }
    $result = Get-Content "$folder\dq_result.json" -Raw | ConvertFrom-Json
    $packet = $bundle[0].FullName
    if ($result.schema_version -ne '1.0' -or $result.observed -ne $checks.Count -or
        $result.inputs.PSObject.Properties.Name.Count -ne 5 -or
        !(Test-Path "$packet\dq_result.json") -or !(Test-Path "$packet\dq_report.csv") -or
        ($env:GITHUB_SHA -and $bundle[0].Name -ne $env:GITHUB_SHA)) { throw "Invalid packet: $label" }
    $csv = Join-Path $folder 'data.csv'
    if (-not (Test-Path "$folder\sas.log")) { throw "No archived log for $label" }
    [xml]$xml = Get-Content ci_out\junit.xml -Raw
    if ($expectedFailure) {
        if (Test-Path "$folder\reports") { throw "Reports exposed for failure: $label" }
    } else {
        foreach ($file in 'performance.xlsx','executive.pdf','dashboard.html') {
            if (!(Test-Path "$folder\reports\$file")) { throw "Missing $file in $folder. $output" }
        }
    }
    if ($expectedFailure -eq 'statistics') {
        $stats = Get-Content "$packet\stat_result.json" -Raw | ConvertFrom-Json
        $slope = $stats.checks | Where-Object metric -eq 'slope'
        if ($code -eq 0 -or $stats.passed -or !$stats.sysinfo -or !$slope -or $slope.passed -or
            $result.gate -ne 'blocked' -or $result.critical -ne 0 -or
            (Test-Path "$folder\warehouse.ready") -or (Test-Path "$packet\data.csv") -or
            [int]$xml.testsuite.failures -eq 0) { throw "Incorrect statistical gate: $output" }
    } elseif ($expectedFailure) {
        $failed = @($checks | Where-Object { $_.status -eq 'FAIL' })
        if ($result.missing_checks.Count -lt 1 -or $result.missing_checks[0] -isnot [string] -or
            $result.gate -ne 'blocked' -or $result.critical -lt 1 -or
            (Test-Path "$packet\data.csv") -or (Test-Path "$folder\warehouse.ready") -or
            $code -eq 0 -or $expectedFailure -notin $failed.check_name -or
            (Test-Path $csv) -or [int]$xml.testsuite.failures -eq 0) {
            throw "$label did not block as expected. $output"
        }
    } else {
        if ($result.gate -ne 'passed' -or $result.critical -ne 0 -or
            $result.warning -ne [int]($label -eq 'warning') -or !(Test-Path "$packet\data.csv") -or
            $code -ne 0 -or $checks.Count -ne 39 -or [int]$xml.testsuite.failures -ne 0) {
            throw "$label failed. $output"
        }
        $stats = Get-Content "$packet\stat_result.json" -Raw | ConvertFrom-Json
        if (!$stats.passed -or $stats.sysinfo -ne 0 -or $stats.checks.Count -ne 6 -or
            ($label -eq 'full-release' -and $stats.reference -ne 'ci_2026') -or
            ($label -eq 'unit' -and $stats.reference -ne 'sas_centered_sql')) { throw "Statistics failed for $label" }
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
    $null = Invoke-EducationCase 'wrong-slope' @('-EducationOnly','-Fault','stat') 'statistics'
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
    $next = @('-ProfileName','ci','-EducationOnly','-Year','2027','-PreviousRun',$smoke)
    $later = Invoke-EducationCase 'warehouse-2027' $next ''
    $history = @(Import-Csv "$later\school_history.csv")
    $old = @($history | Where-Object { $_.school_id -eq '1' -and $_.is_current -eq '0' })
    $new = @($history | Where-Object { $_.school_id -eq '1' -and $_.is_current -eq '1' })
    $totals = @(Import-Csv "$later\fact_totals.csv")
    $prior = Import-Csv "$smoke\fact_totals.csv"
    if ($history.Count -ne 51 -or $old.Count -ne 1 -or $new.Count -ne 1 -or
        $old[0].school_sk -eq $new[0].school_sk -or $old[0].valid_to -ne '2027' -or
        $new[0].valid_from -ne '2027' -or $new[0].school_name -ne 'North Campus' -or
        $totals.Count -ne 2 -or $totals[0].passes -ne $prior.passes -or
        [int]$totals[1].passes -ge [int]$prior.passes) { throw 'SCD or annual policy regression' }
    $after = Invoke-EducationCase 'warehouse-2028' @('-ProfileName','ci','-EducationOnly','-Year','2028','-PreviousRun',$later) ''
    if (@(Import-Csv "$after\school_history.csv").Count -ne 51 -or
        @(Import-Csv "$after\fact_totals.csv").Count -ne 3) { throw 'Unchanged school version duplicated' }
    $null = Invoke-EducationCase 'warning' @('-EducationOnly','-Fault','blank') ''
    $null = Invoke-EducationCase 'critical-missing' ($unit + @('-Fault','blank')) 'missing_school_name'
    . (Join-Path $repo 'ci\quality.ps1')
    $required = @(Get-Content config\dq_required.txt)
    $rows = @(Import-Csv "$smoke\dq_report.csv")
    if (!(Test-QualityReport $rows $required)) { throw 'Valid report rejected' }
    $rows[0].check_name = 'unknown'
    if (Test-QualityReport $rows $required) { throw 'Substituted ID accepted' }
    $rows[0].check_name = $rows[1].check_name
    if (Test-QualityReport $rows $required) { throw 'Duplicate ID accepted' }
    $rows = @(Import-Csv "$smoke\dq_report.csv")
    $rows[0].severity = 'unknown'
    if (Test-QualityReport $rows $required) { throw 'Unknown severity accepted' }
    Write-Host 'PASS report tampering checks'
    $rules = Get-Content config\rules.csv -Raw
    Set-Content config\rules.csv ($rules.Replace('2027,2100','2026,2100')) -Encoding ASCII -NoNewline
    $null = Invoke-EducationCase 'overlap' $unit 'work.bad_rules'
    Set-Content config\rules.csv ($rules.Replace('2027,2100','2028,2100')) -Encoding ASCII -NoNewline
    $null = Invoke-EducationCase 'gap' $unit 'work.bad_rules'
    Set-Content config\rules.csv ($rules.Replace('0.85','1.85')) -Encoding ASCII -NoNewline
    $null = Invoke-EducationCase 'invalid' $unit 'work.invalid_rules'
} finally { Pop-Location }
