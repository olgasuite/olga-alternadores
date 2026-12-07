# AlternarTela.ps1 - icone na bandeja (ao lado do relogio) para alternar a 2a tela
# Clique esquerdo: alterna Duplicar <-> Estender. Clique direito: menu.
# Usa SetDisplayConfig direto (o DisplaySwitch.exe mudou de parametros no Win11 24H2).
# Atalho global Ctrl+Alt+B: o mesmo que o clique (alterna Duplicar <-> Estender), com qualquer janela em foco;
# serve tambem de saida quando, duplicado, a tela preta ou outra janela cobre a tela principal.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# avisos pelo BarraCliente ([OlgaBarCliente]::Aviso): respeitam o icone 'so na Barra OLGA'
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1') } catch { }
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class AltTela {
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr handle);
    [DllImport("user32.dll")] public static extern int SetDisplayConfig(uint numPaths, IntPtr paths, uint numModes, IntPtr modes, uint flags);
    const uint SDC_APPLY = 0x80, SDC_TOPOLOGY_CLONE = 0x2, SDC_TOPOLOGY_EXTEND = 0x4;
    public static int Duplicar() { return SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SDC_APPLY | SDC_TOPOLOGY_CLONE); }
    public static int Estender() { return SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SDC_APPLY | SDC_TOPOLOGY_EXTEND); }
    // SM_CMONITORS: em modo duplicado o Windows enxerga 1 monitor so
    public static bool Estendida() { return GetSystemMetrics(80) >= 2; }
}
'@

Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
// atalho global (RegisterHotKey): funciona com qualquer janela em foco
public class OlgaAtalhoTela : NativeWindow {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    public event EventHandler Disparou;
    public bool Ok;
    public OlgaAtalhoTela(uint mods, uint vk) {
        CreateHandle(new CreateParams());
        Ok = RegisterHotKey(Handle, 1, mods | 0x4000, vk);   // 0x4000 = NOREPEAT
    }
    public void Soltar() { try { UnregisterHotKey(Handle, 1); DestroyHandle(); } catch { } }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && Disparou != null) { try { Disparou(this, EventArgs.Empty); } catch { } return; }
        base.WndProc(ref m);
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_AlternarTela')
if (-not $mutex.WaitOne(0)) { exit }

$script:hIcone = [IntPtr]::Zero
$script:estado = $null

function New-Icone([bool]$estendida) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 2
    $azul = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(0, 120, 215))
    $laranja = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 140, 0))
    if ($estendida) {
        # duas telas lado a lado
        $r1 = New-Object System.Drawing.Rectangle 1, 7, 14, 13
        $r2 = New-Object System.Drawing.Rectangle 17, 7, 14, 13
    } else {
        # duas telas sobrepostas (mesma imagem)
        $r1 = New-Object System.Drawing.Rectangle 2, 3, 19, 15
        $r2 = New-Object System.Drawing.Rectangle 11, 13, 19, 15
    }
    $g.FillRectangle($azul, $r1); $g.DrawRectangle($pen, $r1)
    $g.FillRectangle($laranja, $r2); $g.DrawRectangle($pen, $r2)
    if ($estendida) { $g.FillRectangle([System.Drawing.Brushes]::White, 12, 25, 8, 3) }
    $g.Dispose()
    $h = $bmp.GetHicon()
    $bmp.Dispose()
    return $h
}

function Update-Icone {
    $est = [AltTela]::Estendida()
    if ($est -eq $script:estado) { return }
    $script:estado = $est
    $h = New-Icone $est
    $tray.Icon = [System.Drawing.Icon]::FromHandle($h)
    if ($script:hIcone -ne [IntPtr]::Zero) { [void][AltTela]::DestroyIcon($script:hIcone) }
    $script:hIcone = $h
    if ($est) { $tray.Text = 'Tela: ESTENDIDA (clique ou Ctrl+Alt+B: duplicar)' }
    else { $tray.Text = 'Tela: DUPLICADA (clique ou Ctrl+Alt+B: estender)' }
    $miDup.Checked = -not $est
    $miEst.Checked = $est
}

function Set-Modo([bool]$estender) {
    if ($estender) { $r = [AltTela]::Estender() } else { $r = [AltTela]::Duplicar() }
    if ($r -ne 0) {
        [OlgaBarCliente]::Aviso($tray, 3000, 'Alternar tela', "O Windows recusou a mudanca (codigo $r). A 2a tela esta ligada?", 'Warning')
    }
    $script:estado = $null
    Update-Icone
}

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miDup = $menu.Items.Add('Duplicar')
$miEst = $menu.Items.Add('Estender')
[void]$menu.Items.Add('-')
$miAt = $menu.Items.Add('Ctrl+Alt+B alterna as duas'); $miAt.Enabled = $false
[void]$menu.Items.Add('-')
$miCfg = $menu.Items.Add('Configuracoes de video do Windows...')
$miDup.add_Click({ Set-Modo $false })
$miEst.add_Click({ Set-Modo $true })
$miCfg.add_Click({ Start-Process 'ms-settings:display' })
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Set-Modo (-not [AltTela]::Estendida()) }
})

Update-Icone
$tray.Visible = $true

# acompanha mudancas feitas por fora (Win+P, cabo desligado etc.)
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.add_Tick({ Update-Icone })
$timer.Start()

# Ctrl+Alt+B: alterna Duplicar <-> Estender (igual ao clique no icone)
$atalho = New-Object OlgaAtalhoTela(3, 0x42)   # 1 = Alt, 2 = Ctrl; 0x42 = B
$atalho.add_Disparou({ Set-Modo (-not [AltTela]::Estendida()) })
if (-not $atalho.Ok) { [OlgaBarCliente]::Aviso($tray, 4000, 'Alternar tela', 'O atalho Ctrl+Alt+B esta em uso por outro programa.', 'Warning') }

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'AlternarTela', 10) } catch { }

[System.Windows.Forms.Application]::Run()

$timer.Stop()
$atalho.Soltar()
$tray.Dispose()
if ($script:hIcone -ne [IntPtr]::Zero) { [void][AltTela]::DestroyIcon($script:hIcone) }
$mutex.ReleaseMutex()
