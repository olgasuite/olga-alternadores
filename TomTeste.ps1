# TomTeste.ps1 - pink noise num canal de cada vez, para conferir o roteamento da sala (junto com o VUMeter)
# Le o formato da saida padrao (GetMixFormat: taxa, canais, mascara) e gera em memoria um WAV com os MESMOS
# canais/mascara/taxa (assim o Windows nao remixa; toca pelo waveOut, que aceita o formato multicanal): ~4 s de pink noise (filtro de Paul Kellett) so no canal
# escolhido, silencio nos outros, tocando em loop sem emenda. Nivel -20 dBFS RMS (referencia de cinema:
# 85 dBC por canal de tela) ou -30 dBFS. O LFE recebe pink noise em passa-baixa (~120 Hz), no mesmo RMS.
# Clique: proximo canal (L > R > C > LFE > Ls > Rs > parado). Menu: cada canal, ciclo automatico (3 s por
# canal, uma volta), nivel -20/-30 e Parar. Para sozinho se a saida padrao mudar.
# Sinal (menu): pink noise ou VOZ (channel ID): uma voz (Windows, de preferencia pt-BR) diz o nome do
# canal ("Esquerdo", "Centro", "Surround direito"...) so naquele canal, repetindo; no LFE, em vez de voz,
# tres pulsos de 50 Hz (voz no subwoofer nao se entende). Pico da voz = nivel + 14 dB (-20 -> -6 dBFS).
# No ciclo automatico com voz, cada canal fica uma repeticao inteira.
# Icone: mapa das caixas da sala visto de cima (linha branca = tela; um ponto por canal); o canal tocando
# fica grande e laranja; parado, tudo cinza.
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# avisos pelo BarraCliente ([OlgaBarCliente]::Aviso): respeitam o icone 'so na Barra OLGA'
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1') } catch { }
Add-Type @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ITomEnum {
    int EnumAudioEndpoints(int flow, int mask, out IntPtr col);
    int GetDefaultAudioEndpoint(int flow, int role, out ITomDisp d);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class TomEnumCo { }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ITomDisp {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int a, out IntPtr ps);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
}
[Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ITomCliente {
    int Initialize(); int GetBufferSize(); int GetStreamLatency(); int GetCurrentPadding(); int IsFormatSupported();
    int GetMixFormat(out IntPtr fmt);
}
[Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ITomMedidor {
    int GetPeakValue(out float p);
    int GetMeteringChannelCount(out uint n);
    int GetChannelsPeakValues(uint n, [In, Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] v);
}

public class TomFormato { public string Id = ""; public int Taxa, Canais, Bits; public uint Mascara; public string[] Nomes = new string[0]; }

public static class OlgaTom {
    [DllImport("ole32.dll")] static extern void CoTaskMemFree(IntPtr p);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);

    static ITomDisp Padrao() {
        var en = (ITomEnum)(new TomEnumCo());
        ITomDisp d;
        if (en.GetDefaultAudioEndpoint(0, 0, out d) != 0) return null;
        return d;
    }

    // formato da saida padrao (o mesmo que o motor de audio do Windows usa para mixar)
    public static TomFormato Formato() {
        var f = new TomFormato();
        var d = Padrao(); if (d == null) return null;
        d.GetId(out f.Id);
        Guid iid = typeof(ITomCliente).GUID; object o;
        if (d.Activate(ref iid, 23, IntPtr.Zero, out o) != 0 || o == null) return null;
        IntPtr p;
        if (((ITomCliente)o).GetMixFormat(out p) != 0 || p == IntPtr.Zero) return null;
        try {
            int tag = (ushort)Marshal.ReadInt16(p, 0);
            f.Canais = (ushort)Marshal.ReadInt16(p, 2);
            f.Taxa = Marshal.ReadInt32(p, 4);
            f.Bits = (ushort)Marshal.ReadInt16(p, 14);
            if (tag == 0xFFFE) f.Mascara = (uint)Marshal.ReadInt32(p, 20);
            else f.Mascara = f.Canais == 1 ? 0x4u : f.Canais == 2 ? 0x3u : f.Canais == 6 ? 0x3Fu : f.Canais == 8 ? 0x63Fu : 0u;
        } finally { CoTaskMemFree(p); }
        f.Nomes = Nomes(f.Mascara, f.Canais);
        return f;
    }

    // nomes de cinema pela mascara (ordem dos canais = ordem crescente dos bits)
    public static string[] Nomes(uint m, int canais) {
        bool bl = (m & 0x30) != 0, sl = (m & 0x600) != 0;
        var r = new List<string>();
        for (int b = 0; b < 32 && r.Count < canais; b++) {
            uint bit = 1u << b;
            if ((m & bit) == 0) continue;
            string n;
            switch (bit) {
                case 0x1: n = "L"; break;
                case 0x2: n = "R"; break;
                case 0x4: n = "C"; break;
                case 0x8: n = "LFE"; break;
                case 0x10: n = sl ? "Lrs" : "Ls"; break;
                case 0x20: n = sl ? "Rrs" : "Rs"; break;
                case 0x40: n = "Lc"; break;
                case 0x80: n = "Rc"; break;
                case 0x100: n = "Cs"; break;
                case 0x200: n = bl ? "Lss" : "Ls"; break;
                case 0x400: n = bl ? "Rss" : "Rs"; break;
                default: n = "Ch" + (r.Count + 1); break;
            }
            r.Add(n);
        }
        while (r.Count < canais) r.Add("Ch" + (r.Count + 1));
        return r.ToArray();
    }

    // WAV PCM 16 bits WAVE_FORMAT_EXTENSIBLE: pink noise so no canal escolhido, RMS em dBFS, loop sem emenda
    public static byte[] Gerar(TomFormato f, int canal, double dbfs) {
        int taxa = f.Taxa, nc = f.Canais;
        int n = taxa * 4, fade = taxa / 2;
        var x = new double[n + fade];
        var rnd = new Random(1234 + canal);
        double b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
        for (int i = 0; i < x.Length; i++) {
            double w = rnd.NextDouble() * 2 - 1;
            b0 = 0.99886 * b0 + w * 0.0555179; b1 = 0.99332 * b1 + w * 0.0750759; b2 = 0.96900 * b2 + w * 0.1538520;
            b3 = 0.86650 * b3 + w * 0.3104856; b4 = 0.55000 * b4 + w * 0.5329522; b5 = -0.7616 * b5 - w * 0.0168980;
            x[i] = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362; b6 = w * 0.115926;
        }
        if (canal < f.Nomes.Length && f.Nomes[canal] == "LFE") {
            // passa-baixa de 2a ordem (Butterworth) em ~120 Hz, aplicado duas vezes
            for (int k = 0; k < 2; k++) {
                double w0 = 2 * Math.PI * 120 / taxa, cs = Math.Cos(w0), al = Math.Sin(w0) / (2 * 0.7071);
                double a0 = 1 + al, c0 = (1 - cs) / 2 / a0, c1 = (1 - cs) / a0, c2 = c0, d1 = -2 * cs / a0, d2 = (1 - al) / a0;
                double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
                for (int i = 0; i < x.Length; i++) {
                    double y = c0 * x[i] + c1 * x1 + c2 * x2 - d1 * y1 - d2 * y2;
                    x2 = x1; x1 = x[i]; y2 = y1; y1 = y; x[i] = y;
                }
            }
        }
        // loop sem emenda: o ultimo meio segundo e misturado ao comeco
        var s = new double[n];
        for (int i = 0; i < n; i++) s[i] = x[i];
        for (int i = 0; i < fade; i++) { double a = (double)i / fade; s[i] = x[i] * a + x[n + i] * (1 - a); }
        // RMS no alvo
        double soma = 0; for (int i = 0; i < n; i++) soma += s[i] * s[i];
        double rms = Math.Sqrt(soma / n), alvo = Math.Pow(10, dbfs / 20.0), g = rms > 0 ? alvo / rms : 0;
        // PCM 16 bits intercalado (o formato vai separado para o waveOut)
        var pcm = new byte[n * nc * 2];
        for (int i = 0; i < n; i++) {
            short v = (short)Math.Max(-32767, Math.Min(32767, Math.Round(s[i] * g * 32767)));
            int o = (i * nc + canal) * 2;
            pcm[o] = (byte)(v & 0xFF); pcm[o + 1] = (byte)((v >> 8) & 0xFF);
        }
        return pcm;
    }

    // CHANNEL ID: voz (PCM 16 bits mono na taxa da saida, ja sintetizada) so no canal escolhido, com silencio
    // em volta, em loop. Corta o silencio da sintese e normaliza o pico em (dbfs + 14). LFE: tres pulsos de 50 Hz.
    public static byte[] GerarVoz(TomFormato f, int canal, double dbfs, byte[] mono) {
        int taxa = f.Taxa, nc = f.Canais;
        double[] v;
        bool lfe = canal < f.Nomes.Length && f.Nomes[canal] == "LFE";
        if (lfe || mono == null || mono.Length < 4) {
            // 3 pulsos de 250 ms com rampas de 15 ms, 150 ms entre eles, RMS do pulso = dbfs
            int pul = taxa / 4, gap = taxa * 15 / 100, ramp = taxa * 15 / 1000;
            v = new double[3 * pul + 2 * gap];
            double a = Math.Pow(10, dbfs / 20.0) * Math.Sqrt(2);
            for (int k = 0; k < 3; k++)
                for (int i = 0; i < pul; i++) {
                    double env = Math.Min(1.0, Math.Min((double)i / ramp, (double)(pul - 1 - i) / ramp));
                    v[k * (pul + gap) + i] = a * env * Math.Sin(2 * Math.PI * 50 * i / taxa);
                }
        } else {
            int n = mono.Length / 2;
            var x = new double[n];
            double pico = 0;
            for (int i = 0; i < n; i++) { x[i] = (short)(mono[2 * i] | (mono[2 * i + 1] << 8)) / 32768.0; pico = Math.Max(pico, Math.Abs(x[i])); }
            if (pico <= 0) return Gerar(f, canal, dbfs);
            int ini = 0, fim = n - 1;
            while (ini < n && Math.Abs(x[ini]) < pico * 0.02) ini++;
            while (fim > ini && Math.Abs(x[fim]) < pico * 0.02) fim--;
            ini = Math.Max(0, ini - taxa / 50); fim = Math.Min(n - 1, fim + taxa / 20);
            double g = Math.Pow(10, (dbfs + 14) / 20.0) / pico;
            v = new double[fim - ini + 1];
            for (int i = 0; i < v.Length; i++) v[i] = x[ini + i] * g;
        }
        // 0,3 s de silencio, o sinal, e silencio ate completar (no minimo 2,5 s; ~1,2 s de pausa entre as falas)
        int antes = taxa * 3 / 10;
        int total = Math.Max(taxa * 5 / 2, antes + v.Length + taxa * 6 / 5);
        var pcm = new byte[total * nc * 2];
        for (int i = 0; i < v.Length; i++) {
            short s = (short)Math.Max(-32767, Math.Min(32767, Math.Round(v[i] * 32767)));
            int o = ((antes + i) * nc + canal) * 2;
            pcm[o] = (byte)(s & 0xFF); pcm[o + 1] = (byte)((s >> 8) & 0xFF);
        }
        return pcm;
    }

    // ---- reproducao em loop pelo waveOut (o SoundPlayer nao aceita WAVE_FORMAT_EXTENSIBLE) ----
    [StructLayout(LayoutKind.Sequential, Pack = 2)]
    struct WFEX {
        public ushort wFormatTag, nChannels; public uint nSamplesPerSec, nAvgBytesPerSec;
        public ushort nBlockAlign, wBitsPerSample, cbSize, wValidBitsPerSample; public uint dwChannelMask; public Guid SubFormat;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct WAVEHDR { public IntPtr lpData; public uint dwBufferLength, dwBytesRecorded; public IntPtr dwUser; public uint dwFlags, dwLoops; public IntPtr lpNext, reserved; }
    [DllImport("winmm.dll")] static extern int waveOutOpen(out IntPtr h, int dev, ref WFEX fmt, IntPtr cb, IntPtr inst, int flags);
    [DllImport("winmm.dll")] static extern int waveOutPrepareHeader(IntPtr h, IntPtr hdr, int tam);
    [DllImport("winmm.dll")] static extern int waveOutUnprepareHeader(IntPtr h, IntPtr hdr, int tam);
    [DllImport("winmm.dll")] static extern int waveOutWrite(IntPtr h, IntPtr hdr, int tam);
    [DllImport("winmm.dll")] static extern int waveOutReset(IntPtr h);
    [DllImport("winmm.dll")] static extern int waveOutClose(IntPtr h);
    static IntPtr hwo = IntPtr.Zero, dadosPtr = IntPtr.Zero, hdrPtr = IntPtr.Zero;

    // devolve 0 se tocou; senao o codigo de erro do waveOut
    public static int Tocar(TomFormato f, byte[] pcm) {
        Parar();
        var w = new WFEX();
        w.wFormatTag = 0xFFFE; w.nChannels = (ushort)f.Canais; w.nSamplesPerSec = (uint)f.Taxa;
        w.nBlockAlign = (ushort)(f.Canais * 2); w.nAvgBytesPerSec = (uint)(f.Taxa * f.Canais * 2);
        w.wBitsPerSample = 16; w.cbSize = 22; w.wValidBitsPerSample = 16; w.dwChannelMask = f.Mascara;
        w.SubFormat = new Guid("00000001-0000-0010-8000-00aa00389b71");
        int r = waveOutOpen(out hwo, -1, ref w, IntPtr.Zero, IntPtr.Zero, 0);   // WAVE_MAPPER = saida padrao
        if (r != 0) { hwo = IntPtr.Zero; return r; }
        dadosPtr = Marshal.AllocHGlobal(pcm.Length);
        Marshal.Copy(pcm, 0, dadosPtr, pcm.Length);
        var hdr = new WAVEHDR(); hdr.lpData = dadosPtr; hdr.dwBufferLength = (uint)pcm.Length;
        hdr.dwFlags = 0x4 | 0x8; hdr.dwLoops = 0x7FFFFFFF;   // WHDR_BEGINLOOP | WHDR_ENDLOOP: repete o buffer
        int tam = Marshal.SizeOf(typeof(WAVEHDR));
        hdrPtr = Marshal.AllocHGlobal(tam);
        Marshal.StructureToPtr(hdr, hdrPtr, false);
        r = waveOutPrepareHeader(hwo, hdrPtr, tam);
        if (r == 0) r = waveOutWrite(hwo, hdrPtr, tam);
        if (r != 0) Parar();
        return r;
    }
    public static void Parar() {
        int tam = Marshal.SizeOf(typeof(WAVEHDR));
        if (hwo != IntPtr.Zero) {
            waveOutReset(hwo);
            if (hdrPtr != IntPtr.Zero) waveOutUnprepareHeader(hwo, hdrPtr, tam);
            waveOutClose(hwo); hwo = IntPtr.Zero;
        }
        if (hdrPtr != IntPtr.Zero) { Marshal.FreeHGlobal(hdrPtr); hdrPtr = IntPtr.Zero; }
        if (dadosPtr != IntPtr.Zero) { Marshal.FreeHGlobal(dadosPtr); dadosPtr = IntPtr.Zero; }
    }

    // picos por canal da saida padrao (para conferir no teste)
    public static float[] Picos() {
        var d = Padrao(); if (d == null) return new float[0];
        Guid iid = typeof(ITomMedidor).GUID; object o;
        if (d.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) return new float[0];
        var m = (ITomMedidor)o; uint n; m.GetMeteringChannelCount(out n);
        var v = new float[n]; m.GetChannelsPeakValues(n, v); return v;
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_TomTeste')
try { $temMutex = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $temMutex = $true }
if (-not $temMutex) { exit }

$REG = 'HKCU:\Software\OLGA\TomTeste'
function Get-Reg([string]$n, $p) { $v = (Get-ItemProperty $REG -Name $n -ErrorAction SilentlyContinue).$n; if ($null -eq $v) { $p } else { $v } }
function Set-Reg([string]$n, $v) { if (-not (Test-Path $REG)) { New-Item -Path $REG -Force | Out-Null }; Set-ItemProperty $REG -Name $n -Value ([string]$v) }

$script:canal = -1          # -1 = parado
$script:fmt = $null
$script:ciclo = $false
$script:cicloT = Get-Date
$script:hIcone = [IntPtr]::Zero
$script:dur = 4.0

function Get-Nivel { [int](Get-Reg 'Nivel' '-20') }
function Get-Sinal { [string](Get-Reg 'Sinal' 'ruido') }   # 'ruido' (pink noise) ou 'voz' (channel ID)

# nome falado de cada canal (cinema)
$FALA = @{ 'L' = 'Esquerdo'; 'R' = 'Direito'; 'C' = 'Centro'; 'LFE' = 'Subwoofer'; 'Ls' = 'Surround esquerdo'; 'Rs' = 'Surround direito'
           'Lss' = 'Surround lateral esquerdo'; 'Rss' = 'Surround lateral direito'; 'Lrs' = 'Surround traseiro esquerdo'
           'Rrs' = 'Surround traseiro direito'; 'Lc' = 'Centro esquerdo'; 'Rc' = 'Centro direito'; 'Cs' = 'Surround central'; 'M' = 'Mono' }
$script:voz = $null
# fala o texto em memoria: PCM 16 bits mono na taxa pedida ($null se nao houver voz instalada)
function Get-Fala([string]$texto, [int]$taxa) {
    try {
        if (-not $script:voz) {
            Add-Type -AssemblyName System.Speech
            $script:voz = New-Object System.Speech.Synthesis.SpeechSynthesizer
            $pt = $script:voz.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq 'pt-BR' } | Select-Object -First 1
            if ($pt) { $script:voz.SelectVoice($pt.VoiceInfo.Name) }
            $script:voz.Rate = -1
        }
        $ms = New-Object System.IO.MemoryStream
        $fi = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo $taxa, ([System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen), ([System.Speech.AudioFormat.AudioChannel]::Mono)
        $script:voz.SetOutputToAudioStream($ms, $fi)
        $script:voz.Speak($texto)
        $script:voz.SetOutputToNull()
        return ,$ms.ToArray()
    } catch { return $null }
}

function Get-DescFormato($f) {
    if (-not $f) { return 'sem saida' }
    $tipo = switch ($f.Canais) { 1 { 'mono' } 2 { 'estereo' } 6 { '5.1' } 8 { '7.1' } default { "$($f.Canais) canais" } }
    return "$tipo, $([math]::Round($f.Taxa / 1000.0, 1)) kHz"
}

# icone = mapa das caixas da sala visto de cima: linha branca = tela; um ponto por canal na posicao dele;
# o canal tocando fica grande e laranja; os outros (e tudo, quando parado) ficam azuis
$POS = @{ 'L' = @(5, 10); 'C' = @(16, 8); 'R' = @(27, 10); 'LFE' = @(16, 17); 'Ls' = @(4, 26); 'Rs' = @(28, 26)
          'Lss' = @(3, 19); 'Rss' = @(29, 19); 'Lrs' = @(9, 28); 'Rrs' = @(23, 28); 'Lc' = @(10, 9); 'Rc' = @(22, 9); 'Cs' = @(16, 28) }
function New-Icone([string[]]$nomes, [int]$ativo) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $tela = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(230, 230, 230)), 2.5
    $g.DrawLine($tela, 4, 2, 28, 2); $tela.Dispose()
    if (-not $nomes -or $nomes.Count -eq 0) { $nomes = @('L', 'R') }
    if ($nomes.Count -eq 1) { $nomes = @('C') }
    $cin = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(0, 120, 215))  # azul dos outros icones
    $lar = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 140, 0))
    for ($i = 0; $i -lt $nomes.Count; $i++) {
        $p = $POS[$nomes[$i]]
        if (-not $p) { continue }
        if ($i -eq $ativo) { continue }
        if ($nomes[$i] -eq 'LFE') { $g.FillRectangle($cin, $p[0] - 3, $p[1] - 3, 6, 6) } else { $g.FillEllipse($cin, $p[0] - 3, $p[1] - 3, 6, 6) }
    }
    if ($ativo -ge 0 -and $ativo -lt $nomes.Count -and $POS[$nomes[$ativo]]) {
        $p = $POS[$nomes[$ativo]]
        $x = [math]::Min(31 - 11, [math]::Max(0, $p[0] - 6)); $y = [math]::Min(31 - 11, [math]::Max(0, $p[1] - 6))
        if ($nomes[$ativo] -eq 'LFE') { $g.FillRectangle($lar, $x, $y, 12, 12) } else { $g.FillEllipse($lar, $x, $y, 12, 12) }
    }
    $cin.Dispose(); $lar.Dispose(); $g.Dispose()
    $h = $bmp.GetHicon(); $bmp.Dispose()
    return $h
}

function Update-Icone {
    $nome = $(if ($script:canal -ge 0 -and $script:fmt) { $script:fmt.Nomes[$script:canal] } else { '' })
    $fi = $(if ($script:fmt) { $script:fmt } else { [OlgaTom]::Formato() })
    $h = New-Icone $(if ($fi) { $fi.Nomes } else { @() }) $script:canal
    $tray.Icon = [System.Drawing.Icon]::FromHandle($h)
    if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaTom]::DestroyIcon($script:hIcone) }
    $script:hIcone = $h
    $f = $(if ($script:fmt) { $script:fmt } else { [OlgaTom]::Formato() })
    $sinal = $(if ((Get-Sinal) -eq 'voz') { 'voz ' } else { '' })
    $t = $(if ($nome) { "TomTeste: $sinal$nome $(Get-Nivel) dBFS ($(Get-DescFormato $f))" + $(if ($script:ciclo) { ' ciclo' } else { '' }) } else { "TomTeste: parado, $(if ($sinal) { 'voz' } else { 'ruido' }) ($(Get-DescFormato $f))" })
    if ($t.Length -gt 63) { $t = $t.Substring(0, 60) + '...' }
    $tray.Text = $t
}

function Stop-Tom {
    [OlgaTom]::Parar()
    $script:canal = -1; $script:ciclo = $false
    Update-Icone
}

function Start-Tom([int]$c) {
    [OlgaTom]::Parar()
    $script:fmt = [OlgaTom]::Formato()
    if (-not $script:fmt -or $c -lt 0 -or $c -ge $script:fmt.Canais) { Stop-Tom; return }
    $r = -1
    try {
        if ((Get-Sinal) -eq 'voz') {
            $nm = $script:fmt.Nomes[$c]
            $texto = $(if ($FALA[$nm]) { $FALA[$nm] } else { 'Canal ' + ($c + 1) })
            $mono = $(if ($nm -eq 'LFE') { $null } else { Get-Fala $texto $script:fmt.Taxa })
            if ($nm -ne 'LFE' -and -not $mono) { [OlgaBarCliente]::Aviso($tray, 3000, 'TomTeste', 'Sem voz do Windows instalada: tocando pink noise.', 'Warning') }
            $pcm = $(if ($nm -ne 'LFE' -and -not $mono) { [OlgaTom]::Gerar($script:fmt, $c, (Get-Nivel)) } else { [OlgaTom]::GerarVoz($script:fmt, $c, (Get-Nivel), $mono) })
        } else {
            $pcm = [OlgaTom]::Gerar($script:fmt, $c, (Get-Nivel))
        }
        # duracao de uma volta do buffer (o ciclo com voz espera uma fala inteira)
        $script:dur = $pcm.Length / [double]($script:fmt.Taxa * $script:fmt.Canais * 2)
        $r = [OlgaTom]::Tocar($script:fmt, $pcm)
    } catch { $r = -1 }
    if ($r -ne 0) {
        [OlgaBarCliente]::Aviso($tray, 3000, 'TomTeste', "Nao consegui tocar nesta saida (codigo $r).", 'Warning')
        Stop-Tom; return
    }
    $script:canal = $c
    Update-Icone
}

function Step-Canal {
    $f = [OlgaTom]::Formato()
    if (-not $f) { [OlgaBarCliente]::Aviso($tray, 2000, 'TomTeste', 'Sem saida de audio.', 'Warning'); return }
    $script:ciclo = $false
    $prox = $script:canal + 1
    if ($prox -ge $f.Canais) { Stop-Tom } else { Start-Tom $prox }
}

# troca o sinal; se estiver tocando, recomeca no mesmo canal (e mantem o ciclo)
function Set-Sinal([string]$v) {
    Set-Reg 'Sinal' $v
    if ($script:canal -ge 0) { $c = $script:canal; $ci = $script:ciclo; Start-Tom $c; $script:ciclo = $ci; $script:cicloT = Get-Date }
    Update-Icone
}

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
[void]$menu.Items.Add('...')
$menu.add_Opening({
    $menu.Items.Clear()
    $f = [OlgaTom]::Formato()
    $cab = $menu.Items.Add('Saida: ' + (Get-DescFormato $f)); $cab.Enabled = $false
    if ($f) {
        for ($i = 0; $i -lt $f.Canais; $i++) {
            $mi = $menu.Items.Add($f.Nomes[$i]); $mi.Tag = $i
            $mi.Checked = ($script:canal -eq $i)
            $mi.add_Click({ param($s, $a) $script:ciclo = $false; Start-Tom ([int]$s.Tag) })
        }
    }
    [void]$menu.Items.Add('-')
    $mc = $menu.Items.Add('Ciclo automatico (3 s por canal)'); $mc.Checked = $script:ciclo
    $mc.add_Click({ if ($script:ciclo) { Stop-Tom } else { Start-Tom 0; $script:ciclo = $true; $script:cicloT = Get-Date; Update-Icone } })
    $m20 = $menu.Items.Add('Nivel -20 dBFS (referencia)'); $m20.Checked = (Get-Nivel) -eq -20
    $m20.add_Click({ Set-Reg 'Nivel' -20; if ($script:canal -ge 0) { $c = $script:canal; $ci = $script:ciclo; Start-Tom $c; $script:ciclo = $ci } })
    $m30 = $menu.Items.Add('Nivel -30 dBFS'); $m30.Checked = (Get-Nivel) -eq -30
    $m30.add_Click({ Set-Reg 'Nivel' -30; if ($script:canal -ge 0) { $c = $script:canal; $ci = $script:ciclo; Start-Tom $c; $script:ciclo = $ci } })
    [void]$menu.Items.Add('-')
    $mr = $menu.Items.Add('Sinal: pink noise'); $mr.Checked = (Get-Sinal) -ne 'voz'
    $mr.add_Click({ Set-Sinal 'ruido' })
    $mv = $menu.Items.Add('Sinal: voz (channel ID, diz o nome do canal)'); $mv.Checked = (Get-Sinal) -eq 'voz'
    $mv.add_Click({ Set-Sinal 'voz' })
    [void]$menu.Items.Add('-')
    $mp = $menu.Items.Add('Parar'); $mp.Enabled = $script:canal -ge 0
    $mp.add_Click({ Stop-Tom })
})
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Step-Canal }
})
Update-Icone
$tray.Visible = $true

# ciclo automatico e seguranca: saida padrao trocada -> para
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 500
$timer.add_Tick({
    if ($script:canal -lt 0) { return }
    $f = [OlgaTom]::Formato()
    if (-not $f -or -not $script:fmt -or $f.Id -ne $script:fmt.Id -or $f.Canais -ne $script:fmt.Canais) {
        Stop-Tom
        [OlgaBarCliente]::Aviso($tray, 2500, 'TomTeste', 'Parado: a saida de audio mudou.', 'Info')
        return
    }
    $passo = $(if ((Get-Sinal) -eq 'voz') { [math]::Max(2.5, $script:dur) } else { 3 })
    if ($script:ciclo -and ((Get-Date) - $script:cicloT).TotalSeconds -ge $passo) {
        $script:cicloT = Get-Date
        $prox = $script:canal + 1
        if ($prox -ge $script:fmt.Canais) { Stop-Tom } else { Start-Tom $prox; $script:ciclo = $true; Update-Icone }
    }
})
$timer.Start()

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'TomTeste', 35) } catch { }

[System.Windows.Forms.Application]::Run()

$timer.Stop()
Stop-Tom
$tray.Dispose()
if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaTom]::DestroyIcon($script:hIcone) }
$mutex.ReleaseMutex()
