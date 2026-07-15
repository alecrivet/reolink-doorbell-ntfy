# doorbell-toast.ps1
# Subscribes to an ntfy topic and shows a native Windows toast for each message.
# Reconnects forever. Configuration comes from config.ps1 next to this script.

$ErrorActionPreference = "Stop"
$ScriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir "config.ps1"
if (-not (Test-Path $ConfigPath)) {
    throw "config.ps1 not found. Copy config.example.ps1 to config.ps1 and edit it."
}
. $ConfigPath   # provides $NtfyServer, $NtfyTopic, and optional $NtfyToken

$NtfyStream = ($NtfyServer.TrimEnd("/")) + "/" + $NtfyTopic + "/json"
$LogFile    = Join-Path $ScriptDir "doorbell-toast.log"

Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue

function Log($msg) {
    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    try { Add-Content -Path $LogFile -Value $line -ErrorAction SilentlyContinue } catch {}
}

# Prefer BurntToast (nicer, its own app identity); fall back to the native API.
$UseBurnt = $false
try { Import-Module BurntToast -ErrorAction Stop; $UseBurnt = $true } catch { $UseBurnt = $false }

function Show-Toast($title, $message, $launch) {
    if ($UseBurnt) {
        try {
            if ($launch) {
                $btn = New-BTButton -Content "Live view" -Arguments $launch
                New-BurntToastNotification -Text $title, $message -Button $btn
            } else {
                New-BurntToastNotification -Text $title, $message
            }
            return
        } catch { Log "BurntToast failed: $($_.Exception.Message); falling back to native" }
    }
    # Native fallback (attributed to Windows PowerShell)
    $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType=WindowsRuntime]
    $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
    $t = $xml.GetElementsByTagName("text")
    $t.Item(0).AppendChild($xml.CreateTextNode($title))   | Out-Null
    $t.Item(1).AppendChild($xml.CreateTextNode($message)) | Out-Null
    if ($launch) {
        $xml.DocumentElement.SetAttribute("launch", $launch)
        $xml.DocumentElement.SetAttribute("activationType", "protocol")
    }
    $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
    $appId = "{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe"
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
}

Log "doorbell-toast starting (BurntToast=$UseBurnt) stream=$NtfyStream"

while ($true) {
    $reader = $null; $client = $null
    try {
        $client = New-Object System.Net.Http.HttpClient
        $client.Timeout = [System.Threading.Timeout]::InfiniteTimeSpan
        if ($NtfyToken) {
            $client.DefaultRequestHeaders.Authorization =
                New-Object System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", $NtfyToken)
        }
        $resp = $client.GetAsync($NtfyStream, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        $resp.EnsureSuccessStatusCode() | Out-Null
        $stream = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $reader = New-Object System.IO.StreamReader($stream)
        Log "connected to ntfy stream"
        while ($null -ne ($line = $reader.ReadLine())) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try { $obj = $line | ConvertFrom-Json } catch { continue }
            if ($obj.event -eq "message") {
                $title = if ($obj.title) { $obj.title } else { "Doorbell" }
                $msg   = if ($obj.message) { $obj.message } else { "" }
                Log "message: $title / $msg"
                Show-Toast $title $msg $obj.click
            }
        }
    } catch {
        Log "stream error: $($_.Exception.Message)"
    } finally {
        if ($reader) { $reader.Dispose() }
        if ($client) { $client.Dispose() }
    }
    Start-Sleep -Seconds 5
}
