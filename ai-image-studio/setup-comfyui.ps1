[CmdletBinding()]
param(
    [string]$Root = "",
    [string]$CudaIndex = "",
    [switch]$Test,
    [switch]$IncludeComfyCli
)

$ErrorActionPreference = "Stop"
$SourceDir = $PSScriptRoot
$minFreeBytes = [int64]80 * 1024 * 1024 * 1024

function Write-Header {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-WarningMessage {
    param([string]$Message)
    Write-Host "WARNING: $Message" -ForegroundColor Yellow
}

function Refresh-Path {
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$env:Path;$machinePath;$userPath"
    $extraPaths = @(
        "${env:ProgramFiles}\Python313",
        "${env:ProgramFiles}\Python313\Scripts",
        "${env:LocalAppData}\Programs\Python\Python313",
        "${env:LocalAppData}\Programs\Python\Python313\Scripts",
        "${env:ProgramFiles}\7-Zip",
        "${env:ProgramFiles}\ffmpeg\bin",
        "${env:ProgramFiles}\FFmpeg\bin"
    )
    foreach ($path in $extraPaths) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            $env:Path = "$path;$env:Path"
        }
    }
}

function Confirm-LargeInstall {
    param(
        [string]$Name,
        [double]$EstimatedGB
    )
    if ($EstimatedGB -ge 1) {
        Write-Host ""
        Write-Host "$Name — примерный размер загрузки: $EstimatedGB ГБ." -ForegroundColor Yellow
        $answer = Read-Host "Продолжить установку? [y/N]"
        if ($answer -notmatch '^[Yy]$') {
            throw "Установка отменена пользователем: $Name"
        }
    }
}

function Install-WingetPackage {
    param(
        [string]$Id,
        [string]$Name,
        [string]$CommandName
    )
    if ($CommandName -and (Get-Command $CommandName -ErrorAction SilentlyContinue)) {
        Write-Host "$Name уже доступен."
        return
    }
    Write-Host "Устанавливаем $Name через winget ($Id)..."
    & winget install --id $Id --exact --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        throw "winget не смог установить $Name. Код ошибки: $LASTEXITCODE"
    }
    Refresh-Path
}

function Clone-Repository {
    param(
        [string]$Url,
        [string]$Destination
    )
    if (Test-Path -LiteralPath (Join-Path $Destination ".git")) {
        Write-Host "Репозиторий уже есть: $Destination"
        return
    }
    if (Test-Path -LiteralPath $Destination) {
        throw "Папка существует, но это не Git-репозиторий: $Destination"
    }
    Write-Host "Клонируем $Url"
    & git clone --depth 1 $Url $Destination
    if ($LASTEXITCODE -ne 0) {
        throw "Не удалось клонировать $Url"
    }
}

function Install-Requirements {
    param(
        [string]$Path,
        [string]$Name,
        [double]$EstimatedGB,
        [string]$Python
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-WarningMessage "Файл требований не найден: $Path"
        return
    }
    Confirm-LargeInstall -Name $Name -EstimatedGB $EstimatedGB
    Write-Host "Устанавливаем зависимости: $Name"
    & uv pip install --python $Python -r $Path
    if ($LASTEXITCODE -ne 0) {
        throw "uv pip install завершился с кодом $LASTEXITCODE для $Name"
    }
}

function Select-InstallRoot {
    param([string]$RequestedRoot)
    if ($RequestedRoot) {
        $path = $RequestedRoot
        if (-not ([System.IO.Path]::IsPathRooted($path))) {
            $currentPath = (Get-Location).Path
            $path = Join-Path $currentPath $path
        }
        return [System.IO.Path]::GetFullPath($path)
    }

    $drives = @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Where-Object { $null -ne $_.FreeSpace -and $_.FreeSpace -gt 0 })
    if ($drives.Count -eq 0) {
        throw "Не найдены фиксированные диски с свободным местом."
    }
    $systemDrive = $drives | Where-Object { $_.DeviceID -eq $env:SystemDrive } | Select-Object -First 1
    if ($systemDrive -and $systemDrive.FreeSpace -ge $minFreeBytes) {
        $selected = $systemDrive
    } else {
        $selected = $drives | Sort-Object FreeSpace -Descending | Select-Object -First 1
    }
    if ($selected.FreeSpace -lt $minFreeBytes) {
        Write-WarningMessage "На выбранном диске меньше 80 ГБ свободного места: $($selected.DeviceID)."
        $answer = Read-Host "Продолжить с этим диском? [y/N]"
        if ($answer -notmatch '^[Yy]$') {
            throw "Выбор диска отменён."
        }
    }
    return "$($selected.DeviceID)\ai-image-studio"
}

function Get-GpuInfo {
    if (-not (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) {
        throw "nvidia-smi не найден. Установите драйвер NVIDIA и перезапустите PowerShell."
    }
    $lines = @(& nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader)
    if ($LASTEXITCODE -ne 0 -or $lines.Count -eq 0) {
        throw "nvidia-smi не смог прочитать GPU."
    }
    if ($lines.Count -gt 1) {
        Write-WarningMessage "Найдено несколько GPU; используется первая строка."
    }
    $parts = $lines[0] -split ","
    if ($parts.Count -lt 3) {
        throw "Не удалось разобрать ответ nvidia-smi."
    }
    $driverText = $parts[2].Trim()
    $driverParts = $driverText -split "\."
    if ($driverParts.Count -lt 2) {
        throw "Не удалось определить версию драйвера: $driverText"
    }
    return [pscustomobject]@{
        Name = $parts[0].Trim()
        Memory = $parts[1].Trim()
        Driver = $driverText
        DriverMajor = [int]($driverParts[0])
    }
}

if ($env:OS -ne "Windows_NT") {
    throw "Этот скрипт предназначен для Windows. Запустите его на целевом Windows-ПК."
}

Write-Header "Диагностика Windows"
$osInfo = Get-CimInstance Win32_OperatingSystem
$cpuInfo = Get-CimInstance Win32_Processor | Select-Object -First 1
Write-Host "ОС: $($osInfo.Caption)"
Write-Host "CPU: $($cpuInfo.Name)"
Write-Host "Architecture: $env:PROCESSOR_ARCHITECTURE"
$memoryInfo = Get-CimInstance Win32_ComputerSystem
$ramGB = [math]::Round($memoryInfo.TotalPhysicalMemory / 1073741824, 1)
Write-Host "RAM: $ramGB GB"
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    $freeGB = [math]::Round($_.FreeSpace / 1073741824, 1)
    $sizeGB = [math]::Round($_.Size / 1073741824, 1)
    Write-Host "Disk $($_.DeviceID): $freeGB GB free / $sizeGB GB total"
}
$gpu = Get-GpuInfo
Write-Host "GPU: $($gpu.Name), память: $($gpu.Memory), драйвер: $($gpu.Driver)"
if ($gpu.Name -notmatch "4060\s*Ti") {
    Write-WarningMessage "Ожидалась RTX 4060 Ti; обнаружен другой GPU. Проверьте конфигурацию."
}

if ($CudaIndex -and $CudaIndex -notmatch '^(cu130|cu128|cu126)$') {
    throw "CudaIndex должен быть cu130, cu128 или cu126."
}
if (-not $CudaIndex) {
    if ($gpu.DriverMajor -ge 580) {
        $CudaIndex = "cu130"
    } elseif ($gpu.DriverMajor -ge 570) {
        $CudaIndex = "cu128"
    } elseif ($gpu.DriverMajor -ge 525) {
        $CudaIndex = "cu126"
    } else {
        throw "Драйвер слишком стар для cu126/cu128/cu130. Обновите драйвер NVIDIA."
    }
}
$requiredDriverMajor = 0
if ($CudaIndex -eq "cu130") { $requiredDriverMajor = 580 }
if ($CudaIndex -eq "cu128") { $requiredDriverMajor = 570 }
if ($CudaIndex -eq "cu126") { $requiredDriverMajor = 525 }
if ($gpu.DriverMajor -lt $requiredDriverMajor) {
    throw "Для $CudaIndex нужен драйвер ветки R$requiredDriverMajor или новее; текущий: $($gpu.Driver)."
}
Write-Host "Выбран PyTorch index: $CudaIndex"

Write-Header "Базовые утилиты"
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget не найден. Установите или обновите Windows App Installer из Microsoft Store."
}
if (-not (Get-Command tar -ErrorAction SilentlyContinue)) {
    Write-WarningMessage "tar не найден; для клонирования он не нужен, но проверьте систему."
}

$python313Ready = $false
if (Get-Command py -ErrorAction SilentlyContinue) {
    & py -3.13 --version >$null 2>&1
    $python313Ready = ($LASTEXITCODE -eq 0)
}
if (-not $python313Ready) {
    Install-WingetPackage -Id "Python.Python.3.13" -Name "Python 3.13" -CommandName ""
}
$toolPackages = @(
    @{ Id = "Git.Git"; Name = "Git"; Command = "git" },
    @{ Id = "astral-sh.uv"; Name = "uv"; Command = "uv" },
    @{ Id = "Gyan.FFmpeg"; Name = "FFmpeg"; Command = "ffmpeg" },
    @{ Id = "7zip.7zip"; Name = "7-Zip"; Command = "7z" }
)
foreach ($tool in $toolPackages) {
    Install-WingetPackage -Id $tool.Id -Name $tool.Name -CommandName $tool.Command
}
Refresh-Path
foreach ($commandName in @("git", "uv", "ffmpeg", "7z", "py")) {
    if (-not (Get-Command $commandName -ErrorAction SilentlyContinue)) {
        throw "Команда $commandName всё ещё недоступна. Закройте и откройте PowerShell заново, затем повторите запуск."
    }
}
& py -3.13 --version
if ($LASTEXITCODE -ne 0) {
    throw "Python 3.13 не доступен через py launcher."
}

$installRoot = Select-InstallRoot -RequestedRoot $Root
if ($installRoot -match '\s' -or $installRoot -match '[А-Яа-яЁё]') {
    throw "Путь установки должен быть без пробелов и кириллицы: $installRoot"
}
New-Item -ItemType Directory -Path $installRoot -Force | Out-Null
Write-Host "Каталог установки: $installRoot"

$venvDir = Join-Path $installRoot ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"
if (-not (Test-Path -LiteralPath $venvPython)) {
    Write-Header "Создание виртуального окружения"
    & uv venv --python 3.13 $venvDir
    if ($LASTEXITCODE -ne 0) {
        throw "uv не смог создать .venv с Python 3.13."
    }
}

$comfyDir = Join-Path $installRoot "ComfyUI"
Write-Header "ComfyUI и PyTorch"
Clone-Repository -Url "https://github.com/Comfy-Org/ComfyUI.git" -Destination $comfyDir

$torchReady = $false
& $venvPython -c "import torch; assert torch.cuda.is_available()" >$null 2>&1
if ($LASTEXITCODE -eq 0) {
    $torchReady = $true
}
if (-not $torchReady) {
    Confirm-LargeInstall -Name "PyTorch CUDA ($CudaIndex)" -EstimatedGB 4
    & uv pip install --python $venvPython torch torchvision torchaudio --index-url "https://download.pytorch.org/whl/$CudaIndex"
    if ($LASTEXITCODE -ne 0) {
        throw "Не удалось установить PyTorch с индексом $CudaIndex. Проверьте драйвер и доступность wheels."
    }
}

Install-Requirements -Path (Join-Path $comfyDir "requirements.txt") -Name "ComfyUI requirements" -EstimatedGB 2 -Python $venvPython
Install-Requirements -Path (Join-Path $comfyDir "manager_requirements.txt") -Name "ComfyUI Manager requirements" -EstimatedGB 0.5 -Python $venvPython

$customNodesDir = Join-Path $comfyDir "custom_nodes"
New-Item -ItemType Directory -Path $customNodesDir -Force | Out-Null
$customNodes = @(
    @{ Name = "ComfyUI-GGUF"; Url = "https://github.com/city96/ComfyUI-GGUF.git"; Requirements = "requirements.txt"; Size = 0.5 },
    @{ Name = "ComfyUI-Impact-Pack"; Url = "https://github.com/ltdrdata/ComfyUI-Impact-Pack.git"; Requirements = "requirements.txt"; Size = 0.5 },
    @{ Name = "comfyui-danbooru-autocomplete"; Url = "https://github.com/Schabe-Antimonfeld/comfyui-danbooru-autocomplete.git"; Requirements = "requirements.txt"; Size = 0.2 }
)
foreach ($node in $customNodes) {
    $destination = Join-Path $customNodesDir $node.Name
    Clone-Repository -Url $node.Url -Destination $destination
    Install-Requirements -Path (Join-Path $destination $node.Requirements) -Name $node.Name -EstimatedGB $node.Size -Python $venvPython
}

Write-Header "Hugging Face CLI"
& uv pip install --python $venvPython huggingface_hub
if ($LASTEXITCODE -ne 0) {
    throw "Не удалось установить huggingface_hub."
}
if ($IncludeComfyCli) {
    & uv pip install --python $venvPython comfy-cli
    if ($LASTEXITCODE -ne 0) {
        throw "Не удалось установить comfy-cli."
    }
}

Write-Header "Проверка CUDA PyTorch"
& $venvPython -c "import torch; assert torch.cuda.is_available(), 'CUDA is not available'; print('torch:', torch.__version__); print('CUDA:', torch.version.cuda); print('GPU:', torch.cuda.get_device_name(0))"
if ($LASTEXITCODE -ne 0) {
    Confirm-LargeInstall -Name "Переустановка PyTorch CUDA" -EstimatedGB 4
    & uv pip install --python $venvPython --reinstall torch torchvision torchaudio --index-url "https://download.pytorch.org/whl/$CudaIndex"
    if ($LASTEXITCODE -ne 0) {
        throw "Переустановка PyTorch CUDA не удалась."
    }
    & $venvPython -c "import torch; assert torch.cuda.is_available(); print(torch.__version__, torch.version.cuda, torch.cuda.get_device_name(0))"
    if ($LASTEXITCODE -ne 0) {
        throw "PyTorch всё ещё не видит CUDA GPU."
    }
}

Write-Header "Структура моделей"
$modelDirectories = @("checkpoints", "diffusion_models", "loras", "vae", "text_encoders", "embeddings", "upscale_models", "controlnet")
foreach ($directory in $modelDirectories) {
    New-Item -ItemType Directory -Path (Join-Path (Join-Path $comfyDir "models") $directory) -Force | Out-Null
}

Write-Header "Сохранение launcher и отчёта"
$templates = @("start_comfyui.bat", "test-comfyui.ps1", "report.py")
foreach ($name in $templates) {
    $source = Join-Path $SourceDir $name
    $target = Join-Path $installRoot $name
    if ((Test-Path -LiteralPath $source) -and $source -ne $target) {
        if (Test-Path -LiteralPath $target) {
            Write-WarningMessage "Файл уже существует и не был перезаписан: $target"
        } else {
            Copy-Item -LiteralPath $source -Destination $target
        }
    }
}
$reportScript = Join-Path $SourceDir "report.py"
if (Test-Path -LiteralPath $reportScript) {
    & $venvPython $reportScript $comfyDir | Tee-Object -FilePath (Join-Path $installRoot "setup-report.txt")
}

if ($Test) {
    Write-Header "Тестовый запуск на 127.0.0.1:8188"
    & (Join-Path $SourceDir "test-comfyui.ps1") -Root $installRoot
}

Write-Host ""
Write-Host "Настройка завершена. Модели и LoRA не скачивались." -ForegroundColor Green
Write-Host "Launcher: $installRoot\start_comfyui.bat"
Write-Host "Тест: powershell.exe -File $installRoot\test-comfyui.ps1"
Write-Host "Отчёт: $installRoot\setup-report.txt"
