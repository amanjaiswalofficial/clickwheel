@echo off
setlocal
cd /d "%~dp0"
set DOTNET_CLI_TELEMETRY_OPTOUT=1
set DOTNET_GENERATE_ASPNET_CERTIFICATE=false
set DOTNET_NOLOGO=1
set DOTNET_CLI_HOME=%CD%\.build\dotnet-home
set NUGET_PACKAGES=%CD%\.build\packages
where dotnet >nul 2>nul
if errorlevel 1 goto missing
dotnet --list-sdks | findstr /b "10." >nul
if errorlevel 1 goto missing
dotnet run --project Windows\Clickwheel.csproj --configuration Release --no-launch-profile
if errorlevel 1 (
  echo Clickwheel could not start. Check your internet connection for the first build and close any other Clickwheel window using port 18765.
  pause
)
exit /b
:missing
echo Install the .NET 10 SDK for Windows at https://dotnet.microsoft.com/download/dotnet/10.0
echo Then reopen this launcher.
pause
exit /b 1
