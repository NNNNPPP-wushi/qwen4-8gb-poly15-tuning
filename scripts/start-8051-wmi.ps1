# Start the Qwen4-8G-Turbo server (8051) detached from the current process tree,
# so it survives a DSH restart. Then wait for /health == ready and give the
# serve.py + engine worker High priority.
#
# Usage:  pwsh -File .\start-8051-wmi.ps1
#         pwsh -File .\start-8051-wmi.ps1 -QwenDir 'D:\Qwen4\Qwen4-8G-Turbo' -Context 131072

param(
    [string]$QwenDir = 'D:\Qwen4\Qwen4-8G-Turbo',
    [int]$Context = 131072,
    [int]$Port = 8051
)

$ErrorActionPreference = 'Stop'
$cmd = 'cmd.exe /c "cd /d ' + $QwenDir + ' && Qwen4.cmd start --context ' + $Context + ' > runtime\start_wmi.log 2>&1"'
$r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd }
Write-Host "Win32_Process.Create -> ReturnValue=$($r.ReturnValue) pid=$($r.ProcessId)"

$h = $null
for ($i = 0; $i -lt 100; $i++) {
    try {
        $h = (Invoke-WebRequest "http://127.0.0.1:$Port/health" -TimeoutSec 3 -UseBasicParsing).Content | ConvertFrom-Json
        if ($h.state -eq 'ready') { break }
    } catch { }
    Start-Sleep -Seconds 3
}
if (-not $h -or $h.state -ne 'ready') {
    Write-Host 'not ready; see runtime\server.log'
    exit 1
}

foreach ($procId in @($h.pid, $h.worker_pid)) {
    try { (Get-Process -Id $procId -ErrorAction SilentlyContinue).PriorityClass = 'High' } catch { }
}
Write-Host "ready: pid=$($h.pid) worker=$($h.worker_pid) ctx=$($h.context)"
