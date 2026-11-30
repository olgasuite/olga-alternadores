# baixar_monitorlib.ps1 - baixa as dependencias do Monitor para a pasta MonitorLib
# (no GitHub os .dll/.exe nao vao junto; o instalar.ps1 chama este script se a pasta estiver faltando)
#  - LibreHardwareMonitorLib 0.9.6 (licenca MPL-2.0) - https://github.com/LibreHardwareMonitor/LibreHardwareMonitor
#  - PawnIO 2.2.0 (driver assinado usado pela biblioteca) - https://github.com/namazso/PawnIO.Setup
# Arquivo em ASCII puro.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$pasta = Join-Path $PSScriptRoot 'MonitorLib'
$tmp = Join-Path $env:TEMP ('olga_monitorlib_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $pasta, $tmp | Out-Null
try {
    Write-Host 'Baixando LibreHardwareMonitor 0.9.6...'
    Invoke-WebRequest 'https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/download/v0.9.6/LibreHardwareMonitor.zip' -OutFile "$tmp\lhm.zip" -UseBasicParsing
    Expand-Archive "$tmp\lhm.zip" "$tmp\lhm" -Force
    # so a biblioteca e suas dependencias (sem a interface do LibreHardwareMonitor)
    Get-ChildItem "$tmp\lhm" -Filter *.dll | Where-Object { $_.Name -notmatch '^(Aga\.|OxyPlot|Microsoft\.Win32\.TaskScheduler)' } |
        Copy-Item -Destination $pasta -Force
    Write-Host 'Baixando PawnIO 2.2.0...'
    Invoke-WebRequest 'https://github.com/namazso/PawnIO.Setup/releases/download/2.2.0/PawnIO_setup.exe' -OutFile "$pasta\PawnIO_setup.exe" -UseBasicParsing
    $sig = Get-AuthenticodeSignature "$pasta\PawnIO_setup.exe"
    if ($sig.Status -ne 'Valid') { Remove-Item "$pasta\PawnIO_setup.exe" -Force; throw "assinatura do PawnIO_setup.exe invalida ($($sig.Status))" }
    Write-Host ('MonitorLib pronta: ' + (Get-ChildItem $pasta).Count + ' arquivos.')
} finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
