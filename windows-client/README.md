# Windows toast client

A tiny background subscriber that streams your ntfy topic and pops a **native
Windows toast** when the doorbell is pressed — no browser required. It runs
hidden at logon and reconnects automatically.

> You don't *have* to use this. Any [ntfy client](https://docs.ntfy.sh/subscribe/phone/)
> works — the Android/iOS apps and the web app are the easiest options. This script
> exists because ntfy has no official native Windows app.

## Requirements

- Windows 10/11
- Network access to your ntfy server (e.g. both this PC and the server on the same
  LAN, or both on the same [Tailscale](https://tailscale.com) tailnet)
- PowerShell 5.1+ (built in)

## Install

1. Copy this `windows-client` folder somewhere permanent, e.g. `C:\Users\<you>\doorbell-notify\`.
2. Copy `config.example.ps1` to `config.ps1` and edit it:
   ```powershell
   $NtfyServer = "http://100.x.x.x:8082"   # your ntfy server
   $NtfyTopic  = "doorbell-abc123"          # the topic your server publishes to
   $NtfyToken  = ""                         # only if your ntfy requires auth
   ```
3. Run the installer (normal user, **no admin**):
   ```powershell
   .\install.ps1
   ```
   It sets the per-user execution policy to `RemoteSigned`, installs the optional
   BurntToast module for nicer toasts, adds a hidden launcher to your Startup
   folder, and starts it immediately.

## Test

Press the doorbell, or from the server:
```bash
curl -d "test" http://100.x.x.x:8082/doorbell-abc123
```
A toast should appear within a second or two. Runtime activity is logged to
`doorbell-toast.log` in this folder.

## Uninstall

```powershell
.\uninstall.ps1
```
Removes the Startup entry and stops the subscriber.

## Troubleshooting

- **No toast?** Check Focus Assist / Do Not Disturb, confirm the server is reachable
  (`Invoke-RestMethod http://<server>:8082/v1/health`), and read `doorbell-toast.log`.
- **"running scripts is disabled"** — re-run `install.ps1`, or manually:
  `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.
- The script writes each received message to the log even if the toast itself fails,
  so the log tells you whether the problem is delivery or display.
