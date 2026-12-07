# instalar.ps1 - instala os alternadores OLGA (icones na bandeja) neste PC
# Abre uma janela para escolher quais instalar. O que ja esta instalado vem marcado;
# desmarcar um item instalado desinstala (fecha o icone, tira da Inicializacao e apaga de C:\Scripts).
# Uso: clicar com o direito > Executar com o PowerShell (ou: powershell -ExecutionPolicy Bypass -File instalar.ps1)
#
# Sem janela (ex.: instalacao remota):
#   instalar.ps1 -Itens AlternarAudio,TaxaTela     instala/atualiza so esses (os outros ficam como estao)
#   instalar.ps1 -Todos                            instala/atualiza todos
#   instalar.ps1 -Remover TelaScope                desinstala esses
#   instalar.ps1 -SoNaBarra VUMeter,Monitor        esses icones saem da bandeja do sistema e ficam so na Barra OLGA
#   instalar.ps1 -NoRelogio VUMeter                esses voltam para a bandeja do sistema
#
# Barra OLGA: OBRIGATORIA (sempre instalada e sempre na bandeja do sistema). E por ela que se chega aos icones que o
# usuario tirou da bandeja. Na janela, cada icone tem a caixa "na bandeja" (marcada por padrao); desmarcada = so na Barra OLGA
# (HKCU\Software\OLGA\Relogio, valor <Nome> = 0). Da para mudar depois pelo botao "..." da Barra OLGA.
# IconesDesktop: clique na bandeja esconde/mostra os icones da Area de Trabalho (a opcao "Mostrar icones
# da area de trabalho" do Windows). Ao desinstalar, se estiverem escondidos, voltam.
#
# VUMeter: icone da bandeja e um mini VU da saida de audio padrao; clique mostra/esconde a janela
# com uma barra por canal (dBFS, pico, CLIP, canal mudo em vermelho). Posicao salva em HKCU\Software\OLGA\VUMeter.
#
# Monitor: icone da bandeja = temperatura da CPU; clique abre CPU/RAM/placa de video/discos/rede (ipconfig)/
# programas. Usa a LibreHardwareMonitorLib (pasta MonitorLib) + driver PawnIO (instalado se faltar) e roda
# elevado pela tarefa agendada OLGA_Monitor (no logon). Instalar/remover pede administrador (um UAC).
# Desinstalar nao remove o PawnIO (sai em Aplicativos instalados, se quiser).
#
# ModoSessao: clique liga/desliga o modo sessao (sem suspensao nem desligar o monitor, sem protecao de tela,
# plano Alto desempenho, Nao perturbe so alarmes); liga sozinho com o DCP-o-matic Player ou o PotPlayer em
# tela cheia. Menu pausa/retoma o Windows Update (UAC) e tem a trava do mouse (o antigo TravaMouse, que o
# instalar remove ao instalar o ModoSessao). Desinstalar devolve tudo (ModoSessao.ps1 -Restaurar).
# Cria tambem a tarefa OLGA_SessaoUAC (um UAC): durante a sessao o pedido de administrador nao escurece as
# telas (a area de trabalho segura congelava o video no projetor).
#
# TelaPreta: clique cobre a 2a tela de preto; menu escolhe Logo OLGA, Framing (borda, cantos, 5%/10%,
# formato real), barras de cor, escala de cinza, branco 100%, cinza 18% e a tela. Fecha sozinha se um player
# (DCP-o-matic/PotPlayer) entra em tela cheia na mesma tela. Usa OLGA_logo.png.
#
# Retorno: monitor de retorno - janela flutuante na tela principal com a imagem ao vivo da 2a tela (Desktop
# Duplication/DXGI, ~1% CPU); botao "-" recolhe, guias Flat/Scope, 10/24/30 qps. HKCU\Software\OLGA\Retorno.
# RetornoAudio: retorno de audio - copia o que sai pela saida padrao (HDMI) e toca em outra saida (fone),
# Mix estereo ou um canal so (C, L, R, Ls, Rs, LFE...). WASAPI loopback, nada instalado. HKCU\Software\OLGA\RetornoAudio.
#
# TomTeste: pink noise num canal por vez, no formato exato da saida (waveOut), -20 ou -30 dBFS RMS; LFE em
# passa-baixa 120 Hz; ciclo automatico 3 s por canal; para se a saida mudar.
#
# FormatoAudio: icone com a taxa da saida (verde = 48 kHz e canais do Esperado; ambar = nao confere); menu troca
# 44.1/16, 48/16, 48/24, 96/24 pelo IPolicyConfig (sem administrador), 'Manter 48/24' e Esperado 5.1/7.1/estereo.
#
# SemOverlayNvidia: desliga a sobreposicao do NVIDIA App/GeForce Experience (o aviso Alt+Z que aparecia no projetor
# quando algo abre em tela cheia). Guarda os valores anteriores; desmarcar devolve.
#
# PotPlayerOLGA: aplica as configuracoes do PotPlayer de referencia (PotPlayer\PotPlayer_OLGA.reg, gerado por
# PotPlayer\exportar_config.ps1: skin, logo OLGA, reproducao sem interrupcoes, legendas, tela cheia...) e copia a
# logo para a pasta Logos do PotPlayer (UAC). Instala o PotPlayer pelo winget se faltar. Guarda backup das
# configuracoes anteriores em C:\Scripts\PotPlayer_antes_OLGA.reg; desmarcar devolve.
#
# Playback OLGA virou programa proprio (OLGA_SOFTWARE\PLAYBACK, instalador OLGA_Playback_Setup.exe): nao esta mais aqui.
#
# Nomes: PotPlayerOLGA, SemOverlayNvidia, ModoSessao, TelaPreta, Retorno, RetornoAudio, TomTeste, FormatoAudio, AlternarTela, AlternarAudio, EjetarDisco, EjetarMenu, Lixeira, IconesDesktop, Programas, VUMeter, Monitor, TelaScope, TaxaTela, MenuClassico, DetalhesPastas, BarraLimpa
#
# BarraLimpa: tira da barra de tarefas Pesquisar e Visao de Tarefas (Win10 e 11), Cortana, Noticias e
# Interesses, Reunir Agora e Pessoas (Win10), Widgets, Chat e Copilot (Win11). Guarda os valores anteriores
# em HKCU\Software\OLGA\BarraLimpa (desmarcar devolve). Widgets/Noticias bloqueados pelo Windows -> politica (UAC).
#
# DetalhesPastas: todas as pastas abrem em Detalhes com as mesmas colunas (Nome, Tipo, Modificacao,
# Criacao, Tamanho, Duracao, Altura, Largura, Taxa de bits video/audio, Taxa de quadros).
# Zera as vistas salvas pasta a pasta (backup .reg em C:\Scripts) e reinicia o Explorador.
# Desmarcar devolve os padroes anteriores (as pastas ja abertas continuam em Detalhes).
#
# Programas: icone que abre o Adicionar ou remover programas do Windows (Aplicativos instalados).
# Lixeira: icone da Lixeira na bandeja; ao instalar, esconde a Lixeira da Area de Trabalho
# (ao desinstalar, ela volta). Da para mostrar/esconder depois pelo menu do icone.
#
# MenuClassico (so Windows 11): clique direito do Explorador volta ao menu completo do Windows 10,
# sem o "Mostrar mais opcoes". E so uma chave no registro (HKCU); reinicia o Explorador ao aplicar.
#
# TelaScope (2a tela scope 1920x804 <-> padrao 1920x1080 + correcao do DCP-o-matic Player)
# so troca a resolucao se 1920x804 existir como resolucao personalizada no painel da placa
# de video (NVIDIA, AMD ou Intel). Sem ela o icone abre, mas avisa ao tentar trocar.
# Arquivo em ASCII puro.

param([string[]]$Itens, [switch]$Todos, [string[]]$Remover, [switch]$Estado, [string]$ArquivoLog, [string[]]$SoNaBarra, [string[]]$NoRelogio)
# -Estado: so responde (JSON) o que esta instalado neste PC - usado pelo menu "..." da Barra OLGA

$origem = Split-Path -Parent $MyInvocation.MyCommand.Path
$dest = 'C:\Scripts'
$startup = [Environment]::GetFolderPath('Startup')
$REGMENU = 'HKCU:\Software\Classes\Drive\shell\OLGA_EjetarDisco'
$REGLIXEIRA = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
$CLSIDLIXEIRA = '{645FF040-5081-101B-9F08-00AA002F954E}'
$REGCLASSICO = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
$WIN11 = [Environment]::OSVersion.Version.Build -ge 22000
$reiniciarExplorer = $false
$REGSTREAMS = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Streams\Defaults'
$REGDETALHES = 'HKCU:\Software\OLGA\DetalhesPastas'
$BAGS = 'HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell'
# Geral, Documentos, Imagens, Musicas, Videos, Downloads
$TIPOSPASTA = @('{5C4F28B5-F869-4E84-8E60-F11DB97C5CC7}', '{7D49D726-3C21-4F05-99AA-FDC2C9474656}',
    '{B3690E58-E961-423B-B687-386EBFD83239}', '{94D6DDCC-4A68-4175-A374-BD584A510B78}',
    '{5FA96407-7E77-483C-AC93-691D05850DE8}', '{885A186E-A440-4ADA-812B-DB871B942259}')
# vista "Geral" do DESKTOP-LG (25/11/2026, ordem e larguras ajustadas pelo usuario): Detalhes, ordem por Nome
$VISTADETALHES = 'HAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPHx8fEUAAAAAAAAAAAAAAAAAAAAeAMAAHQDAAAxU1BTBdXN1ZwuGxCTlwgAKyz5roMAAAAiAAAAAEcAcgBvAHUAcABCAHkASwBlAHkAOgBGAE0AVABJAEQAAAAIAAAATgAAAHsAMAAwADAAMAAwADAAMAAwAC0AMAAwADAAMAAtADAAMAAwADAALQAwADAAMAAwAC0AMAAwADAAMAAwADAAMAAwADAAMAAwADAAfQAAAAAAMwAAACIAAAAARwByAG8AdQBwAEIAeQBEAGkAcgBlAGMAdABpAG8AbgAAABMAAAABAAAAWwAAAAoAAAAAUwBvAHIAdAAAAEIAAAAeAAAAcAByAG8AcAA0ADIAOQA0ADkANgA3ADIAOQA1AAAAAAAcAAAAAQAAAJEERGSLTNERi3AIADaxGgMGAAAAAQAAACUAAAAUAAAAAEcAcgBvAHUAcABWAGkAZQB3AAAACwAAAAAAAAAbAAAACgAAAABNAG8AZABlAAAAEwAAAAQAAAAjAAAAEgAAAABJAGMAbwBuAFMAaQB6AGUAAAATAAAAEAAAAGUBAAAQAAAAAEMAbwBsAEkAbgBmAG8AAABCAAAAHgAAAHAAcgBvAHAANAAyADkANAA5ADYANwAyADkANQAAAAAAIAEAAP3f3/0QAAAAAAAAAAAAAAALAAAAGAAAADDxJbfvRxoQpfECYIye66wKAAAA4gAAADDxJbfvRxoQpfECYIye66wEAAAAXAAAADDxJbfvRxoQpfECYIye66wOAAAAigAAADDxJbfvRxoQpfECYIye66wPAAAAdgAAADDxJbfvRxoQpfECYIye66wMAAAAUAAAAJAERGSLTNERi3AIADaxGgMDAAAAbgAAAJEERGSLTNERi3AIADaxGgMDAAAAUAAAAJEERGSLTNERi3AIADaxGgMEAAAAUAAAAJEERGSLTNERi3AIADaxGgMIAAAAegAAAJEERGSLTNERi3AIADaxGgMGAAAAiwAAAJAERGSLTNERi3AIADaxGgMEAAAAeAAAAC8AAAAeAAAAAEcAcgBvAHUAcABCAHkASwBlAHkAOgBQAEkARAAAABMAAAAAAAAAHwAAAA4AAAAARgBGAGwAYQBnAHMAAAATAAAAAQAgQTEAAAAgAAAAAEwAbwBnAGkAYwBhAGwAVgBpAGUAdwBNAG8AZABlAAAAEwAAAAEAAAAAAAAAAAAAAA=='

# Nome = arquivo .ps1/.vbs (EjetarMenu usa os arquivos do EjetarDisco); Padrao = marcado na 1a instalacao
$CATALOGO = @(
    # primeiro: obrigatoria, e ja aberta quando os outros icones sobem (os que sao 'so na barra' somem do relogio na hora)
    [pscustomobject]@{ Nome = 'BarraOLGA';     Padrao = $true;  Titulo = 'Barra OLGA no topo da tela (obrigatoria)';
        Desc = 'Sempre na bandeja. Clique: os icones OLGA descem numa barra no topo, inclusive os tirados da bandeja.' }
    [pscustomobject]@{ Nome = 'ModoSessao';    Padrao = $true;  Titulo = 'Modo sessao (sem suspensao, sem avisos)';
        Desc = 'Clique: sem suspensao, sons do sistema mudos, mouse preso na tela principal. Liga sozinho com o player.' }
    [pscustomobject]@{ Nome = 'AlternarTela';  Padrao = $true;  Titulo = 'Duplicar / Estender tela';
        Desc = 'Clique alterna a projecao entre Duplicar e Estender.' }
    [pscustomobject]@{ Nome = 'AlternarAudio'; Padrao = $true;  Titulo = 'Saida de audio + mudo';
        Desc = 'Clique passa para a proxima saida de audio; depois da ultima, mudo.' }
    [pscustomobject]@{ Nome = 'EjetarDisco';   Padrao = $true;  Titulo = 'Ejetar disco externo (bandeja)';
        Desc = 'Menu com os HDs externos; mostra qual programa esta segurando o disco.' }
    [pscustomobject]@{ Nome = 'EjetarMenu';    Padrao = $true;  Titulo = 'Ejetar disco no clique direito do HD';
        Desc = 'Item "Ejetar disco (OLGA)" no menu do disco.' }
    [pscustomobject]@{ Nome = 'Lixeira';       Padrao = $true;  Titulo = 'Lixeira na bandeja (sai da Area de Trabalho)';
        Desc = 'Clique abre a Lixeira; menu esvazia. Some da Area de Trabalho (volta se desmarcar).' }
    [pscustomobject]@{ Nome = 'IconesDesktop'; Padrao = $true; Titulo = 'Esconder / mostrar icones da Area de Trabalho';
        Desc = 'Clique esconde ou mostra os icones (opcao do Windows; nada e ocultado nos arquivos).' }
    [pscustomobject]@{ Nome = 'Programas';     Padrao = $true;  Titulo = 'Adicionar ou remover programas (bandeja)';
        Desc = 'Clique abre os Aplicativos instalados do Windows; menu: Painel de Controle, inicializacao.' }
    [pscustomobject]@{ Nome = 'VUMeter';       Padrao = $true;  Titulo = 'VU meter da saida de audio';
        Desc = 'Icone e um mini VU ao vivo; clique mostra/esconde o medidor por canal (pico, CLIP, canal mudo).' }
    [pscustomobject]@{ Nome = 'Monitor';       Padrao = $true;  Titulo = 'Monitor do PC (temperatura, uso, discos, rede)';
        Desc = 'Icone = temperatura da CPU; clique mostra CPU, RAM, video, discos, ipconfig. Pede administrador.' }
    [pscustomobject]@{ Nome = 'TelaPreta';     Padrao = $false; Titulo = 'Tela preta / padroes de teste na 2a tela';
        Desc = 'Clique: preto no projetor entre sessoes. Menu: Framing, barras, cinzas, logo. Sai da frente do player.' }
    [pscustomobject]@{ Nome = 'Retorno';       Padrao = $false; Titulo = 'Retorno do projetor (imagem da 2a tela)';
        Desc = 'Janela flutuante com o que esta no projetor, ao vivo. Botao - recolhe; guias Flat/Scope no menu.' }
    [pscustomobject]@{ Nome = 'RetornoAudio';  Padrao = $false; Titulo = 'Retorno de audio (ouvir no fone o que vai para o HDMI)';
        Desc = 'Copia o som da saida padrao para o fone do PC: Mix ou um canal so. E o som do PC, nao o da sala.' }
    [pscustomobject]@{ Nome = 'TomTeste';      Padrao = $false; Titulo = 'Tom de teste por canal (pink noise)';
        Desc = 'Clique: proximo canal (L R C LFE Ls Rs) a -20 dBFS. Confere o roteamento da sala com o VU.' }
    [pscustomobject]@{ Nome = 'FormatoAudio';  Padrao = $false; Titulo = 'Formato da saida de audio (kHz / bits)';
        Desc = 'Icone mostra a taxa (verde = 48 kHz e canais certos). Menu troca 44.1/48/96 e 16/24 bits.' }
    [pscustomobject]@{ Nome = 'TaxaTela';     Padrao = $true;  Titulo = 'Taxa de atualizacao (Hz)';
        Desc = 'Clique escolhe a taxa; a troca so acontece ao parar de clicar.' }
    [pscustomobject]@{ Nome = 'TelaScope';     Padrao = $false; Titulo = 'Tela Scope 1920x804 / 1920x1080 (2a tela)';
        Desc = 'Precisa da resolucao 1920x804 criada no painel da placa de video.' }
    [pscustomobject]@{ Nome = 'MenuClassico';  Padrao = $false; Titulo = 'Menu classico no clique direito (Windows 11)' + $(if ($WIN11) { '' } else { ' - sem efeito no Win10' });
        Desc = 'Menu completo de sempre, sem "Mostrar mais opcoes". Reinicia o Explorador.' }
    [pscustomobject]@{ Nome = 'SemOverlayNvidia'; Padrao = $true; Titulo = 'Sem sobreposicao da NVIDIA (Alt+Z)';
        Desc = 'Desliga a sobreposicao do NVIDIA App/GeForce Experience, que avisa no projetor em tela cheia.' }
    [pscustomobject]@{ Nome = 'PotPlayerOLGA'; Padrao = $false; Titulo = 'PotPlayer com as configuracoes OLGA';
        Desc = 'Skin, logo OLGA, reproducao sem interrupcoes, legendas. Instala o PotPlayer se faltar. Pede administrador.' }
    [pscustomobject]@{ Nome = 'BarraLimpa';    Padrao = $true;  Titulo = 'Barra de tarefas sem distracoes';
        Desc = 'Tira Pesquisar, Visao de Tarefas, Widgets/Noticias, Cortana, Chat, Copilot, Reunir Agora.' }
    [pscustomobject]@{ Nome = 'DetalhesPastas'; Padrao = $false; Titulo = 'Todas as pastas em Detalhes com as mesmas colunas';
        Desc = 'Nome, tipo, datas, tamanho, duracao, resolucao, bitrate, fps. Reinicia o Explorador.' }
    [pscustomobject]@{ Nome = 'IconesVisiveis'; Padrao = $false; Titulo = 'Icones OLGA sempre visiveis (sem a setinha ^)';
        Desc = 'Win11: so os OLGA. Win10 e RetroBar: mostra todos os icones. Desmarcar devolve.' }
)

# icones de bandeja que podem sair do relogio e ficar so na Barra OLGA (lido pelo BarraCliente.ps1)
$COMICONE = @('ModoSessao', 'AlternarTela', 'AlternarAudio', 'EjetarDisco', 'Lixeira', 'IconesDesktop', 'Programas', 'VUMeter',
    'Monitor', 'TelaPreta', 'Retorno', 'RetornoAudio', 'TomTeste', 'FormatoAudio', 'TaxaTela', 'TelaScope')
$REGRELOGIO = 'HKCU:\Software\OLGA\Relogio'
function Test-NoRelogio([string]$nome) {
    $v = (Get-ItemProperty $REGRELOGIO -Name $nome -ErrorAction SilentlyContinue).$nome
    return ($null -eq $v -or [int]$v -ne 0)
}
function Set-NoRelogio([string]$nome, [bool]$noRelogio) {
    if (-not (Test-Path $REGRELOGIO)) { New-Item -Path $REGRELOGIO -Force | Out-Null }
    New-ItemProperty $REGRELOGIO -Name $nome -Value ([int]$noRelogio) -PropertyType DWord -Force | Out-Null
}

function Test-Instalado([string]$nome) {
    if ($nome -eq 'EjetarMenu') { return (Test-Path $REGMENU) }
    if ($nome -eq 'MenuClassico') { return (Test-Path "$REGCLASSICO\InprocServer32") }
    if ($nome -eq 'DetalhesPastas') { return (Test-Path $REGDETALHES) }
    if ($nome -eq 'BarraLimpa') { return (Test-Path $REGBARRA) }
    if ($nome -eq 'Monitor') { & schtasks.exe /query /tn 'OLGA_Monitor' 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) }
    if ($nome -eq 'IconesVisiveis') { return (Test-Path $REGVISIVEIS) }
    if ($nome -eq 'SemOverlayNvidia') { return (Test-Path $REGSEMNV) }
    if ($nome -eq 'PotPlayerOLGA') { return (Test-Path $REGPOT) }
    return (Test-Path (Join-Path $startup "$nome.lnk"))
}

function Stop-Icone([string]$nome) {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match "\\$nome\.ps1" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Copy-Arquivos([string]$nome) {
    New-Item -ItemType Directory -Force $dest | Out-Null
    Copy-Item (Join-Path $origem "$nome.ps1") $dest -Force
    Copy-Item (Join-Path $origem "$nome.vbs") $dest -Force
    # comum a todos os icones: ligacao com a Barra OLGA
    $bc = Join-Path $origem 'BarraCliente.ps1'
    if (Test-Path $bc) { Copy-Item $bc $dest -Force }
    # TelaPreta: logo usada no "Logo OLGA" e no Framing
    if ($nome -eq 'TelaPreta' -and (Test-Path (Join-Path $origem 'OLGA_logo.png'))) { Copy-Item (Join-Path $origem 'OLGA_logo.png') $dest -Force }
}

# ---------- IconesVisiveis: icones sempre a mostra (sem a setinha ^) ----------
$REGVISIVEIS = 'HKCU:\Software\OLGA\IconesVisiveis'
$NOTIFY11 = 'HKCU:\Control Panel\NotifyIconSettings'
$RETROBAR = Join-Path $env:LOCALAPPDATA 'RetroBar\settings.json'

function Set-RetroBarRecolher([bool]$recolher) {
    if (-not (Test-Path $RETROBAR)) { return $null }
    $proc = Get-Process RetroBar -ErrorAction SilentlyContinue | Select-Object -First 1
    $exe = $(if ($proc) { $proc.Path } else { $null })
    # o RetroBar grava as configuracoes ao sair: fechar antes de editar e abrir de novo
    if ($proc) { Stop-Process -Id $proc.Id -Force; Start-Sleep -Milliseconds 800 }
    $txt = [IO.File]::ReadAllText($RETROBAR)
    $antes = $(if ($txt -match '"CollapseNotifyIcons"\s*:\s*false') { 'false' } else { 'true' })
    $novo = $(if ($recolher) { 'true' } else { 'false' })
    if ($txt -match '"CollapseNotifyIcons"\s*:') { $txt = [regex]::Replace($txt, '"CollapseNotifyIcons"\s*:\s*(true|false)', '"CollapseNotifyIcons": ' + $novo) }
    else { $txt = $txt -replace '^\s*\{', ('{' + "`r`n" + '  "CollapseNotifyIcons": ' + $novo + ',') }
    [IO.File]::WriteAllText($RETROBAR, $txt, (New-Object Text.UTF8Encoding $false))
    if ($exe) { Start-Process $exe }
    return $antes
}

function Install-IconesVisiveis {
    $primeira = -not (Test-Path $REGVISIVEIS)
    if ($primeira) { New-Item -Path $REGVISIVEIS -Force | Out-Null }
    if ($WIN11) {
        # so os icones do PowerShell (os OLGA); os alternadores tambem promovem ao abrir (BarraCliente.ps1)
        Start-Sleep -Seconds 3
        $n = 0
        Get-ChildItem $NOTIFY11 -ErrorAction SilentlyContinue | ForEach-Object {
            $v = Get-ItemProperty $_.PSPath
            if ($v.ExecutablePath -match '\\powershell\.exe$' -and $v.IsPromoted -ne 1) {
                if ($primeira) { New-ItemProperty $REGVISIVEIS -Name $_.PSChildName -Value $(if ($null -eq $v.IsPromoted) { 'ausente' } else { "$($v.IsPromoted)" }) -PropertyType String -Force | Out-Null }
                Set-ItemProperty $_.PSPath -Name IsPromoted -Value 1 -Type DWord; $n++
            }
        }
        $script:log += "IconesVisiveis: $n icone(s) OLGA marcados como sempre visiveis."
    } else {
        $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
        $ant = (Get-ItemProperty $adv -Name EnableAutoTray -ErrorAction SilentlyContinue).EnableAutoTray
        if ($primeira) { New-ItemProperty $REGVISIVEIS -Name 'EnableAutoTray' -Value $(if ($null -eq $ant) { 'ausente' } else { "$ant" }) -PropertyType String -Force | Out-Null }
        Set-ItemProperty $adv -Name EnableAutoTray -Value 0 -Type DWord
        $script:reiniciarBarra = $true
        $script:log += 'IconesVisiveis: Windows 10 mostra todos os icones da bandeja.'
    }
    $r = Set-RetroBarRecolher $false
    if ($null -ne $r) {
        if ($primeira) { New-ItemProperty $REGVISIVEIS -Name 'RetroBar' -Value $r -PropertyType String -Force | Out-Null }
        $script:log += 'IconesVisiveis: RetroBar sem recolher icones.'
    }
}

function Uninstall-IconesVisiveis {
    if (-not (Test-Path $REGVISIVEIS)) { return }
    $ant = Get-ItemProperty $REGVISIVEIS
    foreach ($pr in $ant.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' }) {
        if ($pr.Name -eq 'EnableAutoTray') {
            $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
            if ($pr.Value -eq 'ausente') { Remove-ItemProperty $adv -Name EnableAutoTray -ErrorAction SilentlyContinue }
            else { Set-ItemProperty $adv -Name EnableAutoTray -Value ([int]$pr.Value) -Type DWord }
            $script:reiniciarBarra = $true
        } elseif ($pr.Name -eq 'RetroBar') {
            [void](Set-RetroBarRecolher ($pr.Value -eq 'true'))
        } else {
            $k = Join-Path $NOTIFY11 $pr.Name
            if (Test-Path $k) {
                if ($pr.Value -eq 'ausente') { Remove-ItemProperty $k -Name IsPromoted -ErrorAction SilentlyContinue }
                else { Set-ItemProperty $k -Name IsPromoted -Value ([int]$pr.Value) -Type DWord }
            }
        }
    }
    if ($WIN11) {
        # os que os alternadores marcaram depois (sem valor anterior guardado) voltam ao padrao do Windows
        $guardados = @($ant.PSObject.Properties | ForEach-Object { $_.Name })
        Get-ChildItem $NOTIFY11 -ErrorAction SilentlyContinue | ForEach-Object {
            $v = Get-ItemProperty $_.PSPath
            if ($v.ExecutablePath -match '\\powershell\.exe$' -and $guardados -notcontains $_.PSChildName) {
                Remove-ItemProperty $_.PSPath -Name IsPromoted -ErrorAction SilentlyContinue
            }
        }
    }
    Remove-Item $REGVISIVEIS -Recurse -Force -ErrorAction SilentlyContinue
}

function Set-LixeiraNaAreaDeTrabalho([bool]$mostrar) {
    if (-not (Test-Path $REGLIXEIRA)) { New-Item -Path $REGLIXEIRA -Force | Out-Null }
    New-ItemProperty $REGLIXEIRA -Name $CLSIDLIXEIRA -Value $(if ($mostrar) { 0 } else { 1 }) -PropertyType DWord -Force | Out-Null
    # avisa o Explorador para redesenhar a Area de Trabalho (SHCNE_ASSOCCHANGED)
    if (-not ('OlgaInstNotify' -as [type])) {
        Add-Type -Name OlgaInstNotify -Namespace '' -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);'
    }
    [OlgaInstNotify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

function Show-IconesDesktop {
    # ao desinstalar o IconesDesktop, nao deixar os icones escondidos sem o botao para voltar
    $hide = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'HideIcons' -ErrorAction SilentlyContinue).HideIcons
    if ($hide -ne 1) { return }
    if (-not ('OlgaInstDesk' -as [type])) {
        Add-Type -Name OlgaInstDesk -Namespace '' -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
    }
    $d = [OlgaInstDesk]::FindWindowEx([OlgaInstDesk]::FindWindow('Progman', $null), [IntPtr]::Zero, 'SHELLDLL_DefView', $null)
    $w = [IntPtr]::Zero
    while ($d -eq [IntPtr]::Zero) {
        $w = [OlgaInstDesk]::FindWindowEx([IntPtr]::Zero, $w, 'WorkerW', $null)
        if ($w -eq [IntPtr]::Zero) { break }
        $d = [OlgaInstDesk]::FindWindowEx($w, [IntPtr]::Zero, 'SHELLDLL_DefView', $null)
    }
    if ($d -ne [IntPtr]::Zero) { [void][OlgaInstDesk]::SendMessage($d, 0x0111, [IntPtr]0x7402, [IntPtr]::Zero) }
    else { Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'HideIcons' -Value 0 }
}

function Stop-Explorador {
    & taskkill.exe /f /im explorer.exe 2>&1 | Out-Null
    Start-Sleep -Milliseconds 800
}

function Start-Explorador {
    Start-Sleep -Seconds 2
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

function Install-DetalhesPastas {
    if (-not (Test-Path $REGSTREAMS)) { New-Item -Path $REGSTREAMS -Force | Out-Null }
    if (-not (Test-Path $REGDETALHES)) {
        # guarda os padroes que existiam antes, para devolver ao desinstalar
        New-Item -Path "$REGDETALHES\Anterior" -Force | Out-Null
        $atual = Get-ItemProperty $REGSTREAMS
        foreach ($t in $TIPOSPASTA) {
            if ($null -ne $atual.$t) { New-ItemProperty "$REGDETALHES\Anterior" -Name $t -Value ([byte[]]$atual.$t) -PropertyType Binary -Force | Out-Null }
        }
    }
    New-Item -ItemType Directory -Force $dest | Out-Null
    $bak = Join-Path $dest ("backup_vistas_pastas_{0:yyyyMMdd_HHmm}.reg" -f (Get-Date))
    & reg.exe export $BAGS $bak /y 2>&1 | Out-Null
    $vista = [Convert]::FromBase64String($VISTADETALHES)
    Stop-Explorador
    & reg.exe delete "$BAGS\Bags" /f 2>&1 | Out-Null
    & reg.exe delete "$BAGS\BagMRU" /f 2>&1 | Out-Null
    foreach ($t in $TIPOSPASTA) { New-ItemProperty $REGSTREAMS -Name $t -Value $vista -PropertyType Binary -Force | Out-Null }
    # sem deteccao automatica de tipo: toda pasta usa a vista Geral
    $all = "HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\Bags\AllFolders\Shell"
    New-Item -Path $all -Force | Out-Null
    Set-ItemProperty $all -Name 'FolderType' -Value 'NotSpecified'
    Set-ItemProperty $REGDETALHES -Name 'Instalado' -Value (Get-Date -Format 'dd/MM/yyyy HH:mm')
    Start-Explorador
}

function Uninstall-DetalhesPastas {
    Stop-Explorador
    foreach ($t in $TIPOSPASTA) { Remove-ItemProperty $REGSTREAMS -Name $t -ErrorAction SilentlyContinue }
    if (Test-Path "$REGDETALHES\Anterior") {
        $ant = Get-ItemProperty "$REGDETALHES\Anterior"
        foreach ($t in $TIPOSPASTA) {
            if ($null -ne $ant.$t) { New-ItemProperty $REGSTREAMS -Name $t -Value ([byte[]]$ant.$t) -PropertyType Binary -Force | Out-Null }
        }
    }
    Remove-ItemProperty "HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\Bags\AllFolders\Shell" -Name 'FolderType' -ErrorAction SilentlyContinue
    Remove-Item $REGDETALHES -Recurse -Force -ErrorAction SilentlyContinue
    Start-Explorador
}

# ---------- BarraLimpa: tira distracoes da barra de tarefas (Win10 e Win11) ----------
$ADVBARRA = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$BARRA = @(
    # W = 10, 11 ou 0 (os dois)
    [pscustomobject]@{ W = 0;  P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; N = 'SearchboxTaskbarMode'; V = 0 }   # Pesquisar
    [pscustomobject]@{ W = 0;  P = $ADVBARRA; N = 'ShowTaskViewButton'; V = 0 }                                                  # Visao de Tarefas
    [pscustomobject]@{ W = 10; P = $ADVBARRA; N = 'ShowCortanaButton'; V = 0 }                                                   # Cortana
    [pscustomobject]@{ W = 10; P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds'; N = 'ShellFeedsTaskbarViewMode'; V = 2 }  # Noticias e Interesses
    [pscustomobject]@{ W = 10; P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'; N = 'HideSCAMeetNow'; V = 1 } # Reunir Agora
    [pscustomobject]@{ W = 10; P = "$ADVBARRA\People"; N = 'PeopleBand'; V = 0 }                                                 # Pessoas
    [pscustomobject]@{ W = 11; P = $ADVBARRA; N = 'TaskbarDa'; V = 0 }                                                           # Widgets
    [pscustomobject]@{ W = 11; P = $ADVBARRA; N = 'TaskbarMn'; V = 0 }                                                           # Chat (Teams)
    [pscustomobject]@{ W = 11; P = $ADVBARRA; N = 'ShowCopilotButton'; V = 0 }                                                   # Copilot
)
$REGBARRA = 'HKCU:\Software\OLGA\BarraLimpa'
# Widgets (Win11) e Noticias (Win10): o Windows recente bloqueia a chave do usuario (UCPD);
# se nao der, usa a politica da maquina (pede permissao de administrador)
$POLWIDGETS = 'HKLM\SOFTWARE\Policies\Microsoft\Dsh|AllowNewsAndInterests'
$POLNOTICIAS = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds|EnableFeeds'

function Invoke-RegAdmin([string]$comandos) {
    # roda reg.exe como administrador (UAC)
    try {
        $p = Start-Process cmd.exe -ArgumentList "/c $comandos" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
        return ($p.ExitCode -eq 0)
    } catch { return $false }
}

function Install-BarraLimpa {
    $ver = $(if ($WIN11) { 11 } else { 10 })
    $primeira = -not (Test-Path $REGBARRA)
    if ($primeira) { New-Item -Path "$REGBARRA\Anterior" -Force | Out-Null }
    foreach ($b in $BARRA | Where-Object { $_.W -eq 0 -or $_.W -eq $ver }) {
        $chave = "$($b.P)|$($b.N)"
        $atual = (Get-ItemProperty $b.P -Name $b.N -ErrorAction SilentlyContinue).($b.N)
        if ($primeira) {
            New-ItemProperty "$REGBARRA\Anterior" -Name $chave -Value $(if ($null -eq $atual) { 'ausente' } else { "$atual" }) -PropertyType String -Force | Out-Null
        }
        # Win10 atual: Noticias usa o valor protegido EnShellFeedsTaskbarViewMode e ignora o ShellFeeds...; so a politica resolve
        $protegido = ($b.N -eq 'ShellFeedsTaskbarViewMode') -and ($null -ne (Get-ItemProperty $b.P -Name 'EnShellFeedsTaskbarViewMode' -ErrorAction SilentlyContinue))
        if ($protegido -and (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds' -Name 'EnableFeeds' -ErrorAction SilentlyContinue).EnableFeeds -eq 0) { continue }
        if ($atual -eq $b.V -and -not $protegido) { continue }
        try {
            if ($protegido) { throw 'protegido' }
            if (-not (Test-Path $b.P)) { New-Item -Path $b.P -Force | Out-Null }
            New-ItemProperty $b.P -Name $b.N -Value $b.V -PropertyType DWord -Force -ErrorAction Stop | Out-Null
        } catch {
            $pol = $(if ($b.N -eq 'TaskbarDa') { $POLWIDGETS } elseif ($b.N -eq 'ShellFeedsTaskbarViewMode') { $POLNOTICIAS } else { $null })
            if (-not $pol) { $script:log += "BarraLimpa: nao consegui mudar $($b.N)"; continue }
            $pk, $pn = $pol -split '\|'
            if ($script:interativo -and (Invoke-RegAdmin "reg add `"$pk`" /v $pn /t REG_DWORD /d 0 /f")) {
                Set-ItemProperty $REGBARRA -Name 'Politica' -Value $pol
                $script:log += "BarraLimpa: $($b.N) bloqueado pelo Windows; aplicado pela politica ($pk)."
            } else {
                $script:log += "BarraLimpa: $($b.N) bloqueado pelo Windows; rodar o instalador com janela e aceitar o pedido de administrador."
            }
        }
    }
    Set-ItemProperty $REGBARRA -Name 'Instalado' -Value (Get-Date -Format 'dd/MM/yyyy HH:mm')
    $script:reiniciarBarra = $true
}

function Uninstall-BarraLimpa {
    if (Test-Path "$REGBARRA\Anterior") {
        $ant = Get-ItemProperty "$REGBARRA\Anterior"
        foreach ($pr in $ant.PSObject.Properties | Where-Object { $_.Name -like 'HKCU:*|*' }) {
            $p, $n = $pr.Name -split '\|'
            try {
                if ($pr.Value -eq 'ausente') { Remove-ItemProperty $p -Name $n -ErrorAction Stop }
                else { New-ItemProperty $p -Name $n -Value ([int]$pr.Value) -PropertyType DWord -Force -ErrorAction Stop | Out-Null }
            } catch { }
        }
    }
    $pol = (Get-ItemProperty $REGBARRA -Name 'Politica' -ErrorAction SilentlyContinue).Politica
    if ($pol) {
        $pk, $pn = $pol -split '\|'
        if (-not (Invoke-RegAdmin "reg delete `"$pk`" /v $pn /f")) { $script:log += "BarraLimpa: a politica $pk ficou (precisa de administrador)." }
    }
    Remove-Item $REGBARRA -Recurse -Force -ErrorAction SilentlyContinue
    $script:reiniciarBarra = $true
}

# ---------- Monitor: roda elevado (sensores), entao tudo passa por um script com UAC ----------
function Invoke-MonitorAdmin([bool]$instalar) {
    $usuario = "$env:USERDOMAIN\$env:USERNAME"
    $log = Join-Path $env:TEMP 'olga_monitor_instalar.log'
    # o processo elevado pode nao enxergar o drive do Google Drive: copiar antes para uma pasta local
    $etapa = Join-Path $env:TEMP 'olga_monitor_etapa'
    if ($instalar -and -not (Test-Path (Join-Path $origem 'MonitorLib\LibreHardwareMonitorLib.dll'))) {
        # copia vinda do GitHub (sem .dll/.exe): baixa as dependencias
        & (Join-Path $origem 'baixar_monitorlib.ps1')
    }
    if ($instalar) {
        Remove-Item $etapa -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force "$etapa\MonitorLib" | Out-Null
        Copy-Item (Join-Path $origem 'Monitor.ps1'), (Join-Path $origem 'Monitor.vbs'), (Join-Path $origem 'BarraCliente.ps1') $etapa -Force
        Copy-Item (Join-Path $origem 'MonitorLib\*') "$etapa\MonitorLib" -Force
    }
    Remove-Item $log -ErrorAction SilentlyContinue
    $passos = @"
`$ErrorActionPreference = 'Continue'
`$log = '$log'
function Out-Log([string]`$s) { Add-Content -Path `$log -Value `$s }
# fecha a instancia aberta (elevada: so da para fechar daqui)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { `$_.CommandLine -match '\\Monitor\.ps1' } |
    ForEach-Object { Stop-Process -Id `$_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 800
Unregister-ScheduledTask -TaskName 'OLGA_Monitor' -Confirm:`$false -ErrorAction SilentlyContinue
if (-not `$$instalar) {
    Remove-Item '$dest\Monitor.ps1', '$dest\Monitor.vbs' -Force -ErrorAction SilentlyContinue
    Remove-Item '$dest\MonitorLib' -Recurse -Force -ErrorAction SilentlyContinue
    Out-Log 'Monitor removido (o driver PawnIO continua instalado).'
    exit 0
}
New-Item -ItemType Directory -Force '$dest\MonitorLib' | Out-Null
Copy-Item '$etapa\Monitor.ps1', '$etapa\Monitor.vbs', '$etapa\BarraCliente.ps1' '$dest' -Force
Copy-Item '$etapa\MonitorLib\*' '$dest\MonitorLib' -Force
if (-not (Get-Service PawnIO -ErrorAction SilentlyContinue)) {
    `$p = Start-Process '$dest\MonitorLib\PawnIO_setup.exe' -ArgumentList '-install', '-silent' -Wait -PassThru
    Out-Log ('Driver PawnIO instalado (saida ' + `$p.ExitCode + ').')
}
`$a = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument '"$dest\Monitor.vbs"'
`$t = New-ScheduledTaskTrigger -AtLogOn -User '$usuario'
`$pr = New-ScheduledTaskPrincipal -UserId '$usuario' -LogonType Interactive -RunLevel Highest
`$st = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName 'OLGA_Monitor' -Action `$a -Trigger `$t -Principal `$pr -Settings `$st -Force | Out-Null
Start-ScheduledTask -TaskName 'OLGA_Monitor'
Out-Log 'Monitor: tarefa OLGA_Monitor criada e iniciada (elevada, no logon).'
"@
    $arq = Join-Path $env:TEMP 'olga_monitor_admin.ps1'
    Set-Content -Path $arq -Value $passos -Encoding UTF8
    try {
        $p = Start-Process powershell.exe -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$arq`"" -Verb RunAs -Wait -PassThru -ErrorAction Stop
    } catch { throw 'o pedido de administrador foi recusado' }
    Remove-Item $arq -ErrorAction SilentlyContinue
    Remove-Item $etapa -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $log) { $script:log += @(Get-Content $log) }
}

# ---------- SemOverlayNvidia: desliga a sobreposicao do NVIDIA App / GeForce Experience ----------
# Chave achada comparando antes/depois do botao do NVIDIA App (30/11/2026): NVSPCAPS IsShadowPlayEnabled e
# IsShadowPlayEnabledUser (REG_BINARY 4 bytes, 1 = ligada). So a chave nao basta: os nvcontainer da sessao do
# usuario guardam o valor em memoria e reabrem a sobreposicao; fechando-os, o servico os reabre ja sem ela.
$REGSEMNV = 'HKCU:\Software\OLGA\SemOverlayNvidia'
$NVSPCAPS = 'HKCU:\Software\NVIDIA Corporation\Global\ShadowPlay\NVSPCAPS'
function Restart-NvidiaUsuario {
    Get-CimInstance Win32_Process -Filter "Name='nvcontainer.exe'" -ErrorAction SilentlyContinue | ForEach-Object {
        $o = Invoke-CimMethod -InputObject $_ -MethodName GetOwner -ErrorAction SilentlyContinue
        if ($o -and $o.User -eq $env:USERNAME) { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    }
    Get-Process 'NVIDIA Overlay', 'nvsphelper64' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
function Install-SemOverlayNvidia {
    if (-not (Test-Path $NVSPCAPS)) { $script:log += 'SemOverlayNvidia: NVIDIA App/GeForce Experience nao encontrado; nada a fazer.'; return }
    $v = Get-ItemProperty $NVSPCAPS
    if (-not (Test-Path $REGSEMNV)) {
        New-Item -Path $REGSEMNV -Force | Out-Null
        foreach ($n in 'IsShadowPlayEnabled', 'IsShadowPlayEnabledUser') {
            $antes = $(if ($null -eq $v.$n) { 'ausente' } else { (@($v.$n) | ForEach-Object { $_ }) -join ',' })
            New-ItemProperty $REGSEMNV -Name $n -Value $antes -PropertyType String -Force | Out-Null
        }
    }
    foreach ($n in 'IsShadowPlayEnabled', 'IsShadowPlayEnabledUser') { Set-ItemProperty $NVSPCAPS -Name $n -Value ([byte[]](0, 0, 0, 0)) -Type Binary }
    Restart-NvidiaUsuario
    $script:log += 'SemOverlayNvidia: sobreposicao da NVIDIA desligada.'
}
function Uninstall-SemOverlayNvidia {
    if (Test-Path $REGSEMNV) {
        $ant = Get-ItemProperty $REGSEMNV
        foreach ($n in 'IsShadowPlayEnabled', 'IsShadowPlayEnabledUser') {
            $a = $ant.$n
            if ($a -eq 'ausente') { Remove-ItemProperty $NVSPCAPS -Name $n -ErrorAction SilentlyContinue }
            elseif ($a) { Set-ItemProperty $NVSPCAPS -Name $n -Value ([byte[]]($a -split ',' | ForEach-Object { [byte]$_ })) -Type Binary }
        }
        Remove-Item $REGSEMNV -Recurse -Force -ErrorAction SilentlyContinue
        Restart-NvidiaUsuario
    }
}

# ---------- PotPlayerOLGA: configuracoes do PotPlayer de referencia + logo OLGA ----------
# O PotPlayer guarda tudo em HKCU\Software\DAUM\PotPlayerMini64 e regrava ao fechar: sempre fechar antes.
# A logo so funciona pelo nome de um arquivo dentro de <PotPlayer>\Logos (caminho completo nao pega).
$REGPOT = 'HKCU:\Software\OLGA\PotPlayerOLGA'
$POTCHAVE = 'HKCU\Software\DAUM\PotPlayerMini64'
$POTSECOES = 'Settings|PanScanList|MainShortCutList|EqulizerList|ShaderCombineList|ShaderPostCombineList|PlayShortCutList|PlaySkipList|Override|Override_Settings|ExtCodec|OptionList'
function Find-PotPlayer {
    foreach ($d in "$env:ProgramFiles\DAUM\PotPlayer", "${env:ProgramFiles(x86)}\DAUM\PotPlayer") {
        if (Test-Path (Join-Path $d 'PotPlayerMini64.exe')) { return $d }
    }
    return $null
}
function Stop-PotPlayer {
    $p = Get-Process PotPlayerMini64, PotPlayer64 -ErrorAction SilentlyContinue
    if (-not $p) { return }
    $p | ForEach-Object { $_.CloseMainWindow() | Out-Null; $_.WaitForExit(8000) | Out-Null }
    Get-Process PotPlayerMini64, PotPlayer64 -ErrorAction SilentlyContinue | Stop-Process -Force
    $script:log += 'PotPlayerOLGA: PotPlayer fechado para aplicar as configuracoes.'
}
function Get-PotPlayerVersao {
    $u = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match 'PotPlayer' } | Select-Object -First 1
    if ($u) { return "$($u.DisplayVersion)" } else { return '' }
}
function Install-PotPlayerOLGA {
    $reg = Join-Path $origem 'PotPlayer\PotPlayer_OLGA.reg'
    $logo = Join-Path $origem 'PotPlayer\OLGA.png'
    if (-not (Test-Path $reg)) { throw 'falta PotPlayer\PotPlayer_OLGA.reg (rodar PotPlayer\exportar_config.ps1 no PC de referencia)' }
    # mesma versao do PC de referencia (PotPlayer\versao.txt, gravado pelo exportar_config.ps1):
    # versao diferente muda padroes e telas, e o .reg nao cobre isso
    $arqVer = Join-Path $origem 'PotPlayer\versao.txt'
    $verRef = if (Test-Path $arqVer) { (Get-Content $arqVer -TotalCount 1).Trim() } else { '' }
    $dir = Find-PotPlayer
    $verAqui = if ($dir) { Get-PotPlayerVersao } else { '' }
    if (-not $dir -or ($verRef -and $verAqui -ne $verRef)) {
        Stop-PotPlayer
        # 1o: o instalador do PC de referencia guardado no pacote (PotPlayer\PotPlayerSetup64.exe, so no Meu Drive,
        # fora do GitHub). O winget so baixa o "Latest" da Daum: --version antiga falha na conferencia do hash.
        $como = ''
        $setup = Join-Path $origem 'PotPlayer\PotPlayerSetup64.exe'
        if (Test-Path $setup) {
            $tmpSetup = Join-Path $env:TEMP 'OLGA_PotPlayerSetup64.exe'
            Copy-Item $setup $tmpSetup -Force
            try { Start-Process $tmpSetup -ArgumentList '/S' -Verb RunAs -Wait | Out-Null; $como = 'instalador do pacote' }
            catch { $script:log += 'PotPlayerOLGA: instalacao do PotPlayer recusada (administrador).' }
            Remove-Item $tmpSetup -ErrorAction SilentlyContinue
            $dir = Find-PotPlayer
        }
        if ((-not $dir -or ($verRef -and (Get-PotPlayerVersao) -ne $verRef)) -and (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
            $wa = @('install', '--id', 'Daum.PotPlayer', '-e', '--silent', '--force', '--accept-package-agreements', '--accept-source-agreements')
            if ($verRef) { $wa += @('--version', $verRef) }
            & winget.exe @wa | Out-Null
            $dir = Find-PotPlayer
            $como = 'winget'
        }
        if (-not $dir) { throw 'PotPlayer nao esta instalado e nao foi possivel instalar (instalar a mao e repetir)' }
        $verAgora = Get-PotPlayerVersao
        if ($verRef -and $verAgora -ne $verRef) { $script:log += "PotPlayerOLGA: ATENCAO versao $verAgora, referencia $verRef (nao trocou)." }
        else { $script:log += "PotPlayerOLGA: PotPlayer $verAgora instalado ($como; antes: $(if ($verAqui) { $verAqui } else { 'nenhum' }))." }
    }
    Stop-PotPlayer
    if (-not (Test-Path $REGPOT)) {
        New-Item -Path $REGPOT -Force | Out-Null
        New-Item -ItemType Directory -Force $dest | Out-Null
        $bk = Join-Path $dest 'PotPlayer_antes_OLGA.reg'
        & reg.exe export $POTCHAVE $bk /y 2>$null | Out-Null
        Set-ItemProperty $REGPOT -Name 'Backup' -Value $(if ($LASTEXITCODE -eq 0) { $bk } else { 'ausente' })
    }
    # O PotPlayer so grava o que difere do padrao: importar por cima deixaria as opcoes antigas deste PC
    # que no PC de referencia estao no padrao. Limpa as secoes do pacote antes, menos os valores deste PC.
    # FullScreenMonitor = numero do monitor da tela cheia: depende das telas de cada PC
    $proprios = @('AudioRen', 'AudioVolume', 'FullScreenMonitor', 'LastConfigPage', 'LastPlayListName', 'LastCheckDays', 'Info1', 'Info6', 'Info7')
    foreach ($s in $POTSECOES -split '\|') {
        $k = "HKCU:\Software\DAUM\PotPlayerMini64\$s"
        if (-not (Test-Path $k)) { continue }
        foreach ($n in (Get-Item $k).GetValueNames()) {
            if ($proprios -notcontains $n) { Remove-ItemProperty -Path $k -Name $n -ErrorAction SilentlyContinue }
        }
    }
    & reg.exe import $reg 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'o reg import das configuracoes falhou' }
    # logo: Arquivos de Programas -> administrador; copia antes para uma pasta local (o elevado pode nao ver o Drive)
    $alvo = Join-Path $dir 'Logos\OLGA.png'
    if ((Test-Path $logo) -and (-not (Test-Path $alvo) -or (Get-FileHash $alvo).Hash -ne (Get-FileHash $logo).Hash)) {
        $tmp = Join-Path $env:TEMP 'OLGA_potplayer_logo.png'
        Copy-Item $logo $tmp -Force
        if (-not (Invoke-RegAdmin "copy /y `"$tmp`" `"$alvo`"")) { $script:log += 'PotPlayerOLGA: logo NAO copiada (pedido de administrador recusado); o PotPlayer mostra a logo padrao.' }
        Remove-Item $tmp -ErrorAction SilentlyContinue
    }
    Set-ItemProperty $REGPOT -Name 'Instalado' -Value (Get-Date -Format 'dd/MM/yyyy HH:mm')
    $script:log += 'PotPlayerOLGA: configuracoes OLGA aplicadas.'
}
function Uninstall-PotPlayerOLGA {
    if (-not (Test-Path $REGPOT)) { return }
    Stop-PotPlayer
    $bk = (Get-ItemProperty $REGPOT -Name 'Backup' -ErrorAction SilentlyContinue).Backup
    # devolve so as secoes que o pacote mexe (o historico de agora fica)
    foreach ($s in $POTSECOES -split '\|') { & reg.exe delete "$POTCHAVE\$s" /f 2>$null | Out-Null }
    if ($bk -and $bk -ne 'ausente' -and (Test-Path $bk)) {
        $saida = New-Object System.Collections.Generic.List[string]
        $saida.Add('Windows Registry Editor Version 5.00')
        $dentro = $false
        foreach ($l in [IO.File]::ReadAllLines($bk, [Text.Encoding]::Unicode)) {
            if ($l -match '^\[') { $dentro = $l -match "PotPlayerMini64\\($POTSECOES)\]$" }
            if ($dentro) { $saida.Add($l) }
        }
        $tmp = Join-Path $env:TEMP 'olga_potplayer_volta.reg'
        [IO.File]::WriteAllLines($tmp, $saida, [Text.Encoding]::Unicode)
        & reg.exe import $tmp 2>$null | Out-Null
        Remove-Item $tmp -ErrorAction SilentlyContinue
        $script:log += 'PotPlayerOLGA: configuracoes anteriores do PotPlayer devolvidas.'
    }
    Remove-Item $REGPOT -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------- ModoSessao: UAC sem escurecer as telas durante a sessao ----------
# A area de trabalho segura do UAC escurece/congela todas as telas (o video no projetor parava). Com o modo
# sessao ligado, PromptOnSecureDesktop=0; desligar devolve. Gravar no HKLM exige administrador e o modo liga
# sozinho com o player em tela cheia (um UAC ali congelaria o video): a tarefa OLGA_SessaoUAC e criada aqui,
# com UMA confirmacao, e roda elevada e sem janela (S4U) quando o ModoSessao pede. O script vai codificado
# na propria tarefa (nada em C:\Scripts, que qualquer programa do usuario pode alterar) e so aceita
# UACPedido = sessao|normal e UACAnterior = 0|1.
$TAREFAUAC = 'OLGA_SessaoUAC'
$SCRIPTUAC = @'
$r = 'HKCU:\Software\OLGA\ModoSessao'
$p = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
$q = (Get-ItemProperty $r -Name UACPedido -ErrorAction SilentlyContinue).UACPedido
$atual = (Get-ItemProperty $p -Name PromptOnSecureDesktop -ErrorAction SilentlyContinue).PromptOnSecureDesktop
if ($null -eq $atual) { $atual = 1 }
if ($q -eq 'sessao') {
    if ($atual -ne 0) {
        Set-ItemProperty $r -Name UACAnterior -Value ([string][int]$atual)
        Set-ItemProperty $p -Name PromptOnSecureDesktop -Value 0 -Type DWord
    }
} elseif ($q -eq 'normal') {
    $a = (Get-ItemProperty $r -Name UACAnterior -ErrorAction SilentlyContinue).UACAnterior
    if ($a -eq '0' -or $a -eq '1') { Set-ItemProperty $p -Name PromptOnSecureDesktop -Value ([int]$a) -Type DWord }
    Remove-ItemProperty $r -Name UACAnterior -ErrorAction SilentlyContinue
} else { exit 1 }
Set-ItemProperty $r -Name UACFeito -Value $q
'@
function Invoke-TarefaUACAdmin([bool]$criar) {
    $usuario = "$env:USERDOMAIN\$env:USERNAME"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($SCRIPTUAC))
    if ($criar) {
        $passos = @"
`$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc'
`$pr = New-ScheduledTaskPrincipal -UserId '$usuario' -LogonType S4U -RunLevel Highest
`$st = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1) -MultipleInstances Queue
Register-ScheduledTask -TaskName '$TAREFAUAC' -Action `$a -Principal `$pr -Settings `$st -Force | Out-Null
"@
    } else {
        $passos = "Unregister-ScheduledTask -TaskName '$TAREFAUAC' -Confirm:`$false -ErrorAction SilentlyContinue"
    }
    $encP = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($passos))
    try {
        $p = Start-Process powershell.exe -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-EncodedCommand', $encP -Verb RunAs -Wait -PassThru -ErrorAction Stop
        return ($p.ExitCode -eq 0)
    } catch { return $false }
}
function Test-TarefaUAC { & schtasks.exe /query /tn $TAREFAUAC 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) }
function Install-SessaoUAC {
    if (Test-TarefaUAC) { return }
    if ((Invoke-TarefaUACAdmin $true) -and (Test-TarefaUAC)) { $script:log += 'ModoSessao: tarefa OLGA_SessaoUAC criada (pedido de administrador sem escurecer as telas durante a sessao).' }
    else { $script:log += 'ModoSessao: tarefa OLGA_SessaoUAC NAO criada (pedido de administrador recusado); durante a sessao o UAC continua escurecendo as telas.' }
}
function Uninstall-SessaoUAC {
    if (-not (Test-TarefaUAC)) { return }
    if (-not (Invoke-TarefaUACAdmin $false)) { $script:log += 'ModoSessao: a tarefa OLGA_SessaoUAC ficou (precisa de administrador para apagar).' }
}

function Install-Item([string]$nome) {
    if ($nome -eq 'PotPlayerOLGA') { Install-PotPlayerOLGA; return }
    if ($nome -eq 'SemOverlayNvidia') { Install-SemOverlayNvidia; return }
    if ($nome -eq 'IconesVisiveis') { Install-IconesVisiveis; return }
    if ($nome -eq 'Monitor') { Invoke-MonitorAdmin $true; return }
    if ($nome -eq 'BarraLimpa') { Install-BarraLimpa; return }
    if ($nome -eq 'DetalhesPastas') { Install-DetalhesPastas; return }
    if ($nome -eq 'MenuClassico') {
        if (-not (Test-Path "$REGCLASSICO\InprocServer32")) { $script:reiniciarExplorer = $true }
        New-Item -Path "$REGCLASSICO\InprocServer32" -Force | Out-Null
        Set-ItemProperty "$REGCLASSICO\InprocServer32" -Name '(default)' -Value ''
        return
    }
    if ($nome -eq 'EjetarMenu') {
        Copy-Arquivos 'EjetarDisco'
        New-Item -Path "$REGMENU\command" -Force | Out-Null
        Set-ItemProperty $REGMENU -Name 'MUIVerb' -Value 'Ejetar disco (OLGA)'
        New-ItemProperty $REGMENU -Name 'Icon' -Value '%SystemRoot%\System32\hotplug.dll,0' -PropertyType ExpandString -Force | Out-Null
        Set-ItemProperty "$REGMENU\command" -Name '(default)' -Value "wscript.exe `"$(Join-Path $dest 'EjetarDisco.vbs')`" `"%1`""
        return
    }
    Stop-Icone $nome   # a versao aberta segura o mutex: fecha para abrir a nova
    Copy-Arquivos $nome
    $sh = New-Object -ComObject WScript.Shell
    $lnk = $sh.CreateShortcut((Join-Path $startup "$nome.lnk"))
    $lnk.TargetPath = Join-Path $dest "$nome.vbs"
    $lnk.WorkingDirectory = $dest
    $lnk.Save()
    Start-Process wscript.exe -ArgumentList "`"$(Join-Path $dest "$nome.vbs")`""
    if ($nome -eq 'Lixeira') { Set-LixeiraNaAreaDeTrabalho $false }
    # a trava do mouse agora faz parte do ModoSessao: remove o icone TravaMouse antigo, se existir
    if ($nome -eq 'ModoSessao' -and (Test-Path (Join-Path $startup 'TravaMouse.lnk'))) { Uninstall-Item 'TravaMouse'; $script:log += 'TravaMouse antigo removido (agora esta no menu do ModoSessao).' }
    if ($nome -eq 'ModoSessao') { Install-SessaoUAC }
}

function Uninstall-Item([string]$nome) {
    if ($nome -eq 'PotPlayerOLGA') { Uninstall-PotPlayerOLGA; return }
    if ($nome -eq 'SemOverlayNvidia') { Uninstall-SemOverlayNvidia; return }
    if ($nome -eq 'IconesVisiveis') { Uninstall-IconesVisiveis; return }
    if ($nome -eq 'Monitor') { Invoke-MonitorAdmin $false; return }
    if ($nome -eq 'BarraLimpa') { Uninstall-BarraLimpa; return }
    if ($nome -eq 'DetalhesPastas') { Uninstall-DetalhesPastas; return }
    if ($nome -eq 'MenuClassico') {
        Remove-Item $REGCLASSICO -Recurse -Force -ErrorAction SilentlyContinue
        $script:reiniciarExplorer = $true
        return
    }
    if ($nome -eq 'EjetarMenu') {
        Remove-Item $REGMENU -Recurse -Force -ErrorAction SilentlyContinue
        if (-not (Test-Instalado 'EjetarDisco')) { Remove-Item "$dest\EjetarDisco.ps1", "$dest\EjetarDisco.vbs" -Force -ErrorAction SilentlyContinue }
        return
    }
    Stop-Icone $nome
    # ModoSessao fechado a forca com o modo ligado: devolve plano de energia, protecao de tela e Nao perturbe
    if ($nome -eq 'ModoSessao' -and (Test-Path "$dest\ModoSessao.ps1")) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$dest\ModoSessao.ps1" -Restaurar
    }
    if ($nome -eq 'ModoSessao') { Uninstall-SessaoUAC }
    if ($nome -eq 'Lixeira') { Set-LixeiraNaAreaDeTrabalho $true }
    if ($nome -eq 'IconesDesktop') { Show-IconesDesktop }
    Remove-Item (Join-Path $startup "$nome.lnk") -Force -ErrorAction SilentlyContinue
    # o EjetarDisco continua sendo usado pelo item do clique direito
    if (-not ($nome -eq 'EjetarDisco' -and (Test-Path $REGMENU))) {
        Remove-Item "$dest\$nome.ps1", "$dest\$nome.vbs" -Force -ErrorAction SilentlyContinue
    }
}

if ($Estado) {
    $lista = foreach ($c in $CATALOGO) {
        [pscustomobject]@{ Nome = $c.Nome; Titulo = $c.Titulo; Instalado = [bool](Test-Instalado $c.Nome)
            Icone = ($COMICONE -contains $c.Nome); Relogio = [bool](Test-NoRelogio $c.Nome) }
    }
    [Console]::Out.Write((ConvertTo-Json @($lista) -Compress))
    exit 0
}

# ---------- o que fazer ----------
$nomes = @($CATALOGO | ForEach-Object { $_.Nome })
$instalar = @(); $remover = @($Remover)   # $remover e $Remover sao a mesma variavel (PowerShell ignora maiusculas)
$avisoObrig = $null
$relogio = @{}   # Nome -> $true (no relogio) / $false (so na Barra OLGA)
$SoNaBarra = @($SoNaBarra | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$NoRelogio = @($NoRelogio | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$interativo = -not ($Itens -or $Todos -or $Remover -or $SoNaBarra -or $NoRelogio)

if (-not $interativo) {
    $Itens = @($Itens | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
    $Remover = @($Remover | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
    foreach ($n in @($Itens) + @($Remover)) { if ($nomes -notcontains $n) { Write-Host "Nome desconhecido: $n (validos: $($nomes -join ', '))"; exit 1 } }
    foreach ($n in @($SoNaBarra) + @($NoRelogio)) { if ($COMICONE -notcontains $n) { Write-Host "Sem icone de bandeja: $n (validos: $($COMICONE -join ', '))"; exit 1 } }
    $instalar = $(if ($Todos) { $nomes } else { $Itens })
    $remover = $Remover
    foreach ($n in $SoNaBarra) { $relogio[$n] = $false }
    foreach ($n in $NoRelogio) { $relogio[$n] = $true }
} else {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $primeira = -not ($nomes | Where-Object { Test-Instalado $_ })
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Alternadores OLGA - instalar'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'; $f.Font = New-Object System.Drawing.Font 'Segoe UI', 9
    $LARG = 640
    # a lista rola quando nao cabe na tela (os botoes ficam sempre a vista)
    $altLista = 52 * $CATALOGO.Count
    $maxLista = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Height - 190
    if ($altLista -gt $maxLista) { $altLista = $maxLista }
    $f.ClientSize = New-Object System.Drawing.Size $LARG, (100 + $altLista)
    $topo = New-Object System.Windows.Forms.Label
    $topo.Text = "Marque os icones que quer neste PC. Desmarcar um que ja esta instalado desinstala.`n" +
        "'Na bandeja': o icone fica na bandeja do sistema (ao lado do relogio). Desmarcado: so na Barra OLGA."
    $topo.SetBounds(14, 10, $LARG - 25, 36)
    $f.Controls.Add($topo)
    $lista = New-Object System.Windows.Forms.Panel
    $lista.SetBounds(0, 50, $LARG, $altLista); $lista.AutoScroll = $true
    $f.Controls.Add($lista)
    $caixas = @{}; $caixasRel = @{}
    $y = 2
    foreach ($c in $CATALOGO) {
        $inst = Test-Instalado $c.Nome
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Text = $c.Titulo + $(if ($inst) { '   (instalado)' } else { '' })
        $cb.Font = New-Object System.Drawing.Font 'Segoe UI', 9, ([System.Drawing.FontStyle]::Bold)
        $cb.Checked = $(if ($primeira) { $c.Padrao } else { $inst })
        $cb.SetBounds(16, $y, 500, 22)
        $d = New-Object System.Windows.Forms.Label
        $d.Text = $c.Desc; $d.ForeColor = [System.Drawing.Color]::DimGray
        $d.SetBounds(34, $y + 22, 570, 20)
        $lista.Controls.Add($cb); $lista.Controls.Add($d)
        $caixas[$c.Nome] = $cb
        if ($c.Nome -eq 'BarraOLGA') { $cb.Checked = $true; $cb.Enabled = $false }
        if ($c.Nome -eq 'BarraOLGA' -or $COMICONE -contains $c.Nome) {
            $cr = New-Object System.Windows.Forms.CheckBox
            $cr.Text = 'na bandeja'
            $cr.SetBounds(522, $y, 95, 22)
            if ($c.Nome -eq 'BarraOLGA') { $cr.Checked = $true; $cr.Enabled = $false }
            else {
                $cr.Checked = Test-NoRelogio $c.Nome
                $cr.Enabled = $cb.Checked
                # sem o icone instalado, a caixa do relogio nao vale
                $cb.Tag = $cr
                $cb.add_CheckedChanged({ param($s, $a) $s.Tag.Enabled = $s.Checked })
                $caixasRel[$c.Nome] = $cr
            }
            $lista.Controls.Add($cr)
        }
        $y += 52
    }
    $yb = 50 + $altLista + 12
    $todosRel = New-Object System.Windows.Forms.LinkLabel
    $todosRel.Text = 'Todos na bandeja'; $todosRel.SetBounds(16, $yb + 6, 110, 20)
    $todosRel.add_LinkClicked({ foreach ($x in $caixasRel.Values) { $x.Checked = $true } })
    $nenhumRel = New-Object System.Windows.Forms.LinkLabel
    $nenhumRel.Text = 'Todos so na barra'; $nenhumRel.SetBounds(130, $yb + 6, 120, 20)
    $nenhumRel.add_LinkClicked({ foreach ($x in $caixasRel.Values) { $x.Checked = $false } })
    $f.Controls.Add($todosRel); $f.Controls.Add($nenhumRel)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Aplicar'; $ok.SetBounds($LARG - 204, $yb, 90, 28); $ok.DialogResult = 'OK'
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancelar'; $cancel.SetBounds($LARG - 104, $yb, 90, 28); $cancel.DialogResult = 'Cancel'
    $f.Controls.Add($ok); $f.Controls.Add($cancel)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel
    if ($f.ShowDialog() -ne 'OK') { exit }
    foreach ($c in $CATALOGO) {
        if ($caixas[$c.Nome].Checked) { $instalar += $c.Nome }
        elseif (Test-Instalado $c.Nome) { $remover += $c.Nome }
    }
    foreach ($n in $caixasRel.Keys) { if ($caixas[$n].Checked) { $relogio[$n] = [bool]$caixasRel[$n].Checked } }
}

# Barra OLGA obrigatoria: entra junto com qualquer icone e so sai se nao sobrar nenhum icone
$ficam = @($COMICONE | Where-Object { ($instalar -contains $_) -or ((Test-Instalado $_) -and ($remover -notcontains $_)) })
if ($remover -contains 'BarraOLGA' -and $ficam) {
    $remover = @($remover | Where-Object { $_ -ne 'BarraOLGA' })
    $avisoObrig = "Barra OLGA nao removida: e obrigatoria enquanto houver icones OLGA ($($ficam -join ', '))."
}
if ($ficam -and $instalar -notcontains 'BarraOLGA' -and -not (Test-Instalado 'BarraOLGA') -and $remover -notcontains 'BarraOLGA') {
    $instalar += 'BarraOLGA'
}

# ---------- aplicar ----------
$log = @()
if ($avisoObrig) { $log += $avisoObrig }
$reiniciarBarra = $false
# na ordem do catalogo (IconesVisiveis por ultimo, com os icones ja abertos)
$instalar = @($nomes | Where-Object { $instalar -contains $_ })
foreach ($n in $remover) {
    try { Uninstall-Item $n; $log += "Removido: $n" } catch { $log += "ERRO ao remover ${n}: $($_.Exception.Message)" }
}
foreach ($n in $instalar) {
    try { Install-Item $n; $log += "Instalado: $n" } catch { $log += "ERRO ao instalar ${n}: $($_.Exception.Message)" }
}
# icones no relogio ou so na Barra OLGA: o BarraCliente de cada icone le em ~1 s (nao precisa reiniciar)
foreach ($n in $relogio.Keys) {
    try {
        $antes = Test-NoRelogio $n
        Set-NoRelogio $n $relogio[$n]
        if ($antes -ne $relogio[$n]) { $log += $(if ($relogio[$n]) { "Na bandeja do sistema: $n" } else { "So na Barra OLGA: $n" }) }
    } catch { $log += "ERRO ao gravar bandeja/barra de ${n}: $($_.Exception.Message)" }
}
if ($reiniciarExplorer -and $WIN11) {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    $log += 'Explorador reiniciado para aplicar o menu do clique direito.'
}
if ($reiniciarBarra -and -not ($reiniciarExplorer -and $WIN11)) {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    $log += 'Explorador reiniciado para aplicar a barra de tarefas.'
}
if (-not $log) { $log = @('Nada mudou.') }
# guarda de onde o instalador foi rodado: o menu "..." da Barra OLGA o encontra por aqui
try {
    New-Item -Path 'HKCU:\Software\OLGA\Alternadores' -Force | Out-Null
    Set-ItemProperty 'HKCU:\Software\OLGA\Alternadores' -Name 'Origem' -Value $origem
} catch { }
if ($instalar -contains 'TelaScope') { $log += ''; $log += 'TelaScope: precisa da resolucao personalizada 1920x804 no painel da placa de video.' }
if ($instalar -contains 'EjetarMenu' -and $WIN11 -and -not (Test-Instalado 'MenuClassico')) { $log += ''; $log += 'Ejetar no clique direito: sem o Menu classico, no Windows 11 fica em "Mostrar mais opcoes".' }
$log += ''; $log += 'Se algum icone nao aparecer, ver a setinha ^ da bandeja (icones ocultos).'
$log | ForEach-Object { Write-Host $_ }
if ($ArquivoLog) { try { $log | Set-Content -Path $ArquivoLog -Encoding UTF8 } catch { } }
if ($interativo) { [void][System.Windows.Forms.MessageBox]::Show(($log -join "`n"), 'Alternadores OLGA', 'OK', 'Information') }
