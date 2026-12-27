# ComfyUI для Windows

Это подготовленный скрипт для реального Windows-ПК. Он **не запускался в песочнице** и не устанавливал ничего на целевом компьютере.

Область настройки — инфраструктура ComfyUI для обычных аниме- и иллюстрационных изображений. Подбор, скачивание и команды для 18+/NSFW-моделей и LoRA не включены. Модели и LoRA скрипт также не скачивает.

## Файлы

- `setup-comfyui.ps1` — диагностика, установка инструментов, `.venv`, ComfyUI, PyTorch, Manager и custom nodes.
- `start_comfyui.bat` — launcher для запуска после настройки.
- `test-comfyui.ps1` — тестовый запуск на `127.0.0.1:8188`, проверка HTTP и логов, затем остановка процесса.
- `report.py` — версии Python, PyTorch/CUDA, GPU и список custom nodes.

## Запуск установщика

Поместите папку `ai-image-studio` в короткий ASCII-путь без пробелов, например `C:\ai-image-studio`, откройте PowerShell и выполните:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-comfyui.ps1
```

Если папка находится в другом каталоге репозитория, укажите путь к скрипту:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ai-image-studio\setup-comfyui.ps1
```

По умолчанию скрипт выбирает системный диск, если на нём не менее 80 ГБ свободного места, иначе диск с максимальным свободным местом, и создаёт `ai-image-studio` в его корне. Можно задать путь явно:

```powershell
.\setup-comfyui.ps1 -Root "D:\ai-image-studio"
```

Путь не должен содержать пробелов или кириллицы. При установке через winget Windows может запросить права администратора. После установки системных программ при необходимости закройте и откройте PowerShell заново.

## Подтверждение крупных загрузок

Скрипт спрашивает подтверждение перед PyTorch CUDA (оценка около 4 ГБ) и перед зависимостями ComfyUI (оценка около 2 ГБ). Оценки приблизительные; фактический размер зависит от драйвера, Python и кэша. Малые утилиты и requirements узлов устанавливаются без отдельного подтверждения. Отменить шаг можно ответом `N` — установщик остановится.

## Драйвер и CUDA

При автоматическом выборе:

- R580+ → `cu130`;
- R570+ → `cu128`;
- R525+ → `cu126`;
- более старый драйвер → установка останавливается с сообщением об обновлении.

Можно явно указать совместимый индекс:

```powershell
.\setup-comfyui.ps1 -CudaIndex cu128
```

Если wheels для выбранного индекса недоступны для вашей версии Python, установщик сообщит об ошибке; не меняйте индекс без проверки совместимости драйвера и PyTorch.

## Что устанавливает скрипт

1. Git, Python 3.13, uv, FFmpeg и 7-Zip через winget при отсутствии команд.
2. `.venv` с Python 3.13 через `uv venv`.
3. Официальный `Comfy-Org/ComfyUI` в подкаталог `ComfyUI`.
4. PyTorch, torchvision и torchaudio с выбранным CUDA-индексом.
5. `requirements.txt` и встроенный `manager_requirements.txt` ComfyUI; отдельный устаревший ComfyUI-Manager не клонируется.
6. `city96/ComfyUI-GGUF`, `ltdrdata/ComfyUI-Impact-Pack` и Danbooru-only `Schabe-Antimonfeld/comfyui-danbooru-autocomplete` в `custom_nodes`, с установкой их `requirements.txt`.
7. `huggingface_hub`; `comfy-cli` устанавливается только при флаге `-IncludeComfyCli`.
8. Папки `checkpoints`, `diffusion_models`, `loras`, `vae`, `text_encoders`, `embeddings`, `upscale_models` и `controlnet`.

Danbooru autocomplete может использовать онлайн-запросы к Danbooru с локальным fallback; это не скачивание моделей.

## Проверка и запуск

Тест можно выполнить во время установки:

```powershell
.\setup-comfyui.ps1 -Test
```

Или отдельно после настройки:

```powershell
powershell.exe -File .\test-comfyui.ps1 -Root "C:\ai-image-studio"
```

Тест проверяет CUDA, занимает только `127.0.0.1:8188`, ждёт HTTP-ответ, ищет ошибки импорта в логах и останавливает процесс. Логи сохраняются как `comfyui-test.stdout.log` и `comfyui-test.stderr.log`.

После успешной настройки запустите:

```bat
C:\ai-image-studio\start_comfyui.bat
```

И откройте `http://127.0.0.1:8188`.

В актуальном ComfyUI `--normalvram` уже не нужен, поскольку нормальный VRAM-режим является поведением по умолчанию; старая команда сохранена в launcher как комментарий. При OOM в launcher есть запасной `--lowvram`. Для Ada 8.9 с новым PyTorch FP8 обычно определяется автоматически; если в логах появляется ручной каст, можно добавить `--supports-fp8-compute`.

Итоговые версии и список узлов записываются в `setup-report.txt` в корне установки. Следующий шаг — вручную выбрать модели с понятной лицензией для обычных иллюстраций и разместить их в соответствующих папках `ComfyUI/models`; скрипт этого не делает.
