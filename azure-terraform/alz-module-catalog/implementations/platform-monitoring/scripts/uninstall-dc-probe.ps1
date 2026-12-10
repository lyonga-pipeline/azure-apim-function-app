# Run through the approved VM owner before removing dc_health_probe from Terraform.
$ErrorActionPreference = 'Stop'
$task = Get-ScheduledTask -TaskName 'Compeer-Platform-DC-Health' -ErrorAction SilentlyContinue
if ($task) {
    Stop-ScheduledTask -TaskName 'Compeer-Platform-DC-Health' -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName 'Compeer-Platform-DC-Health' -Confirm:$false
}
$file = Join-Path $env:ProgramData 'Compeer\PlatformMonitoring\Test-DomainControllerHealth.ps1'
if (Test-Path $file) { Remove-Item -LiteralPath $file -Force }
# Keep historical Application events and the event-source registration for audit continuity.
Write-Output 'DC health task retired. Historical audit events retained.'
