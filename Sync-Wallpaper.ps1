# Roda como SYSTEM (invisivel). Baixa a imagem do endereco em url.txt quando ela mudar.
$dir   = 'C:\WPR'
$local = Join-Path $dir 'wallpaper.png'
$state = Join-Path $dir 'state.txt'
$log   = Join-Path $dir 'sync.log'
$tmp   = Join-Path $dir 'download.tmp'
$new   = Join-Path $dir 'wallpaper.new.png'

function Write-Log($m) {
    try {
        if ((Test-Path $log) -and ((Get-Item $log).Length -gt 200KB)) { Remove-Item $log -Force }
        Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m)
    } catch {}
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $url = (Get-Content (Join-Path $dir 'url.txt') -Raw).Trim()
    if ($url -notmatch '^https://\S+$') { Write-Log 'url.txt invalido (precisa comecar com https://)'; exit 0 }

    # 1. Pergunta ao site se o arquivo mudou (sem baixar)
    try {
        $h = Invoke-WebRequest -Uri $url -Method Head -UseBasicParsing -TimeoutSec 30
    } catch {
        Write-Log "Sem acesso ao site (mantendo imagem atual): $($_.Exception.Message)"; exit 0
    }
    $sig = '{0}|{1}|{2}' -f $h.Headers['ETag'], $h.Headers['Last-Modified'], $h.Headers['Content-Length']
    $old = if (Test-Path $state) { (Get-Content $state -Raw).Trim() } else { '' }
    if ($sig -ne '||' -and $sig -eq $old -and (Test-Path $local)) { exit 0 }

    # 2. Baixa e confere se e mesmo uma imagem
    Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -TimeoutSec 180
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($tmp)
    try {
        if ($img.Width -lt 800 -or $img.Height -lt 450) { throw "imagem pequena demais ($($img.Width)x$($img.Height))" }
        $img.Save($new, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $img.Dispose() }

    # 3. Troca a imagem somente se ficou diferente
    $hn = (Get-FileHash -LiteralPath $new -Algorithm SHA256).Hash
    $hl = if (Test-Path $local) { (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash } else { '' }
    if ($hn -ne $hl) {
        Move-Item -LiteralPath $new -Destination $local -Force
        Write-Log 'Imagem nova baixada'
        try { Start-ScheduledTask -TaskName 'Wallpaper Padrao' } catch {}
    } else {
        Write-Log 'Imagem conferida: igual a atual'
    }
    Set-Content -Path $state -Value $sig -Encoding ASCII
}
catch {
    Write-Log "ERRO: $($_.Exception.Message)"
}
finally {
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    Remove-Item $new -Force -ErrorAction SilentlyContinue
}
exit 0
