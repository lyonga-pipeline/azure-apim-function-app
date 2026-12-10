$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:ProgramData 'Compeer\PlatformMonitoring'
New-Item -ItemType Directory -Path $directory -Force | Out-Null
& icacls.exe $directory /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Unable to protect monitoring probe directory.' }
if (-not [System.Diagnostics.EventLog]::SourceExists('Compeer.PlatformMonitoring')) {
    New-EventLog -LogName Application -Source 'Compeer.PlatformMonitoring'
}
Import-Module ActiveDirectory -ErrorAction Stop
$probe = @'
$ErrorActionPreference = 'Stop'
function Send-HealthEvent([int]$Id, [string]$Level, [string]$Message) {
    Write-EventLog -LogName Application -Source 'Compeer.PlatformMonitoring' -EventId $Id -EntryType $Level -Message $Message
}
try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $failures = @(Get-ADReplicationFailure -Target $env:COMPUTERNAME -Scope Server -ErrorAction Stop)
    if ($failures.Count -gt 0) {
        $first = ($failures | Sort-Object FirstFailureTime | Select-Object -First 1).FirstFailureTime
        $minutes = [Math]::Max(0, [Math]::Floor(((Get-Date) - $first).TotalMinutes))
        Send-HealthEvent 9101 'Error' "Code=AD_REPLICATION_FAILURE; DurationMinutes=$minutes; FailureCount=$($failures.Count)"
    } else {
        Send-HealthEvent 9100 'Information' 'Code=AD_REPLICATION_HEALTHY; FailureCount=0'
    }
    $dns = Get-Service -Name DNS -ErrorAction Stop
    if ($dns.Status -eq 'Running') {
        Send-HealthEvent 9103 'Information' 'Code=DNS_SERVICE_RUNNING'
    } else {
        Send-HealthEvent 9102 'Error' 'Code=DNS_SERVICE_STOPPED'
    }
} catch {
    # Do not expose directory responses or exception text in telemetry.
    Send-HealthEvent 9104 'Error' 'Code=DC_PROBE_FAILED; InspectProbeLocally=1'
    exit 1
}
'@
$file = Join-Path $directory 'Test-DomainControllerHealth.ps1'
Set-Content -Path $file -Value $probe -Encoding UTF8
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$file`""
$trigger = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Minutes 5)
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 4) -MultipleInstances IgnoreNew -StartWhenAvailable
Register-ScheduledTask -TaskName 'Compeer-Platform-DC-Health' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $file
if ($LASTEXITCODE -ne 0) { throw 'DC probe test failed; inspect event 9104 locally.' }
Write-Output 'DC health probe installed and initial probe completed.'
