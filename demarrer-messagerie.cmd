@echo off
setlocal

if not defined CONNECTER_HOTSPOT_IP set "CONNECTER_HOTSPOT_IP=192.168.137.1"
set "peerFound="

echo(
echo === connecter-a-l'aise ===
echo IP du PC sur le point d'acces - %CONNECTER_HOTSPOT_IP%
echo Dans Safari sur le telephone - http://%CONNECTER_HOTSPOT_IP%:8765/
echo Serveur de messagerie - ws://%CONNECTER_HOTSPOT_IP%:8000/ws

for /f "tokens=2,3,4" %%A in ('netstat -an -p TCP') do (
    if "%%A"=="%CONNECTER_HOTSPOT_IP%:8000" call :showPeer %%B %%C
    if "%%A"=="%CONNECTER_HOTSPOT_IP%:8765" call :showPeer %%B %%C
)
if not defined peerFound (
    echo Aucun appareil connecte a l'application pour le moment.
    for /f "tokens=1" %%A in ('arp -a -N %CONNECTER_HOTSPOT_IP% ^| findstr /R /I "^[ ]*[0-9][0-9.]*[ ][ ]*[0-9a-f][02468ace]-"') do echo IP appareil memorise sur le Wi-Fi - %%A
)
echo(

if /I "%~1"=="--infos" exit /b 0
pushd "%~dp0" || exit /b 1
call flutter run -d chrome
set "flutterResult=%ERRORLEVEL%"
popd
exit /b %flutterResult%

:showPeer
if /I not "%~2"=="ESTABLISHED" if /I not "%~2"=="TIME_WAIT" exit /b 0
for /f "tokens=1 delims=:" %%A in ("%~1") do (
    if "%%A"=="%CONNECTER_HOTSPOT_IP%" exit /b 0
    if not defined connecterPeer_%%A (
        echo IP appareil actif ou recent - %%A
        set "connecterPeer_%%A=1"
        set "peerFound=1"
    )
)
exit /b 0
