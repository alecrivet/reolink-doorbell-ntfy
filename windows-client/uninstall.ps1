# uninstall.ps1 — removes the autostart entry and stops the running subscriber.

$ErrorActionPreference = "SilentlyContinue"

$startup  = [Environment]::GetFolderPath("Startup")
$launcher = Join-Path $startup "doorbell-toast.vbs"
if (Test-Path $launcher) {
    Remove-Item $launcher -Force
    Write-Host "Removed autostart: $launcher"
} else {
    Write-Host "No autostart entry found."
}

Get-CimInstance Win32_Process -Filter 'Name="powershell.exe"' |
    Where-Object { $_.CommandLine -like "*doorbell-toast*" } |
    ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force
        Write-Host "Stopped subscriber PID $($_.ProcessId)"
    }
