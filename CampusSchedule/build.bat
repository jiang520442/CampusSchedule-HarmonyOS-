@echo off
REM ============================================================
REM  HarmonyOS build entry for CampusSchedule
REM  Toolchain and SDK MUST stay on an ASCII-only path.
REM  Verified toolchain: DevEco Studio 26.0.1.290 (installed at F:\DevEco Studio)
REM    - HarmonyOS SDK 26.0.1 Beta1 (26.0.1.120, API 26 Beta1)
REM    - hvigor 6.26.21 / ohpm 26.0.1.220 / JBR 25
REM  The same SDK is shared with the IDE, so IDE build and CLI build
REM  always resolve to identical toolchain versions.
REM ============================================================
setlocal

set "DS=F:\DevEco Studio"
set "JAVA_HOME=%DS%\jbr"
set "DEVECO_SDK_HOME=%DS%\sdk"
set "DEVECO_NODE_HOME=%DS%\tools\node"
set "PATH=%DS%\tools\ohpm\bin;%DS%\tools\node;%PATH%"

if not exist "%DS%\sdk" (
    echo [ERROR] SDK not found at %DS%\sdk
    exit /b 1
)

if "%~1"=="" (
    echo Usage:
    echo   build.bat clean            -- clean outputs
    echo   build.bat hap              -- build unsigned HAP
    echo   build.bat install          -- build HAP then install to device
    echo   build.bat any hvigor args  -- passed through directly
    exit /b 0
)

if /i "%~1"=="hap" (
    call "%DS%\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default -p module=entry@default --no-daemon
    exit /b %ERRORLEVEL%
)

if /i "%~1"=="install" (
    call "%DS%\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default -p module=entry@default --no-daemon
    if errorlevel 1 exit /b 1
    "%DS%\sdk\default\openharmony\toolchains\hdc.exe" install -r "%~dp0entry\build\default\outputs\default\entry-default-unsigned.hap"
    exit /b %ERRORLEVEL%
)

call "%DS%\tools\hvigor\bin\hvigorw.bat" %*
exit /b %ERRORLEVEL%
