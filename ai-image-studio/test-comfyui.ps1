[CmdletBinding()]
param([string]$Root = "")

$ErrorActionPreference = "Stop"
if (-not $Root) {
    $Root = $PSScriptRoot
}
$python = Join-Path $Root ".venv\Scripts\python.exe"
$comfyDir = Join-Path $Root "ComfyUI"
if (-not (Test-Path -LiteralPath $python)) {
    throw "Не найден .venv: $python"
}
if (-not (Test-Path -LiteralPath (Join-Path $comfyDir "main.py"))) {
    throw "Не найден ComfyUI: $comfyDir"
}

& $python -c "import torch; assert torch.cuda.is_available(), 'CUDA is not available'; print('CUDA GPU:', torch.cuda.get_device_name(0))"
if ($LASTEXITCODE -ne 0) {
    throw "PyTorch не видит CUDA GPU; тест не запущен."
}
& $python -c "import comfyui_manager; print('ComfyUI Manager import: OK')"
if ($LASTEXITCODE -ne 0) {
    throw "ComfyUI Manager не импортируется; тест не запущен."
}
if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
    $listener = Get-NetTCPConnection -LocalPort 8188 -State Listen -ErrorAction SilentlyContinue
    if ($listener) {
        throw "Порт 8188 уже занят. Остановите другую службу или выберите другой порт."
    }
}

$stdoutLog = Join-Path $Root "comfyui-test.stdout.log"
$stderrLog = Join-Path $Root "comfyui-test.stderr.log"
Remove-Item -LiteralPath $stdoutLog, $stderrLog -Force -ErrorAction SilentlyContinue
$arguments = @("main.py", "--enable-manager", "--reserve-vram", "1.0", "--fp8_e4m3fn-unet", "--listen", "127.0.0.1", "--port", "8188")
$process = $null
$ready = $false
try {
    $process = Start-Process -FilePath $python -ArgumentList $arguments -WorkingDirectory $comfyDir -PassThru -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog
    for ($i = 0; $i -lt 60; $i++) {
        if ($process.HasExited) {
            throw "ComfyUI завершился до запуска сервера. Смотрите $stdoutLog и $stderrLog"
        }
        try {
            $response = Invoke-WebRequest -Uri "http://127.0.0.1:8188/" -UseBasicParsing -TimeoutSec 2
            if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400) {
                $ready = $true
                break
            }
        } catch {
            # Server is not ready yet.
        }
        Start-Sleep -Seconds 2
    }
    if (-not $ready) {
        throw "ComfyUI не ответил на http://127.0.0.1:8188 за 120 секунд."
    }

    Start-Sleep -Seconds 3
    $logText = ""
    foreach ($log in @($stdoutLog, $stderrLog)) {
        if (Test-Path -LiteralPath $log) {
            $logText += [System.IO.File]::ReadAllText($log)
        }
    }
    if ($logText -match "Traceback|ModuleNotFoundError|ImportError|Prestartup failed|missing_packages") {
        Write-Host "В логах найдены ошибки импорта:" -ForegroundColor Red
        Get-Content $stdoutLog -Tail 60 -ErrorAction SilentlyContinue
        Get-Content $stderrLog -Tail 60 -ErrorAction SilentlyContinue
        throw "Тест не пройден из-за ошибок импорта."
    }
    Write-Host "ComfyUI отвечает на http://127.0.0.1:8188; ошибок импорта не обнаружено." -ForegroundColor Green
    Write-Host "Процесс будет остановлен. Логи: $stdoutLog и $stderrLog"
}
finally {
    if ($process -and -not $process.HasExited) {
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
    }
}
