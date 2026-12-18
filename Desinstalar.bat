@echo off
title Desinstalador de Wallpaper - Mami
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Pedindo permissao de administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
schtasks /delete /tn "Wallpaper Padrao" /f >nul 2>&1
schtasks /delete /tn "Wallpaper Sync" /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP" /v LockScreenImagePath /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP" /v LockScreenImageUrl /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP" /v LockScreenImageStatus /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization" /v LockScreenImage /f >nul 2>&1
rmdir /s /q "C:\WPR" >nul 2>&1
rmdir /s /q "C:\ProgramData\WPR" >nul 2>&1
echo.
echo Removido: tarefas agendadas, configuracao da tela de bloqueio e pasta C:\WPR.
echo O wallpaper atual de cada usuario continua ate ele trocar em Configuracoes ^> Personalizacao.
echo.
pause
