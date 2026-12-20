@echo off
setlocal
chcp 65001 >nul
set "PYTHONUTF8=1"
pushd "%~dp0" || exit /b 1

for %%P in (".venv-paiement\Scripts\python.exe" ".venv\Scripts\python.exe") do (
    if exist "%%~fP" (
        "%%~fP" -c "import ssl, fastapi, uvicorn, cryptography" >nul 2>&1
        if not errorlevel 1 (
            set "PAYMENT_PYTHON=%%~fP"
            goto launch
        )
    )
)

py -3 -c "import ssl, fastapi, uvicorn, cryptography" >nul 2>&1
if errorlevel 1 goto missing
py -3 -m backend.payment %*
goto done

:launch
"%PAYMENT_PYTHON%" -m backend.payment %*

:done
set "PAYMENT_RESULT=%ERRORLEVEL%"
popd
exit /b %PAYMENT_RESULT%

:missing
echo Un Python avec les dependances du projet est requis.
echo py -3 -m venv .venv-paiement
echo .venv-paiement\Scripts\python.exe -m pip install -r backend\requirements.txt
popd
exit /b 1
