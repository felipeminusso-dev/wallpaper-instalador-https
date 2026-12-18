$ErrorActionPreference = 'Stop'
$src   = $PSScriptRoot
$dest  = 'C:\WPR'
$taskU = 'Wallpaper Padrao'
$taskS = 'Wallpaper Sync'

try {
    foreach ($f in 'wallpaper.png','SetWallpaper.ps1','Sync-Wallpaper.ps1','url.txt') {
        if (-not (Test-Path -LiteralPath (Join-Path $src $f))) { throw "Arquivo nao encontrado na pasta do instalador: $f" }
    }
    $url = (Get-Content (Join-Path $src 'url.txt') -Raw).Trim()
    if ($url -notmatch '^https://\S+$') { throw "Edite o arquivo url.txt e cole o endereco da imagem (comecando com https://) antes de instalar." }

    # --- 1. Pasta C:\WPR: so administradores gravam; usuarios apenas leem ---
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    icacls $dest /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
    Copy-Item (Join-Path $src 'wallpaper.png')       (Join-Path $dest 'wallpaper.png')       -Force
    Copy-Item (Join-Path $src 'SetWallpaper.ps1')    (Join-Path $dest 'SetWallpaper.ps1')    -Force
    Copy-Item (Join-Path $src 'Sync-Wallpaper.ps1')  (Join-Path $dest 'Sync-Wallpaper.ps1')  -Force
    Set-Content -Path (Join-Path $dest 'url.txt') -Value $url -Encoding ASCII
    Remove-Item (Join-Path $dest 'state.txt') -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $dest 'wallpaper_srv.jpg') -Force -ErrorAction SilentlyContinue
    # Limpeza de versoes anteriores (senha em arquivo, se existir)
    Remove-Item 'C:\ProgramData\WPR' -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host '[OK] Arquivos copiados para C:\WPR'

    # --- 2. Tela de bloqueio (uma vez, para todos os usuarios) ---
    $img = "$dest\wallpaper.png"
    $csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
    New-Item -Path $csp -Force | Out-Null
    New-ItemProperty -Path $csp -Name LockScreenImagePath   -Value $img -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $csp -Name LockScreenImageUrl    -Value $img -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $csp -Name LockScreenImageStatus -Value 1    -PropertyType DWord  -Force | Out-Null
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'
    New-Item -Path $pol -Force | Out-Null
    New-ItemProperty -Path $pol -Name LockScreenImage -Value $img -PropertyType String -Force | Out-Null
    Write-Host '[OK] Tela de bloqueio configurada'

    # --- 3. Tarefa SYSTEM: baixa a imagem ao ligar, no logon e a cada 30 min ---
    Unregister-ScheduledTask -TaskName $taskS -Confirm:$false -ErrorAction SilentlyContinue
    $aS = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\WPR\Sync-Wallpaper.ps1"'
    $tS = @((New-ScheduledTaskTrigger -AtStartup), (New-ScheduledTaskTrigger -AtLogOn),
            (New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 3650)))
    $pS = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $sS = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    Register-ScheduledTask -TaskName $taskS -Action $aS -Trigger $tS -Principal $pS -Settings $sS | Out-Null
    Write-Host "[OK] Tarefa '$taskS' criada"

    # --- 4. Tarefa do usuario: aplica no logon e ao desbloquear ---
    Unregister-ScheduledTask -TaskName $taskU -Confirm:$false -ErrorAction SilentlyContinue
    $aU = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\WPR\SetWallpaper.ps1"'
    $logon = New-ScheduledTaskTrigger -AtLogOn
    $pU = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545' -RunLevel Limited
    $sU = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    try {
        $cls = Get-CimClass -Namespace Root/Microsoft/Windows/TaskScheduler -ClassName MSFT_TaskSessionStateChangeTrigger
        $unlock = New-CimInstance -CimClass $cls -ClientOnly -Property @{ StateChange = 8; Enabled = $true }
        Register-ScheduledTask -TaskName $taskU -Action $aU -Trigger @($logon, $unlock) -Principal $pU -Settings $sU | Out-Null
        Write-Host "[OK] Tarefa '$taskU' criada (logon + desbloqueio)"
    } catch {
        Unregister-ScheduledTask -TaskName $taskU -Confirm:$false -ErrorAction SilentlyContinue
        Register-ScheduledTask -TaskName $taskU -Action $aU -Trigger $logon -Principal $pU -Settings $sU | Out-Null
        Write-Host "[OK] Tarefa '$taskU' criada (somente logon)"
    }

    # --- 5. Teste imediato do download ---
    Write-Host ''
    Write-Host 'Testando o download da imagem...'
    Start-ScheduledTask -TaskName $taskS
    $log = Join-Path $dest 'sync.log'
    for ($i = 0; $i -lt 20; $i++) { Start-Sleep -Seconds 2; if ((Get-ScheduledTask -TaskName $taskS).State -ne 'Running') { break } }
    if (Test-Path $log) { Get-Content $log -Tail 3 } else { Write-Host '(sem registro ainda)' }
    Write-Host ''
    Write-Host 'Pronto. Faca logoff e entre de novo para aplicar.'
}
catch {
    Write-Host "[ERRO] $($_.Exception.Message)"
    exit 1
}
