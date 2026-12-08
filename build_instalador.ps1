# Monta OLGA_BarraOLGA_Instalador.exe (IExpress) a partir da pasta ALTERNADORES publicada no Meu Drive.
# O .exe leva a pasta inteira num zip; ao rodar, extrai em %LOCALAPPDATA%\OLGA\Alternadores (lugar fixo,
# porque o instalar.ps1 grava essa pasta como Origem e a Barra OLGA volta nela pelo botao "...")
# e abre a janela do instalar.ps1. Sem argumentos: le e grava em <Drive>:\Meu Drive\07_Software\OLGA.
# Uso: powershell -ExecutionPolicy Bypass -File build_instalador.ps1 [-Origem <pasta>] [-Destino <pasta>]
param([string]$Origem, [string]$Destino)
$ErrorActionPreference = 'Stop'
if (-not $Destino) {
    foreach ($l in 'G', 'H') { $p = "${l}:\Meu Drive\07_Software\OLGA"; if (Test-Path $p) { $Destino = $p; break } }
    if (-not $Destino) { throw 'Pasta Meu Drive\07_Software\OLGA nao encontrada em G: nem H:.' }
}
if (-not $Origem) { $Origem = Join-Path $Destino 'ALTERNADORES' }
if (-not (Test-Path (Join-Path $Origem 'instalar.ps1'))) { throw "instalar.ps1 nao encontrado em $Origem" }

$tmp = Join-Path $env:TEMP 'olga_barra_build'
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory $tmp | Out-Null
$pac = Join-Path $tmp 'pacote'; New-Item -ItemType Directory $pac | Out-Null

# copia sem desktop.ini nem build/saidas, depois zipa
$stage = Join-Path $tmp 'ALTERNADORES'
robocopy $Origem $stage /E /XF desktop.ini build_instalador.ps1 *.exe.anterior /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy falhou ($LASTEXITCODE)" }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath (Join-Path $pac 'alternadores.zip') -CompressionLevel Optimal

$cmd = @'
@echo off
title OLGA - Barra OLGA
set "D=%LOCALAPPDATA%\OLGA\Alternadores"
echo Preparando os arquivos da Barra OLGA...
if exist "%D%" rd /s /q "%D%"
mkdir "%D%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath '%~dp0alternadores.zip' -DestinationPath '%D%' -Force"
if errorlevel 1 (echo Falha ao extrair os arquivos. & pause & exit /b 1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%D%\instalar.ps1"
'@
[IO.File]::WriteAllText((Join-Path $pac 'instalar_barra.cmd'), ($cmd -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)

$exe = Join-Path $tmp 'OLGA_BarraOLGA_Instalador.exe'
$sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=%DisplayLicense%
FinishMessage=%FinishMessage%
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=%PostInstallCmd%
AdminQuietInstCmd=%AdminQuietInstCmd%
UserQuietInstCmd=%UserQuietInstCmd%
SourceFiles=SourceFiles
[Strings]
InstallPrompt=Instalar a Barra OLGA (preparar este PC para exibicao em cinema)?
DisplayLicense=
FinishMessage=
TargetName=$exe
FriendlyName=Barra OLGA
AppLaunched=cmd /c instalar_barra.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
FILE0="alternadores.zip"
FILE1="instalar_barra.cmd"
[SourceFiles]
SourceFiles0=$pac\
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
$sedPath = Join-Path $tmp 'barra.sed'
[IO.File]::WriteAllText($sedPath, $sed, [Text.Encoding]::ASCII)
$p = Start-Process iexpress.exe -ArgumentList '/N', '/Q', $sedPath -Wait -PassThru
if (-not (Test-Path $exe)) { throw "IExpress nao gerou o exe (codigo $($p.ExitCode))" }

$final = Join-Path $Destino 'OLGA_BarraOLGA_Instalador.exe'
Copy-Item $exe $final -Force
$mb = [math]::Round((Get-Item $final).Length / 1MB, 1)
Write-Host "Gerado: $final ($mb MB)"
Write-Host ("SHA-256: " + (Get-FileHash $final -Algorithm SHA256).Hash)
