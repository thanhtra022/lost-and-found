@echo off
setlocal enabledelayedexpansion

rem 1. Tu dong do tim thu muc goc du an (tim noi co chua backend va mobile)
set "PROJECT_ROOT=%~dp0"

if exist "%PROJECT_ROOT%backend" (
    rem Dang o dung thu muc goc
) else if exist "%PROJECT_ROOT%..\backend" (
    rem File run.bat nam trong 1 thu muc con (vi du: run.bat\ hoac scripts\)
    pushd "%PROJECT_ROOT%.."
    set "PROJECT_ROOT=!CD!\"
    popd
) else if exist "%PROJECT_ROOT%..\..\backend" (
    rem File run.bat nam long 2 cap thu muc con
    pushd "%PROJECT_ROOT%..\.."
    set "PROJECT_ROOT=!CD!\"
    popd
)

rem 2. Lay dia chi IP co duoi .36
set "LAN_IP=127.0.0.1"
for /f %%i in ('powershell -NoProfile -Command "(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -like '*.36' }).IPAddress | Select-Object -First 1" 2^>nul') do (
    set "LAN_IP=%%i"
)
if "%LAN_IP%"=="127.0.0.1" (
    for /f %%i in ('powershell -NoProfile -Command "(Get-NetIPAddress -InterfaceAlias 'Wi-Fi' -AddressFamily IPv4).IPAddress | Select-Object -First 1" 2^>nul') do (
        set "LAN_IP=%%i"
    )
)

rem 3. Xac dinh thu muc Backend (ho tro ca backend\backend va backend)
set "BACKEND_DIR=%PROJECT_ROOT%backend"
if exist "%PROJECT_ROOT%backend\backend\app\main.py" (
    set "BACKEND_DIR=%PROJECT_ROOT%backend\backend"
)

rem 4. Xac dinh thu muc Mobile (ho tro ca mobile\mobile va mobile)
set "MOBILE_DIR=%PROJECT_ROOT%mobile"
if exist "%PROJECT_ROOT%mobile\mobile\pubspec.yaml" (
    set "MOBILE_DIR=%PROJECT_ROOT%mobile\mobile"
)

:menu
cls
echo ========================================================
echo  QUAN LY DO THAT LAC - CAO THANG 2026
echo  IP May chu: %LAN_IP%
echo  Project Root: %PROJECT_ROOT%
echo  Backend Dir:  %BACKEND_DIR%
echo  Mobile Dir:   %MOBILE_DIR%
echo ========================================================
echo.
echo 1. Chay Backend (FastAPI :8000)
echo 2. Chay Mobile (Dien thoai Android qua cap USB)
echo 3. Chay Web tren Chrome (flutter run -d chrome)
echo 4. Chay Ca hai: Backend + Web Chrome
echo 5. Chay Ca hai: Backend + Dien thoai USB
echo 0. Thoat
echo.
set "choice="
set /p choice="Nhap lua chon (0-5): "

if "%choice%"=="1" (
    cd /d "%BACKEND_DIR%"
    if exist ".venv\Scripts\alembic.exe" (
        .venv\Scripts\alembic.exe upgrade head
    )
    if exist ".venv\Scripts\uvicorn.exe" (
        .venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
    ) else (
        uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
    )
    goto menu
)

if "%choice%"=="2" (
    adb reverse tcp:8000 tcp:8000 >nul 2>nul
    cd /d "%MOBILE_DIR%"
    flutter run --dart-define=API_BASE_URL=http://%LAN_IP%:8000/api/v1
    goto menu
)

if "%choice%"=="3" (
    cd /d "%MOBILE_DIR%"
    flutter run -d chrome --dart-define=API_BASE_URL=http://%LAN_IP%:8000/api/v1
    goto menu
)

if "%choice%"=="4" (
    start "Backend FastAPI" cmd /k "cd /d "%BACKEND_DIR%" && (if exist .venv\Scripts\alembic.exe .venv\Scripts\alembic.exe upgrade head) && (if exist .venv\Scripts\uvicorn.exe (.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000) else (uvicorn app.main:app --reload --host 0.0.0.0 --port 8000))"
    timeout /t 2 >nul
    start "Flutter Web Chrome" cmd /k "cd /d "%MOBILE_DIR%" && flutter run -d chrome --dart-define=API_BASE_URL=http://%LAN_IP%:8000/api/v1"
    goto menu
)

if "%choice%"=="5" (
    start "Backend FastAPI" cmd /k "cd /d "%BACKEND_DIR%" && (if exist .venv\Scripts\alembic.exe .venv\Scripts\alembic.exe upgrade head) && (if exist .venv\Scripts\uvicorn.exe (.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000) else (uvicorn app.main:app --reload --host 0.0.0.0 --port 8000))"
    adb reverse tcp:8000 tcp:8000 >nul 2>nul
    timeout /t 2 >nul
    start "Flutter Mobile" cmd /k "cd /d "%MOBILE_DIR%" && flutter run --dart-define=API_BASE_URL=http://%LAN_IP%:8000/api/v1"
    goto menu
)

if "%choice%"=="0" exit /b 0
goto menu