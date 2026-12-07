# Programas.ps1 - icone na bandeja (ao lado do relogio) para o "Adicionar ou remover programas" do Windows
# Clique esquerdo: abre Configuracoes > Aplicativos instalados (Win10 e Win11).
# Clique direito: menu com Aplicativos instalados, Programas e Recursos (Painel de Controle antigo),
# Aplicativos da inicializacao e Recursos opcionais. Sem "Sair" (remover pela Barra OLGA "..." ou o instalador).
# Tambem aparece na Barra OLGA (BarraCliente). Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_Programas')
if (-not $mutex.WaitOne(0)) { exit }

# icone: quatro quadradinhos azuis (aplicativos), o de cima a direita em laranja e solto (adicionar/remover)
function New-IconeProgramas {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $azul = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(0, 120, 215))
    $g.FillRectangle($azul, 2, 2, 12, 12)
    $g.FillRectangle($azul, 2, 17, 12, 12)
    $g.FillRectangle($azul, 17, 17, 12, 12)
    $lar = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 140, 0)), 3
    $g.DrawRectangle($lar, 19, 2, 10, 10)
    $azul.Dispose(); $lar.Dispose(); $g.Dispose()
    $h = $bmp.GetHicon(); $bmp.Dispose()
    return $h
}

function Open-Uri([string]$uri, [string]$reserva) {
    try { Start-Process $uri -ErrorAction Stop }
    catch { if ($reserva) { Start-Process control.exe $reserva } }
}
function Open-Aplicativos { Open-Uri 'ms-settings:appsfeatures' 'appwiz.cpl' }

[System.Windows.Forms.Application]::EnableVisualStyles()
$hIcone = New-IconeProgramas
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.Icon]::FromHandle($hIcone)
$tray.Text = 'Adicionar ou remover programas'

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miApps = $menu.Items.Add('Aplicativos instalados (adicionar ou remover)')
$miApps.Font = New-Object System.Drawing.Font $miApps.Font, ([System.Drawing.FontStyle]::Bold)
$miApps.add_Click({ Open-Aplicativos })
$miCpl = $menu.Items.Add('Programas e Recursos (Painel de Controle)')
$miCpl.add_Click({ Start-Process control.exe 'appwiz.cpl' })
[void]$menu.Items.Add('-')
$miIni = $menu.Items.Add('Aplicativos que abrem com o Windows')
$miIni.add_Click({ Open-Uri 'ms-settings:startupapps' $null })
$miOpc = $menu.Items.Add('Recursos opcionais do Windows')
$miOpc.add_Click({ Open-Uri 'ms-settings:optionalfeatures' 'appwiz.cpl' })
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Open-Aplicativos }
})
$tray.Visible = $true

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'Programas', 85) } catch { }

[System.Windows.Forms.Application]::Run()

$tray.Visible = $false
$tray.Dispose()
Add-Type -Name OlgaProgDI -Namespace '' -MemberDefinition '[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);'
[void][OlgaProgDI]::DestroyIcon($hIcone)
$mutex.ReleaseMutex()
