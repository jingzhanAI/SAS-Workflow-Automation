# Compare identifiers as well as counts. Partial evidence remains useful on failure.
function Test-QualityReport($rows, $required) {
    if (!$rows -or !$required -or $rows.Count -ne $required.Count) { return $false }
    $ids = @($rows.check_name | Sort-Object -Unique)
    if ($ids.Count -ne $required.Count -or (Compare-Object $ids $required -CaseSensitive)) { return $false }
    foreach ($r in $rows) {
        if (!$r.phase -or !$r.dataset -or !$r.message -or !$r.rule) { return $false }
        $number = 0.0
        foreach ($v in $r.actual,$r.expected) {
            if (![double]::TryParse($v,[Globalization.NumberStyles]::Float,
                [Globalization.CultureInfo]::InvariantCulture,[ref]$number) -or
                [double]::IsNaN($number) -or [double]::IsInfinity($number)) { return $false }
        }
        if ($r.check_name -eq 'missing_school_name') {
            if ($r.rule -ne 'missing_rate' -or [double]$r.actual -lt 0 -or
                [double]$r.actual -ge 0.05 -or [double]$r.warn_at -ne 0.01 -or
                [double]$r.crit_at -ne 0.05) { return $false }
            if ([double]$r.actual -ge 0.01) {
                if ($r.status -cne 'WARN' -or $r.severity -cne 'warning') { return $false }
                continue
            }
        } elseif ([double]$r.actual -ne [double]$r.expected) { return $false }
        if ($r.status -cne 'PASS' -or $r.severity -cne 'info') { return $false }
    }
    return $true
}

function Write-QualityBundle($directory, $sha, $rows, $required, $ok, $runId, $year) {
    $key = 'local'
    if ($sha -match '^[a-fA-F0-9]{40}$') { $key = $sha }
    $dest = Join-Path $directory "agents\$key"
    New-Item -ItemType Directory -Path $dest -ErrorAction Stop | Out-Null
    $gate = 'blocked'
    if ($ok) {
        $gate = 'passed'
        Copy-Item -LiteralPath "$directory\data.csv" -Destination $dest
    }
    $report = [ordered]@{
        schema_version='1.0'; run_id=$runId; academic_year=$year; commit=$sha; gate=$gate
        required=$required.Count; observed=$rows.Count
        critical=@($rows | Where-Object severity -eq 'critical').Count
        warning=@($rows | Where-Object severity -eq 'warning').Count
        info=@($rows | Where-Object severity -eq 'info').Count
        missing_checks=@($required | Where-Object { $_ -notin $rows.check_name })
        checks=@($rows)
        inputs=[ordered]@{
            diagnosis=@('summary.txt','dq_result.json')
            repair=@('dq_result.json')
            audit=@('dq_result.json','junit.xml')
            data_quality=@('dq_result.json')
            statistical_testing=@('dq_result.json')
        }
    }
    if ($ok) {
        $report.inputs.data_quality += 'data.csv'
        $report.inputs.statistical_testing += 'data.csv'
    }
    if (Test-Path "$directory\stat_result.json") {
        $report.inputs.statistical_testing += 'stat_result.json'
        $report.inputs.audit += 'stat_result.json'
    }
    $json = $report | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText("$directory\dq_result.json",$json,[Text.UTF8Encoding]::new($false))
    foreach ($file in 'dq_result.json','summary.txt','junit.xml','dq_report.csv','stat_result.json','stat_sas.csv') {
        if (Test-Path -LiteralPath "$directory\$file") { Copy-Item -LiteralPath "$directory\$file" -Destination $dest }
    }
}
