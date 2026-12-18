@echo off
setlocal EnableExtensions

if "%~1"=="" goto usage
if not "%~2"=="" goto usage

set "VCVARS_BAT=%~1"
for %%I in ("%VCVARS_BAT%") do set "VCVARS_FULL=%%~fI"
if /I not "%VCVARS_BAT%"=="%VCVARS_FULL%" goto invalid_vcvars_path
if not exist "%VCVARS_BAT%" goto vcvars_not_found

echo Initializing Visual Studio environment...
call "%VCVARS_BAT%"
if errorlevel 1 goto vcvars_failed

pushd "%~dp0CPP\7zip"
if errorlevel 1 goto build_directory_failed

echo Cleaning previous build outputs...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; Get-ChildItem -Recurse -File -Filter makefile | ForEach-Object { foreach ($name in 'x64', '_o') { $dir = Join-Path $_.DirectoryName $name; if (Test-Path -LiteralPath $dir -PathType Container) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Stop } } }"
if errorlevel 1 goto clean_failed

echo Building CPP/7zip...
nmake.exe CPU=AMD64 NEW_COMPILER=1 MY_STATIC_LINK=1
if errorlevel 1 goto build_failed

popd

echo Packaging installer...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0.vscode\package-installer.ps1"
if errorlevel 1 goto package_failed

echo Build and packaging completed successfully.
exit /b 0

:usage
echo Usage: %~nx0 "absolute-path-to-vcvars64.bat"
echo Example: %~nx0 "D:\ProgramFiles\VisualStudio\Product\VC\Auxiliary\Build\vcvars64.bat"
exit /b 2

:invalid_vcvars_path
echo Error: vcvars64.bat path must be an absolute path.
exit /b 2

:vcvars_not_found
echo Error: vcvars64.bat was not found: "%VCVARS_BAT%"
exit /b 2

:vcvars_failed
set "EXIT_CODE=%ERRORLEVEL%"
echo Error: failed to initialize the Visual Studio environment.
exit /b %EXIT_CODE%

:build_directory_failed
set "EXIT_CODE=%ERRORLEVEL%"
echo Error: could not enter the CPP\7zip build directory.
exit /b %EXIT_CODE%

:clean_failed
set "EXIT_CODE=%ERRORLEVEL%"
popd
echo Error: cleaning build outputs failed.
exit /b %EXIT_CODE%

:build_failed
set "EXIT_CODE=%ERRORLEVEL%"
popd
echo Error: nmake build failed.
exit /b %EXIT_CODE%

:package_failed
set "EXIT_CODE=%ERRORLEVEL%"
echo Error: installer packaging failed.
exit /b %EXIT_CODE%
