@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
title AppArbiter - установка

set "HERE=%~dp0"
set "HERE_Q=%HERE:'=''%"
set "SELF=%~f0"
set "SELF_Q=%SELF:'=''%"
set "SETUP=%HERE%AppArbiterSetup.ps1"

if not exist "%SETUP%" (
  echo [ОШИБКА] Рядом с этим файлом нет AppArbiterSetup.ps1.
  echo Распакуйте архив целиком и запустите этот файл из папки с файлами программы.
  echo.
  pause
  exit /b 1
)

where powershell >nul 2>&1
if errorlevel 1 (
  echo [ОШИБКА] PowerShell не найден. Установка невозможна.
  echo.
  pause
  exit /b 1
)

fltmc >nul 2>&1
if errorlevel 1 (
  echo Нужны права администратора. Сейчас появится запрос Windows - нажмите "Да".
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%SELF_Q%' -WorkingDirectory '%HERE_Q%' -Verb RunAs"
  if errorlevel 1 (
    echo.
    echo Запуск отменён. Можно нажать ПКМ по этому файлу и выбрать
    echo "Запуск от имени администратора".
    echo.
    pause
  )
  exit /b
)

pushd "%HERE%"
echo Снимаю отметку "файл из интернета", если она осталась...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath '%HERE_Q%' -Recurse -File | Unblock-File -ErrorAction SilentlyContinue"
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%SETUP%" %*
set "RC=%ERRORLEVEL%"
popd

echo.
if not "%RC%"=="0" echo Установка завершилась с кодом %RC%. Подробности выше.
echo Окно можно закрыть.
pause
exit /b %RC%