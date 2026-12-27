# Локальный генератор приложений для Windows

Этот репозиторий содержит простой генератор, который создаёт локальное веб-приложение без ручной настройки проекта.

По умолчанию генератор:

1. Проверяет, установлены ли Node.js и npm.
2. Если их нет, устанавливает **Node.js LTS** через `winget` (обычно уже есть в Windows 10/11).
3. Скачивает официальный `create-vite` через npm.
4. Создаёт React-приложение в папке `generated\my-app`.
5. Устанавливает все зависимости приложения.

Никакие файлы существующего приложения не перезаписываются: если папка с таким именем уже есть, генератор остановится.

## Запуск

Откройте Command Prompt или PowerShell в этой папке и выполните:

```bat
generate-app.bat
```

Для первого запуска нужен интернет. Если Windows попросит разрешение на установку Node.js через winget, подтвердите его. Скрипт сам принимает соглашения пакетного менеджера.

Можно также запустить PowerShell-скрипт напрямую:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\generate-app.ps1
```

## Другие настройки

Пример: создать TypeScript React-приложение с другим именем:

```bat
generate-app.bat -AppName "my-shop" -Template react-ts
```

Создать приложение в другой папке и сразу запустить локальный сервер:

```bat
generate-app.bat -AppName "my-app" -TargetRoot "C:\Projects" -Run
```

Параметры:

- `-AppName` — имя проекта; по умолчанию `my-app`.
- `-Template` — шаблон create-vite; по умолчанию `react`.
- `-TargetRoot` — родительская папка; по умолчанию `generated` внутри этого репозитория.
- `-Run` — после установки сразу запустить `npm run dev`.

Доступны, например, шаблоны `react`, `react-ts`, `vue`, `vue-ts`, `svelte`, `svelte-ts`, `vanilla` и `vanilla-ts`. Полный список можно посмотреть в [документации create-vite](https://github.com/vitejs/vite/blob/main/packages/create-vite/README.md).

## Запуск созданного приложения позже

```bat
cd generated\my-app
npm run dev
```

После этого откроется локальный адрес в браузере. Для production-сборки выполните:

```bat
npm run build
```

## Если winget не найден

Обычно winget поставляется с **Windows App Installer**. Установите или обновите его из Microsoft Store, затем повторите запуск. Если winget недоступен по политике компьютера, установите Node.js LTS вручную — после этого генератор продолжит работу через npm.

## ComfyUI для локальной генерации изображений

Инструкция и Windows-скрипт для ComfyUI находятся в [ai-image-studio/README.md](ai-image-studio/README.md). Модели и LoRA установщик не скачивает.
