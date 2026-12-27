[CmdletBinding()]
param(
    [string]$AppName = "my-app",
    [string]$Template = "react",
    [string]$TargetRoot = "",
    [switch]$Run
)

$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Refresh-Path {
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$env:Path;$machinePath;$userPath"
}

function Ensure-NodeJs {
    $nodeCommand = Get-Command node -ErrorAction SilentlyContinue
    $npmCommand = Get-Command npm -ErrorAction SilentlyContinue

    if ($nodeCommand -and $npmCommand) {
        return
    }

    Write-Step "Node.js или npm не найден. Устанавливаем Node.js LTS через winget."
    $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue

    if (-not $wingetCommand -and $env:LOCALAPPDATA) {
        $windowsApps = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps"
        if (Test-Path -LiteralPath (Join-Path $windowsApps "winget.exe")) {
            $env:Path = "$windowsApps;$env:Path"
            $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        }
    }

    if (-not $wingetCommand) {
        throw "winget не найден. Установите или обновите Windows App Installer, затем запустите скрипт ещё раз."
    }

    & winget install --id OpenJS.NodeJS.LTS --exact --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        throw "winget не смог установить Node.js LTS. Код ошибки: $LASTEXITCODE"
    }

    Refresh-Path
    if ($env:ProgramFiles) {
        $nodeDirectory = Join-Path $env:ProgramFiles "nodejs"
        if (Test-Path -LiteralPath (Join-Path $nodeDirectory "node.exe")) {
            $env:Path = "$nodeDirectory;$env:Path"
        }
    }

    $nodeAfterInstall = Get-Command node -ErrorAction SilentlyContinue
    $npmAfterInstall = Get-Command npm -ErrorAction SilentlyContinue
    if ((-not $nodeAfterInstall) -or (-not $npmAfterInstall)) {
        throw "Node.js установлен, но команда node или npm ещё не доступна. Закройте и откройте PowerShell заново."
    }
}

if ($AppName -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') {
    throw "Имя приложения должно начинаться с буквы или цифры и содержать только латинские буквы, цифры, _ или -."
}

if ($Template -notmatch '^[A-Za-z0-9-]+$') {
    throw "Шаблон содержит недопустимые символы."
}

if ([string]::IsNullOrWhiteSpace($TargetRoot)) {
    $TargetRoot = Join-Path $PSScriptRoot "generated"
}

if (-not ([System.IO.Path]::IsPathRooted($TargetRoot))) {
    $currentLocation = (Get-Location).Path
    $TargetRoot = Join-Path $currentLocation $TargetRoot
}
$TargetRoot = [System.IO.Path]::GetFullPath($TargetRoot)
$TargetPath = Join-Path $TargetRoot $AppName

if (Test-Path -LiteralPath $TargetPath) {
    throw "Папка уже существует: $TargetPath. Выберите другое имя или целевую папку."
}

Ensure-NodeJs

Write-Step "Node.js $(node --version), npm $(npm --version)"
Write-Step "Создаём проект $AppName (шаблон: $Template) в $TargetPath"

New-Item -ItemType Directory -Path $TargetRoot -Force | Out-Null
Push-Location $TargetRoot
try {
    & npm create vite@latest $AppName -- --template $Template --no-interactive --no-immediate
    if ($LASTEXITCODE -ne 0) {
        throw "create-vite завершился с кодом $LASTEXITCODE."
    }

    Set-Location $TargetPath
    & npm install
    if ($LASTEXITCODE -ne 0) {
        throw "npm install завершился с кодом $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}

if ($Run) {
    Write-Step "Запускаем локальный сервер приложения."
    Push-Location $TargetPath
    try {
        & npm run dev
        if ($LASTEXITCODE -ne 0) {
            throw "npm run dev завершился с кодом $LASTEXITCODE."
        }
    }
    finally {
        Pop-Location
    }
} else {
    Write-Host ""
    Write-Host "Готово! Приложение создано:" -ForegroundColor Green
    Write-Host "  $TargetPath"
    Write-Host ""
    Write-Host "Запуск:"
    Write-Host "  cd `"$TargetPath`""
    Write-Host "  npm run dev"
}
