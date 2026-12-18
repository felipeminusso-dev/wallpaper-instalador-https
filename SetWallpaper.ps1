# Roda no contexto do usuario (sem admin), no logon e ao desbloquear.
# So aplica quando a imagem mudou desde a ultima vez. Nao mexe no Explorer nem nas unidades de rede.
$img = 'C:\WPR\wallpaper.png'
$logDir = Join-Path $env:LOCALAPPDATA 'WPR'
$log = Join-Path $logDir 'log.txt'

function Write-Log($msg) {
    try {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        if ((Test-Path $log) -and ((Get-Item $log).Length -gt 100KB)) { Remove-Item $log -Force }
        Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg)
    } catch {}
}

if (-not (Test-Path -LiteralPath $img)) { Write-Log "ERRO: imagem nao encontrada em $img"; exit 1 }

$hash = (Get-FileHash -LiteralPath $img -Algorithm SHA256).Hash
$key  = 'HKCU:\Software\WPR'
$last = (Get-ItemProperty -Path $key -Name LastHash -ErrorAction SilentlyContinue).LastHash
if ($hash -eq $last) { exit 0 }

$ok = $true
try {
    Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name Wallpaper      -Value $img
    Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '10'
    Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name TileWallpaper  -Value '0'
    Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public class WprNative {
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
'@
    [void][WprNative]::SystemParametersInfo(20, 0, $img, 3)
    Write-Log 'Wallpaper aplicado'
} catch {
    $ok = $false
    Write-Log "ERRO wallpaper: $($_.Exception.Message)"
}

try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    $asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' })[0]
    [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
    [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime] | Out-Null
    $t1 = $asTaskGeneric.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($img)))
    if (-not $t1.Wait(15000)) { throw 'tempo esgotado ao abrir a imagem' }
    $t2 = $asTaskAction.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($t1.Result)))
    if (-not $t2.Wait(15000)) { throw 'tempo esgotado ao definir a tela de bloqueio' }
    Write-Log 'Tela de bloqueio (WinRT) aplicada'
} catch {
    Write-Log "Aviso tela de bloqueio (WinRT): $($_.Exception.Message)"
}

if ($ok) {
    try { New-Item -Path $key -Force | Out-Null; Set-ItemProperty -Path $key -Name LastHash -Value $hash } catch {}
}
exit 0
