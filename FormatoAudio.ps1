# FormatoAudio.ps1 - mostra e forca o formato da saida padrao (o de "Propriedades > Avancado" do painel de som)
# Icone: a taxa em kHz ("48", "44", "96") em fundo verde se bate com o esperado (48 kHz e os canais do
# "Esperado"), ambar se nao. Dica: saida, taxa/bits e canais.
# Menu: formatos 44.1/16, 48/16, 48/24 e 96/24 (atual marcado); "Esperado:" 5.1/7.1/Estereo/Qualquer;
# "Manter 48 kHz/24 bits" (reaplica a cada 5 s se o driver ou uma reconexao HDMI mudar); "Configurar
# alto-falantes..." (mmsys.cpl). A configuracao de alto-falantes (5.1/estereo) nao tem API publica: o icone
# so avisa (ambar e balao) quando os canais nao batem com o "Esperado".
# Troca pelo IPolicyConfig (o mesmo do painel de som): copia o WAVEFORMATEXTENSIBLE atual (canais e
# mascara), muda taxa e bits, confere com IAudioClient.IsFormatSupported em modo exclusivo (24 bits: tenta
# conteiner de 24 e depois 32 com 24 validos) e grava com SetDeviceFormat (mix em float32).
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# avisos pelo BarraCliente ([OlgaBarCliente]::Aviso): respeitam o icone 'so na Barra OLGA'
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1') } catch { }
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)] public struct FaPROPERTYKEY { public Guid fmtid; public int pid; }
[StructLayout(LayoutKind.Sequential)] public struct FaPROPVARIANT { public short vt; public short r1, r2, r3; public IntPtr p; public int p2; }
[Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IFaProps { int GetCount(out int c); int GetAt(int i, out FaPROPERTYKEY k); int GetValue(ref FaPROPERTYKEY k, out FaPROPVARIANT v); }
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IFaEnum { int EnumAudioEndpoints(int f, int m, out IntPtr c); int GetDefaultAudioEndpoint(int f, int r, out IFaDisp d); }
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class FaEnumCo { }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IFaDisp {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int a, out IFaProps ps);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
}
[Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IFaCliente {
    int Initialize(); int GetBufferSize(); int GetStreamLatency(); int GetCurrentPadding();
    [PreserveSig] int IsFormatSupported(int modo, IntPtr fmt, IntPtr maisProximo);
}
[Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IFaPolicy {
    [PreserveSig] int GetMixFormat([MarshalAs(UnmanagedType.LPWStr)] string id, out IntPtr f);
    [PreserveSig] int GetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, int padrao, out IntPtr f);
    [PreserveSig] int ResetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id);
    [PreserveSig] int SetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr disp, IntPtr mix);
}
[ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class FaPolicyCo { }

public class FaInfo { public string Id = "", Nome = ""; public int Taxa, Bits, Validos, Canais; public uint Mascara; }

public static class OlgaFormato {
    [DllImport("ole32.dll")] static extern void CoTaskMemFree(IntPtr p);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref FaPROPVARIANT v);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
    static readonly Guid PCM = new Guid("00000001-0000-0010-8000-00aa00389b71");
    static readonly Guid FLOAT = new Guid("00000003-0000-0010-8000-00aa00389b71");

    static IFaDisp Padrao() {
        IFaDisp d;
        if (((IFaEnum)(new FaEnumCo())).GetDefaultAudioEndpoint(0, 0, out d) != 0) return null;
        return d;
    }

    // formato do dispositivo (o de "Propriedades > Avancado")
    public static FaInfo Ler() {
        var d = Padrao(); if (d == null) return null;
        var f = new FaInfo();
        d.GetId(out f.Id);
        try {
            IFaProps ps; d.OpenPropertyStore(0, out ps);
            var k = new FaPROPERTYKEY(); k.fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"); k.pid = 14;
            FaPROPVARIANT v; ps.GetValue(ref k, out v); f.Nome = Marshal.PtrToStringUni(v.p) ?? ""; PropVariantClear(ref v);
        } catch { }
        IntPtr p;
        if (((IFaPolicy)(new FaPolicyCo())).GetDeviceFormat(f.Id, 0, out p) != 0 || p == IntPtr.Zero) return null;
        try {
            int tag = (ushort)Marshal.ReadInt16(p, 0);
            f.Canais = (ushort)Marshal.ReadInt16(p, 2); f.Taxa = Marshal.ReadInt32(p, 4);
            f.Bits = (ushort)Marshal.ReadInt16(p, 14); f.Validos = f.Bits;
            if (tag == 0xFFFE) { f.Validos = (ushort)Marshal.ReadInt16(p, 18); f.Mascara = (uint)Marshal.ReadInt32(p, 20); }
            else f.Mascara = f.Canais == 2 ? 0x3u : f.Canais == 6 ? 0x3Fu : f.Canais == 8 ? 0x63Fu : 0u;
        } finally { CoTaskMemFree(p); }
        return f;
    }

    static IntPtr Wfex(int canais, int taxa, int bits, int validos, uint mascara, Guid sub) {
        IntPtr p = Marshal.AllocCoTaskMem(40);
        Marshal.WriteInt16(p, 0, unchecked((short)0xFFFE)); Marshal.WriteInt16(p, 2, (short)canais);
        Marshal.WriteInt32(p, 4, taxa); Marshal.WriteInt32(p, 8, taxa * canais * bits / 8);
        Marshal.WriteInt16(p, 12, (short)(canais * bits / 8)); Marshal.WriteInt16(p, 14, (short)bits);
        Marshal.WriteInt16(p, 16, 22); Marshal.WriteInt16(p, 18, (short)validos); Marshal.WriteInt32(p, 20, (int)mascara);
        byte[] g = sub.ToByteArray(); Marshal.Copy(g, 0, new IntPtr(p.ToInt64() + 24), 16);
        return p;
    }

    // troca taxa/bits mantendo canais e mascara; devolve "" se deu certo, senao o motivo
    public static string Definir(int taxa, int bits) {
        var atual = Ler(); if (atual == null) return "sem saida de audio";
        var d = Padrao(); object o; Guid iid = typeof(IFaCliente).GUID;
        if (d == null || d.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) return "nao consegui abrir a saida";
        var cli = (IFaCliente)o;
        // 24 bits: primeiro conteiner de 24; se o driver nao aceitar, conteiner de 32 com 24 validos
        int[][] tentativas = bits == 24 ? new[] { new[] { 24, 24 }, new[] { 32, 24 } } : new[] { new[] { bits, bits } };
        foreach (var t in tentativas) {
            IntPtr disp = Wfex(atual.Canais, taxa, t[0], t[1], atual.Mascara, PCM);
            IntPtr mix = Wfex(atual.Canais, taxa, 32, 32, atual.Mascara, FLOAT);
            try {
                if (cli.IsFormatSupported(1, disp, IntPtr.Zero) != 0) continue;   // AUDCLNT_SHAREMODE_EXCLUSIVE
                int r = ((IFaPolicy)(new FaPolicyCo())).SetDeviceFormat(atual.Id, disp, mix);
                if (r != 0) return "o Windows recusou (codigo 0x" + r.ToString("X8") + ")";
                return "";
            } finally { Marshal.FreeCoTaskMem(disp); Marshal.FreeCoTaskMem(mix); }
        }
        return "esta saida nao aceita " + (taxa / 1000.0).ToString("0.#") + " kHz / " + bits + " bits";
    }

    public static string Canais(FaInfo f) {
        if (f == null) return "-";
        if (f.Canais == 1) return "Mono";
        if (f.Canais == 2) return "Estereo";
        if (f.Canais == 6) return "5.1";
        if (f.Canais == 8) return "7.1";
        return f.Canais + " canais";
    }

    // icone: fundo transparente, taxa em preto (laranja escuro se nao confere) e "kHz" pequeno ao lado
    static FontFamily Familia() {
        foreach (FontFamily x in new System.Drawing.Text.InstalledFontCollection().Families)
            if (x.Name == "Bahnschrift SemiBold Condensed") return x;
        return new FontFamily("Arial");
    }
    // texto encaixado (pelo contorno real) no retangulo
    static GraphicsPath Encaixar(string t, FontFamily fam, RectangleF r) {
        var path = new GraphicsPath();
        path.AddString(t, fam, (int)FontStyle.Bold, 100, new PointF(0, 0), StringFormat.GenericTypographic);
        var bd = path.GetBounds();
        float esc = Math.Min(r.Width / bd.Width, r.Height / bd.Height);
        using (var m = new Matrix()) {
            m.Translate(r.X, r.Y + (r.Height - bd.Height * esc) / 2);
            m.Scale(esc, esc); m.Translate(-bd.X, -bd.Y);
            path.Transform(m);
        }
        return path;
    }
    public static IntPtr Icone(string texto, bool ok, int s) {
        using (var bmp = new Bitmap(s, s)) {
            using (var g = Graphics.FromImage(bmp)) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);
                var fam = Familia();
                // laranja OLGA (aparece na barra escura e na clara); vermelho se o formato nao confere
                Color cor = ok ? Color.FromArgb(255, 140, 0) : Color.FromArgb(230, 40, 40);
                // numero ocupa ~56% da largura (3 digitos: 66%); "kHz" no resto, na linha de base do numero
                float fr = texto.Length >= 3 ? 0.66f : 0.56f;
                float alt = s * 0.72f, topo = (s - alt) / 2;
                using (var pn = Encaixar(texto, fam, new RectangleF(0, topo, s * fr - 1, alt))) {
                    var bn = pn.GetBounds();
                    using (var b = new SolidBrush(cor)) g.FillPath(b, pn);
                    float xk = bn.Right + Math.Max(0.5f, s / 32f);
                    using (var pk = Encaixar("kHz", fam, new RectangleF(xk, bn.Top, s - xk, bn.Height * 0.62f))) {
                        var bk = pk.GetBounds();
                        using (var m = new Matrix()) { m.Translate(0, bn.Bottom - bk.Bottom); pk.Transform(m); }
                        using (var b = new SolidBrush(cor)) g.FillPath(b, pk);
                    }
                }
            }
            return bmp.GetHicon();
        }
    }
    static GraphicsPath Arred(Rectangle r, int raio) {
        var p = new GraphicsPath(); int d = raio * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_FormatoAudio')
try { $temMutex = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $temMutex = $true }
if (-not $temMutex) { exit }

$REG = 'HKCU:\Software\OLGA\FormatoAudio'
function Get-Reg([string]$n, $p) { $v = (Get-ItemProperty $REG -Name $n -ErrorAction SilentlyContinue).$n; if ($null -eq $v) { $p } else { $v } }
function Set-Reg([string]$n, $v) { if (-not (Test-Path $REG)) { New-Item -Path $REG -Force | Out-Null }; Set-ItemProperty $REG -Name $n -Value ([string]$v) }

$FORMATOS = @(@(44100, 16), @(48000, 16), @(48000, 24), @(96000, 24))
$ESPERADOS = @(@('6', '5.1'), @('8', '7.1'), @('2', 'Estereo'), @('0', 'Qualquer'))
$script:hIcone = [IntPtr]::Zero
$script:chave = ''
$script:avisado = ''

function Get-Khz([int]$t) { if ($t % 1000 -eq 0) { [string]($t / 1000) } else { ([math]::Floor($t / 1000)).ToString() } }

# confere: 48 kHz e os canais do "Esperado"
function Get-Problemas($f) {
    $p = @()
    if (-not $f) { return @('sem saida de audio') }
    if ($f.Taxa -ne 48000) { $p += "taxa $([math]::Round($f.Taxa / 1000.0, 1)) kHz (esperado 48)" }
    $esp = [int](Get-Reg 'Esperado' '0')
    if ($esp -gt 0 -and $f.Canais -ne $esp) { $p += "$([OlgaFormato]::Canais($f)) (esperado $(($ESPERADOS | Where-Object { $_[0] -eq [string]$esp })[1]))" }
    return $p
}

function Update-Icone([bool]$forcar = $false) {
    $f = [OlgaFormato]::Ler()
    $prob = @(Get-Problemas $f)
    $txt = $(if ($f) { Get-Khz $f.Taxa } else { '-' })
    $s = [math]::Max(16, [System.Windows.Forms.SystemInformation]::SmallIconSize.Width)
    $chave = "$txt|$($prob.Count)|$s|" + $(if ($f) { "$($f.Validos)|$($f.Canais)|$($f.Nome)" })
    if ($chave -eq $script:chave -and -not $forcar) { return }
    $script:chave = $chave
    $h = [OlgaFormato]::Icone($txt, ($prob.Count -eq 0), $s)
    $tray.Icon = [System.Drawing.Icon]::FromHandle($h)
    if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaFormato]::DestroyIcon($script:hIcone) }
    $script:hIcone = $h
    $d = $(if ($f) { "Audio: $([math]::Round($f.Taxa / 1000.0, 1)) kHz $($f.Validos) bits, $([OlgaFormato]::Canais($f)) ($($f.Nome))" } else { 'Audio: sem saida' })
    if ($d.Length -gt 63) { $d = $d.Substring(0, 60) + '...' }
    $tray.Text = $d
    # aviso so quando muda o problema (nao a cada leitura)
    $av = ($prob -join '; ')
    if ($av -and $av -ne $script:avisado) { [OlgaBarCliente]::Aviso($tray, 3000, 'Formato de audio', 'Nao confere: ' + $av + '.', 'Warning') }
    $script:avisado = $av
}

function Set-Formato([int]$taxa, [int]$bits, [bool]$silencioso = $false) {
    $r = [OlgaFormato]::Definir($taxa, $bits)
    if ($r) { if (-not $silencioso) { [OlgaBarCliente]::Aviso($tray, 3000, 'Formato de audio', "Nao troquei: $r.", 'Warning') }; return $false }
    if (-not $silencioso) { [OlgaBarCliente]::Aviso($tray, 1500, 'Formato de audio', "$([math]::Round($taxa / 1000.0, 1)) kHz / $bits bits", 'Info') }
    Update-Icone $true
    return $true
}

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
[void]$menu.Items.Add('...')
$menu.add_Opening({
    $menu.Items.Clear()
    $f = [OlgaFormato]::Ler()
    $cab = $menu.Items.Add($(if ($f) { "$($f.Nome): $([OlgaFormato]::Canais($f))" } else { 'Sem saida de audio' })); $cab.Enabled = $false
    foreach ($x in $FORMATOS) {
        $mi = $menu.Items.Add("$([math]::Round($x[0] / 1000.0, 1)) kHz / $($x[1]) bits" + $(if ($x[0] -eq 48000 -and $x[1] -eq 24) { '  (cinema)' } else { '' }))
        $mi.Tag = $x
        $mi.Checked = $f -and $f.Taxa -eq $x[0] -and $f.Validos -eq $x[1]
        $mi.add_Click({ param($s, $a) [void](Set-Formato $s.Tag[0] $s.Tag[1]) })
    }
    [void]$menu.Items.Add('-')
    $me = New-Object System.Windows.Forms.ToolStripMenuItem 'Esperado:'
    foreach ($x in $ESPERADOS) {
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem $x[1]; $mi.Tag = $x[0]
        $mi.Checked = (Get-Reg 'Esperado' '0') -eq $x[0]
        $mi.add_Click({ param($s, $a) Set-Reg 'Esperado' $s.Tag; $script:avisado = ''; Update-Icone $true })
        [void]$me.DropDownItems.Add($mi)
    }
    [void]$menu.Items.Add($me)
    $mm = $menu.Items.Add('Manter 48 kHz / 24 bits'); $mm.Checked = (Get-Reg 'Manter' '0') -eq '1'
    $mm.ToolTipText = 'Reaplica a cada 5 s se o driver ou uma reconexao HDMI mudar o formato'
    $mm.add_Click({ $novo = (Get-Reg 'Manter' '0') -ne '1'; Set-Reg 'Manter' $(if ($novo) { 1 } else { 0 }); if ($novo) { [void](Set-Formato 48000 24) } })
    $mc = $menu.Items.Add('Configurar alto-falantes...')
    $mc.add_Click({ Start-Process rundll32.exe 'shell32.dll,Control_RunDLL mmsys.cpl,,0' })
})
$tray.ContextMenuStrip = $menu
# clique esquerdo: abre o mesmo menu (o formato se escolhe nele)
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        # clique vindo da Barra OLGA: menu para baixo (senao subia para a tela de cima)
        if (('OlgaBarCliente' -as [type]) -and [OlgaBarCliente]::VindoDaBarra) { [OlgaBarCliente]::MenuAbaixo($tray); return }
        $m = $tray.GetType().GetMethod('ShowContextMenu', [Reflection.BindingFlags]'NonPublic,Instance'); $m.Invoke($tray, $null)
    }
})
$tray.Icon = [System.Drawing.SystemIcons]::Information
$tray.Visible = $true
Update-Icone $true

# 2 s: acompanha troca de saida/formato; "Manter 48/24" reaplica a cada 5 s
$script:volta = 0
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.add_Tick({
    Update-Icone
    $script:volta++
    if ((Get-Reg 'Manter' '0') -eq '1' -and ($script:volta % 3) -eq 0) {
        $f = [OlgaFormato]::Ler()
        if ($f -and ($f.Taxa -ne 48000 -or $f.Validos -ne 24)) {
            if (Set-Formato 48000 24 $true) { [OlgaBarCliente]::Aviso($tray, 2000, 'Formato de audio', 'Voltou para 48 kHz / 24 bits.', 'Info') }
        }
    }
})
$timer.Start()

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'FormatoAudio', 25) } catch { }

[System.Windows.Forms.Application]::Run()

$timer.Stop()
$tray.Dispose()
if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaFormato]::DestroyIcon($script:hIcone) }
$mutex.ReleaseMutex()
