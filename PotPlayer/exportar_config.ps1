# exportar_config.ps1 - captura as configuracoes do PotPlayer DESTE PC para o pacote dos alternadores
# Gera PotPlayer_OLGA.reg (ao lado deste script), que o instalar.ps1 aplica no item PotPlayerOLGA.
# Rodar depois de ajustar o PotPlayer do jeito que deve ir para os outros PCs.
# O PotPlayer regrava o registro ao fechar: este script o fecha antes de exportar.
#
# Vai no pacote: Settings (skin, logo, reproducao sem interrupcoes, legendas, tela cheia, decodificadores),
# PanScanList (proporcoes) e MainShortCutList (atalhos).
# Fica de fora: historico (RememberFiles), posicoes de janela, pastas recentes, dialogos, atualizacao,
# e dentro de Settings os valores deste PC (saida de audio, volume, ultima playlist/pagina, datas).
# Arquivo em ASCII puro.

$pasta = Split-Path -Parent $MyInvocation.MyCommand.Path
$saida = Join-Path $pasta 'PotPlayer_OLGA.reg'
$base = 'HKEY_CURRENT_USER\Software\DAUM\PotPlayerMini64'
$chaves = @('Settings', 'PanScanList', 'MainShortCutList')
$fora = @('AudioRen', 'AudioVolume', 'LastConfigPage', 'LastPlayListName', 'LastCheckDays', 'Info1', 'Info6', 'Info7')

$p = Get-Process PotPlayerMini64, PotPlayer64 -ErrorAction SilentlyContinue
if ($p) {
    $p | ForEach-Object { $_.CloseMainWindow() | Out-Null; $_.WaitForExit(8000) | Out-Null }
    Get-Process PotPlayerMini64, PotPlayer64 -ErrorAction SilentlyContinue | Stop-Process -Force
    Write-Host 'PotPlayer fechado para gravar as configuracoes.'
}

$linhas = New-Object System.Collections.Generic.List[string]
$linhas.Add('Windows Registry Editor Version 5.00')
$tmp = Join-Path $env:TEMP 'olga_potplayer_exp.reg'
foreach ($c in $chaves) {
    & reg.exe export "$base\$c" $tmp /y | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "Sem a chave $c (pulada)."; continue }
    $pular = $false
    foreach ($l in [IO.File]::ReadAllLines($tmp, [Text.Encoding]::Unicode)) {
        if ($l -like 'Windows Registry Editor*') { continue }
        # valor de varias linhas (hex com \ no fim): a continuacao segue o destino do inicio
        if ($pular) { $pular = $l.EndsWith('\'); continue }
        $m = [regex]::Match($l, '^"([^"]+)"=')
        if ($m.Success -and $fora -contains $m.Groups[1].Value) { $pular = $l.EndsWith('\'); continue }
        $linhas.Add($l)
    }
}
Remove-Item $tmp -ErrorAction SilentlyContinue
[IO.File]::WriteAllLines($saida, $linhas, [Text.Encoding]::Unicode)
Write-Host "Gerado: $saida ($($linhas.Count) linhas)"
