# TelaPreta.ps1 - cobre a 2a tela (o projetor) com uma imagem fixa: preto entre sessoes ou padrao de teste
# Clique: abre/fecha a tela preta. Menu: conteudo (Preto, Logo OLGA, Framing, Barras de cor, Escala de cinza,
# Branco 100%, Cinza 18%), qual tela (padrao: a primeira que nao e a principal) e Fechar.
# Janela sem borda, sempre na frente, fora do Alt+Tab, nao rouba o foco, sem ponteiro em cima; ocupa o
# monitor inteiro e se reajusta se a resolucao mudar (ex.: TelaScope 1920x804). Esc (com foco nela) fecha.
# Fecha sozinha quando o DCP-o-matic Player ou o PotPlayer entra em tela cheia na mesma tela
# (senao o publico veria preto no lugar do filme).
# Framing no estilo dos TESTE_2K_FLAT/SCOPE: borda branca = limite da imagem, cantos coloridos, cruz,
# 5% amarelo / 10% ciano, grade, TOPO/BASE/ESQ/DIR, formato e resolucao reais da tela e relogio ao vivo.
# Logo: OLGA_logo.png ao lado deste script (se faltar, escreve "OLGA").
# Saidas quando a tela preta cobre a TELA PRINCIPAL (ex.: telas duplicadas -> uma tela so; bandeja e barra
# ficam por baixo): atalho global Ctrl+Alt+B (abre/fecha em qualquer situacao) e duplo clique na tela preta
# (so quando ela esta na principal; clique simples nao faz nada).
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class OlgaTela { public string Dev; public bool Principal; public Rectangle R; }

// atalho global (RegisterHotKey): funciona com qualquer janela em foco
public class OlgaAtalho : NativeWindow {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    public event EventHandler Disparou;
    public bool Ok;
    public OlgaAtalho(uint mods, uint vk) {
        CreateHandle(new CreateParams());
        Ok = RegisterHotKey(Handle, 1, mods | 0x4000, vk);   // 0x4000 = NOREPEAT
    }
    public void Soltar() { try { UnregisterHotKey(Handle, 1); DestroyHandle(); } catch { } }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && Disparou != null) { try { Disparou(this, EventArgs.Empty); } catch { } return; }
        base.WndProc(ref m);
    }
}

public class OlgaTelaForm : Form {
    public struct RECT { public int L, T, R, B; }
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT r, IntPtr l);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);

    public static void DpiAware() { SetProcessDPIAware(); }

    // monitores lidos AO VIVO (Screen.AllScreens fica em cache)
    public static List<OlgaTela> Telas() {
        var res = new List<OlgaTela>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate (IntPtr h, IntPtr dc, ref RECT rr, IntPtr l) {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(mi);
            if (GetMonitorInfo(h, ref mi)) {
                var t = new OlgaTela(); t.Dev = mi.szDevice; t.Principal = (mi.dwFlags & 1) != 0;
                t.R = new Rectangle(mi.rcMonitor.L, mi.rcMonitor.T, mi.rcMonitor.R - mi.rcMonitor.L, mi.rcMonitor.B - mi.rcMonitor.T);
                res.Add(t);
            }
            return true;
        }, IntPtr.Zero);
        return res;
    }

    // um player (pids) tem janela visivel exatamente do tamanho deste retangulo?
    public static bool PlayerTelaCheia(int[] pids, Rectangle alvo) {
        if (pids == null || pids.Length == 0) return false;
        bool achou = false;
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (Array.IndexOf(pids, (int)pid) < 0) return true;
            RECT r; GetWindowRect(h, out r);
            if (r.L == alvo.Left && r.T == alvo.Top && r.R == alvo.Right && r.B == alvo.Bottom) { achou = true; return false; }
            return true;
        }, IntPtr.Zero);
        return achou;
    }

    public string Conteudo = "Preto";
    public string TelaDev = "";
    Bitmap logo;
    Bitmap cache; string chaveCache = "";
    Cursor semPonteiro;
    bool saindo = false;
    public event EventHandler Fechou;

    public OlgaTelaForm(string arqLogo) {
        Text = "Tela preta (OLGA)";
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        BackColor = Color.Black;
        KeyPreview = true;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        try { if (File.Exists(arqLogo)) { using (var b = new Bitmap(arqLogo)) logo = Branco(b); } } catch { logo = null; }
        using (var bmp = new Bitmap(32, 32)) { bmp.MakeTransparent(); semPonteiro = new Cursor(bmp.GetHicon()); }
        Cursor = semPonteiro;
    }

    protected override CreateParams CreateParams {
        get { var cp = base.CreateParams; cp.ExStyle |= 0x80 | 0x08000000; return cp; }   // TOOLWINDOW | NOACTIVATE
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Escape) Fechar(); }
    // na tela principal (telas duplicadas etc.) o operador nao tem mais bandeja nem barra: duplo clique fecha
    protected override void OnMouseDoubleClick(MouseEventArgs e) {
        base.OnMouseDoubleClick(e);
        var t = Alvo();
        if (t != null && t.Principal) Fechar();
    }
    protected override void OnFormClosing(FormClosingEventArgs e) {
        if (!saindo && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Fechar(); return; }
        base.OnFormClosing(e);
    }
    public void Encerrar() { saindo = true; }

    // logo preta com transparencia -> branca
    static Bitmap Branco(Bitmap src) {
        var dst = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst)) {
            var cm = new ColorMatrix(new float[][] {
                new float[] {0, 0, 0, 0, 0}, new float[] {0, 0, 0, 0, 0}, new float[] {0, 0, 0, 0, 0},
                new float[] {0, 0, 0, 1, 0}, new float[] {1, 1, 1, 0, 1} });
            var ia = new ImageAttributes(); ia.SetColorMatrix(cm);
            g.DrawImage(src, new Rectangle(0, 0, src.Width, src.Height), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, ia);
        }
        return dst;
    }

    // tela alvo: a escolhida (por nome de dispositivo); senao a primeira nao principal; senao a principal
    public OlgaTela Alvo() {
        var ts = Telas();
        foreach (var t in ts) if (t.Dev == TelaDev) return t;
        foreach (var t in ts) if (!t.Principal) return t;
        foreach (var t in ts) if (t.Principal) return t;
        return ts.Count > 0 ? ts[0] : null;
    }

    public void Abrir(string conteudo) {
        Conteudo = conteudo;
        Ajustar();
        if (!Visible) Show();
        Invalidate();
    }
    public void Fechar() {
        if (!Visible) return;
        Hide();
        if (Fechou != null) Fechou(this, EventArgs.Empty);
    }

    // chamada a cada segundo: acompanha resolucao/posicao e atualiza o relogio do Framing
    public void Ajustar() {
        var t = Alvo();
        if (t == null) return;
        if (Bounds != t.R) Bounds = t.R;
        if (Visible && Conteudo == "Framing") Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e) {
        int W = ClientSize.Width, H = ClientSize.Height;
        if (W < 10 || H < 10) return;
        string chave = Conteudo + "|" + W + "x" + H;
        if (Conteudo == "Imagem") {
            long mt = 0; try { if (File.Exists(ImagemArquivo)) mt = File.GetLastWriteTimeUtc(ImagemArquivo).Ticks; } catch { }
            chave += "|" + ImagemArquivo + "|" + mt + "|" + ImagemPreencher;
        }
        if (chave != chaveCache || cache == null) {
            if (cache != null) cache.Dispose();
            cache = new Bitmap(W, H);
            using (var g = Graphics.FromImage(cache)) {
                if (Conteudo == "Imagem") DesenharImagem(g, W, H); else Desenhar(g, Conteudo, W, H, logo);
            }
            chaveCache = chave;
        }
        e.Graphics.DrawImageUnscaled(cache, 0, 0);
        if (Conteudo == "Framing") Relogio(e.Graphics, W, H);
    }

    // ---------- imagem personalizada do usuario ----------
    public string ImagemArquivo = "";
    public bool ImagemPreencher = false;   // false = imagem inteira (sobra em preto); true = cobre a tela e corta
    public void Redesenhar() { chaveCache = ""; Invalidate(); }
    void DesenharImagem(Graphics g, int W, int H) {
        g.Clear(Color.Black);
        Bitmap img = null;
        try {
            if (File.Exists(ImagemArquivo)) {
                // le pela memoria para nao prender o arquivo
                using (var fs = new FileStream(ImagemArquivo, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                using (var tmp = Image.FromStream(fs)) img = new Bitmap(tmp);
            }
        } catch { img = null; }
        if (img == null) {
            using (var f = new Font("Arial", Math.Max(14, H / 30f), FontStyle.Bold, GraphicsUnit.Pixel))
                Centro(g, "Imagem nao encontrada: escolha de novo no menu", f, Brushes.Gray, W / 2f, H / 2f - f.Height / 2f);
            return;
        }
        using (img) {
            float esc = ImagemPreencher ? Math.Max((float)W / img.Width, (float)H / img.Height) : Math.Min((float)W / img.Width, (float)H / img.Height);
            float w = img.Width * esc, h = img.Height * esc;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.DrawImage(img, (W - w) / 2, (H - h) / 2, w, h);
        }
    }

    // ---------- conteudos ----------
    static readonly Color[] D65 = { Color.FromArgb(255, 0, 0), Color.FromArgb(0, 255, 0), Color.FromArgb(0, 0, 255),
        Color.FromArgb(0, 255, 255), Color.FromArgb(255, 0, 255), Color.FromArgb(255, 255, 0), Color.FromArgb(240, 240, 240) };
    static readonly Color[] D55 = { Color.FromArgb(225, 40, 50), Color.FromArgb(60, 230, 110), Color.FromArgb(50, 50, 200),
        Color.FromArgb(70, 225, 210), Color.FromArgb(220, 70, 210), Color.FromArgb(220, 235, 70), Color.FromArgb(250, 236, 222) };
    static readonly string[] NOMES = { "RED", "GREEN", "BLUE", "CYAN", "MAGENTA", "YELLOW", "WHITE" };
    static readonly double[] CINZA1 = { 0.03, 0.063, 0.135, 0.254, 0.442, 0.695, 1.026, 1.442, 1.95, 2.557 };
    static readonly double[] CINZA2 = { 0.14, 0.75, 2.12, 4.45, 7.94, 12.74, 19.01, 26.89, 36.52, 48.02 };
    // cd/m2 do chart (48 = branco do cinema) -> valor de PC pela gama 2.6 do cinema
    static int Nivel(double cd) { return (int)Math.Round(255 * Math.Pow(Math.Max(0, cd) / 48.02, 1 / 2.6)); }

    public static void Desenhar(Graphics g, string c, int W, int H, Bitmap logo) {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        g.Clear(Color.Black);
        if (c == "Preto") return;
        if (c == "Branco") { g.Clear(Color.White); return; }
        if (c == "Cinza18") { g.Clear(Color.FromArgb(119, 119, 119)); return; }
        if (c == "Logo") { Logo(g, logo, W / 2f, H / 2f, H / 3f); return; }
        if (c == "Barras") { Barras(g, W, H); return; }
        if (c == "Cinzas") { Cinzas(g, W, H); return; }
        if (c == "Framing") { Framing(g, W, H, logo); return; }
    }

    static void Logo(Graphics g, Bitmap logo, float cx, float cy, float alt) {
        if (logo != null) {
            float larg = alt * logo.Width / logo.Height;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(logo, cx - larg / 2, cy - alt / 2, larg, alt);
        } else {
            using (var f = new Font("Century Gothic", alt * 0.8f, FontStyle.Regular, GraphicsUnit.Pixel))
                Centro(g, "OLGA", f, Brushes.White, cx, cy - alt / 2);
        }
    }

    static void Centro(Graphics g, string s, Font f, Brush b, float cx, float y) {
        var sz = g.MeasureString(s, f);
        g.DrawString(s, f, b, cx - sz.Width / 2, y);
    }

    // rotulo legivel: preto em fundo claro, branco em fundo escuro
    static Brush Contraste(Color c) { return (0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B) > 110 ? Brushes.Black : Brushes.White; }

    static void Barras(Graphics g, int W, int H) {
        float bw = W / 7f;
        using (var f = new Font("Arial", Math.Max(10, H / 40f), FontStyle.Bold, GraphicsUnit.Pixel)) {
            for (int i = 0; i < 7; i++) {
                using (var b = new SolidBrush(D65[i])) g.FillRectangle(b, i * bw, 0, bw + 1, H / 2f);
                using (var b = new SolidBrush(D55[i])) g.FillRectangle(b, i * bw, H / 2f, bw + 1, H / 2f + 1);
                Centro(g, NOMES[i], f, Contraste(D65[i]), i * bw + bw / 2, H / 2f - f.Height * 1.6f);
            }
            g.DrawString("D65/P3", f, Contraste(D65[0]), 8, 8);
            g.DrawString("D55", f, Contraste(D55[0]), 8, H / 2f + 8);
        }
    }

    static void Cinzas(Graphics g, int W, int H) {
        float bw = W / 10f;
        using (var f = new Font("Arial", Math.Max(10, H / 45f), FontStyle.Bold, GraphicsUnit.Pixel)) {
            for (int i = 0; i < 10; i++) {
                int v1 = Nivel(CINZA1[i]), v2 = Nivel(CINZA2[i]);
                using (var b = new SolidBrush(Color.FromArgb(v1, v1, v1))) g.FillRectangle(b, i * bw, 0, bw + 1, H / 2f);
                using (var b = new SolidBrush(Color.FromArgb(v2, v2, v2))) g.FillRectangle(b, i * bw, H / 2f, bw + 1, H / 2f + 1);
                Centro(g, CINZA1[i].ToString("0.###", System.Globalization.CultureInfo.InvariantCulture), f, Contraste(Color.FromArgb(v1, v1, v1)), i * bw + bw / 2, H / 2f - f.Height * 1.8f);
                Centro(g, CINZA2[i].ToString("0.##", System.Globalization.CultureInfo.InvariantCulture), f, Contraste(Color.FromArgb(v2, v2, v2)), i * bw + bw / 2, H - f.Height * 1.8f);
            }
            g.DrawString("cd/m2 (x=0.314, y=0.351)", f, Brushes.White, 8, 8);
        }
    }

    // estilo dos TESTE_2K_FLAT/SCOPE
    static void Framing(Graphics g, int W, int H, Bitmap logo) {
        float s = H / 1080f;
        g.Clear(Color.FromArgb(34, 34, 34));
        g.SmoothingMode = SmoothingMode.None;
        // grade
        int passo = Math.Max(20, (int)Math.Round(W / 20.0));
        using (var p = new Pen(Color.FromArgb(62, 62, 62), 1)) {
            for (int x = passo; x < W; x += passo) g.DrawLine(p, x, 0, x, H);
            for (int y = passo; y < H; y += passo) g.DrawLine(p, 0, y, W, y);
        }
        // 10% ciano e 5% amarelo
        int esp = Math.Max(2, (int)Math.Round(2 * s));
        using (var p = new Pen(Color.Cyan, esp)) g.DrawRectangle(p, W * 0.10f, H * 0.10f, W * 0.80f, H * 0.80f);
        using (var p = new Pen(Color.Yellow, esp)) g.DrawRectangle(p, W * 0.05f, H * 0.05f, W * 0.90f, H * 0.90f);
        // cruz vermelha no centro
        int cr = Math.Max(2, (int)Math.Round(3 * s));
        using (var b = new SolidBrush(Color.Red)) {
            g.FillRectangle(b, W / 2 - cr / 2, 0, cr, H);
            g.FillRectangle(b, 0, H / 2 - cr / 2, W, cr);
        }
        // borda branca = limite da imagem
        int bb = Math.Max(4, (int)Math.Round(6 * s));
        g.FillRectangle(Brushes.White, 0, 0, W, bb); g.FillRectangle(Brushes.White, 0, H - bb, W, bb);
        g.FillRectangle(Brushes.White, 0, 0, bb, H); g.FillRectangle(Brushes.White, W - bb, 0, bb, H);
        // cantos coloridos (mostram imagem espelhada/girada)
        int q = (int)Math.Round(60 * s);
        using (var b = new SolidBrush(Color.FromArgb(255, 0, 0))) g.FillRectangle(b, 0, 0, q, q);
        using (var b = new SolidBrush(Color.FromArgb(0, 128, 0))) g.FillRectangle(b, W - q, 0, q, q);
        using (var b = new SolidBrush(Color.FromArgb(0, 0, 255))) g.FillRectangle(b, 0, H - q, q, q);
        using (var b = new SolidBrush(Color.FromArgb(255, 0, 255))) g.FillRectangle(b, W - q, H - q, q, q);

        g.SmoothingMode = SmoothingMode.AntiAlias;
        using (var fb = new Font("Arial", 34 * s, FontStyle.Bold, GraphicsUnit.Pixel)) {
            Centro(g, "TOPO", fb, Brushes.White, W / 2f, 10 * s);
            Centro(g, "BASE", fb, Brushes.White, W / 2f, H - 12 * s - fb.Height);
            g.DrawString("ESQ", fb, Brushes.White, 80 * s, H / 2f - fb.Height - 14 * s);
            var sz = g.MeasureString("DIR", fb);
            g.DrawString("DIR", fb, Brushes.White, W - 80 * s - sz.Width, H / 2f - fb.Height - 14 * s);
        }
        // formato real da tela
        double ar = (double)W / H;
        string fmt = (ar >= 2.2 ? "SCOPE  " : "FLAT  ") + ar.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture);
        float yTit = H * 0.27f;
        if (logo != null) Logo(g, logo, W / 2f, yTit - 30 * s, 44 * s);
        using (var f = new Font("Arial", 72 * s, FontStyle.Bold, GraphicsUnit.Pixel)) Centro(g, fmt, f, Brushes.White, W / 2f, yTit);
        using (var f = new Font("Arial", 54 * s, FontStyle.Bold, GraphicsUnit.Pixel)) Centro(g, W + " x " + H, f, Brushes.White, W / 2f, yTit + 92 * s);
        using (var f = new Font("Arial", 30 * s, FontStyle.Bold, GraphicsUnit.Pixel)) {
            Centro(g, "BORDA BRANCA = LIMITE DA IMAGEM", f, Brushes.White, W / 2f, H * 0.61f);
            string a = "AMARELO 5%", c = "CIANO 10%", sp = "     ";
            var wa = g.MeasureString(a, f).Width; var ws = g.MeasureString(sp, f).Width; var wc = g.MeasureString(c, f).Width;
            float x0 = W / 2f - (wa + ws + wc) / 2;
            g.DrawString(a, f, Brushes.Yellow, x0, H * 0.61f + 42 * s);
            g.DrawString(c, f, Brushes.Cyan, x0 + wa + ws, H * 0.61f + 42 * s);
        }
    }

    // relogio ao vivo (no lugar do timecode dos videos): mostra que o PC nao travou
    static void Relogio(Graphics g, int W, int H) {
        float s = H / 1080f;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        using (var f = new Font("Arial", 40 * s, FontStyle.Bold, GraphicsUnit.Pixel)) {
            string t = DateTime.Now.ToString("HH:mm:ss");
            var sz = g.MeasureString(t, f);
            float y = H * 0.61f + 96 * s;
            using (var b = new SolidBrush(Color.FromArgb(34, 34, 34))) g.FillRectangle(b, W / 2f - sz.Width / 2 - 6, y, sz.Width + 12, sz.Height);
            using (var b = new SolidBrush(Color.Red)) g.FillRectangle(b, W / 2 - Math.Max(2, (int)Math.Round(3 * s)) / 2, y, Math.Max(2, (int)Math.Round(3 * s)), sz.Height);
            g.DrawString(t, f, Brushes.White, W / 2f - sz.Width / 2, y);
        }
    }
}
'@
[OlgaTelaForm]::DpiAware()

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_TelaPreta')
try { $temMutex = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $temMutex = $true }
if (-not $temMutex) { exit }

$REG = 'HKCU:\Software\OLGA\TelaPreta'
function Get-Reg([string]$n, $p) { $v = (Get-ItemProperty $REG -Name $n -ErrorAction SilentlyContinue).$n; if ($null -eq $v) { $p } else { $v } }
function Set-Reg([string]$n, $v) { if (-not (Test-Path $REG)) { New-Item -Path $REG -Force | Out-Null }; Set-ItemProperty $REG -Name $n -Value ([string]$v) }

$CONTEUDOS = @(
    @('Preto', 'Preto'), @('Logo', 'Logo OLGA'), @('Framing', 'OLGA Framing (limites, 5% e 10%)'),
    @('Barras', 'Barras de cor'), @('Cinzas', 'Escala de cinza'), @('Branco', 'Branco 100%'), @('Cinza18', 'Cinza 18%')
)
function Get-NomeConteudo($c) { if ($c -eq 'Imagem') { return 'minha imagem' }; foreach ($x in $CONTEUDOS) { if ($x[0] -eq $c) { return $x[1] } }; return $c }

$tela = New-Object OlgaTelaForm((Join-Path $PSScriptRoot 'OLGA_logo.png'))
$tela.TelaDev = Get-Reg 'Tela' ''
$tela.ImagemArquivo = Get-Reg 'ImagemArquivo' ''
$tela.ImagemPreencher = (Get-Reg 'ImagemPreencher' '0') -eq '1'

# imagem do usuario: copiada para uma pasta local (continua valendo se o HD/pendrive de origem sair)
$PASTA_IMG = Join-Path $env:LOCALAPPDATA 'OLGA\TelaPreta'
function Select-Imagem {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Tela preta: escolha a imagem'
    $dlg.Filter = 'Imagens (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif'
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $false }
    try {
        New-Item -ItemType Directory -Force $PASTA_IMG | Out-Null
        Get-ChildItem $PASTA_IMG -Filter 'minha_imagem.*' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        $destino = Join-Path $PASTA_IMG ('minha_imagem' + [IO.Path]::GetExtension($dlg.FileName).ToLower())
        Copy-Item $dlg.FileName $destino -Force
        $null = [System.Drawing.Image]::FromFile($destino).Dispose()   # confere se e imagem valida
    } catch {
        $tray.ShowBalloonTip(3000, 'Tela preta', 'Nao consegui usar esse arquivo como imagem.', 'Warning'); return $false
    }
    Set-Reg 'ImagemArquivo' $destino; Set-Reg 'ImagemOrigem' $dlg.FileName
    $tela.ImagemArquivo = $destino; $tela.Redesenhar()
    return $true
}
function Open-MinhaImagem {
    if (-not $tela.ImagemArquivo -or -not (Test-Path $tela.ImagemArquivo)) { if (-not (Select-Imagem)) { return } }
    Open-Tela 'Imagem'
}
$script:hIcone = [IntPtr]::Zero

function New-Icone([bool]$aberta) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.FillRectangle([System.Drawing.Brushes]::Black, 2, 5, 28, 21)
    $p = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 2
    $g.DrawRectangle($p, 2, 5, 28, 21); $p.Dispose()
    $g.FillRectangle([System.Drawing.Brushes]::White, 13, 26, 6, 3)
    if ($aberta) {
        $v = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(40, 210, 70))
        $g.FillEllipse($v, 20, 0, 12, 12); $v.Dispose()
    }
    $g.Dispose()
    $h = $bmp.GetHicon(); $bmp.Dispose()
    return $h
}

function Update-Icone {
    $h = New-Icone $tela.Visible
    $tray.Icon = [System.Drawing.Icon]::FromHandle($h)
    if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaTelaForm]::DestroyIcon($script:hIcone) }
    $script:hIcone = $h
    $alvo = $tela.Alvo()
    $onde = $(if ($alvo) { $(if ($alvo.Principal) { 'tela principal' } else { '2a tela' }) } else { 'sem tela' })
    $t = $(if ($tela.Visible) { 'Tela: ' + (Get-NomeConteudo $tela.Conteudo) + ' (' + $onde + ') Ctrl+Alt+B fecha' } else { 'Tela preta: fechada (clique ou Ctrl+Alt+B: preto na ' + $onde + ')' })
    if ($t.Length -gt 63) { $t = $t.Substring(0, 60) + '...' }
    $tray.Text = $t
}

function Open-Tela($c) { $tela.Abrir($c); Update-Icone }
function Close-Tela { $tela.Fechar(); Update-Icone }

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itensConteudo = @()
foreach ($x in $CONTEUDOS) {
    $mi = $menu.Items.Add($x[1]); $mi.Tag = $x[0]
    $mi.add_Click({ param($s, $a) Open-Tela $s.Tag })
    $itensConteudo += $mi
}
[void]$menu.Items.Add('-')
$miMinha = $menu.Items.Add('Minha imagem'); $miMinha.Tag = 'Imagem'
$miMinha.add_Click({ Open-MinhaImagem })
$itensConteudo += $miMinha
$miEscolher = $menu.Items.Add('Escolher minha imagem...')
$miEscolher.add_Click({ if (Select-Imagem) { Open-Tela 'Imagem' } })
$miPreencher = $menu.Items.Add('Preencher a tela (corta as bordas)')
$miPreencher.add_Click({
    $tela.ImagemPreencher = -not $tela.ImagemPreencher
    Set-Reg 'ImagemPreencher' $(if ($tela.ImagemPreencher) { 1 } else { 0 })
    $tela.Redesenhar()
})
[void]$menu.Items.Add('-')
$miTelas = New-Object System.Windows.Forms.ToolStripMenuItem 'Tela:'
[void]$miTelas.DropDownItems.Add('...')
[void]$menu.Items.Add($miTelas)
$miFechar = $menu.Items.Add('Fechar')
$miFechar.add_Click({ Close-Tela })
$menu.add_Opening({
    foreach ($mi in $itensConteudo) { $mi.Checked = $tela.Visible -and $tela.Conteudo -eq $mi.Tag }
    $orig = Get-Reg 'ImagemOrigem' ''
    $miMinha.Text = 'Minha imagem' + $(if ($orig) { ' (' + [IO.Path]::GetFileName($orig) + ')' } else { ' (escolher...)' })
    $miPreencher.Checked = $tela.ImagemPreencher
    $miPreencher.Enabled = [bool]$tela.ImagemArquivo
    $miFechar.Enabled = $tela.Visible
    $miTelas.DropDownItems.Clear()
    $alvo = $tela.Alvo()
    $n = 0
    foreach ($t in [OlgaTelaForm]::Telas()) {
        $n++
        $txt = "Tela $n - $($t.R.Width)x$($t.R.Height)" + $(if ($t.Principal) { ' (principal)' } else { '' })
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem $txt
        $mi.Tag = $t.Dev
        $mi.Checked = $alvo -and $alvo.Dev -eq $t.Dev
        $mi.add_Click({ param($s, $a) $tela.TelaDev = $s.Tag; Set-Reg 'Tela' $s.Tag; $tela.Ajustar(); Update-Icone })
        [void]$miTelas.DropDownItems.Add($mi)
    }
})
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { if ($tela.Visible) { Close-Tela } else { Open-Tela 'Preto' } }
})
$tela.add_Fechou({ Update-Icone })
Update-Icone
$tray.Visible = $true

# a cada segundo: segue a resolucao da tela, atualiza o relogio do Framing e sai da frente se um player
# (DCP-o-matic Player ou PotPlayer) entrar em tela cheia na mesma tela
$PLAYERS = 'dcpomatic2_player', 'PotPlayerMini64', 'PotPlayer64', 'PotPlayerMini', 'PotPlayer'
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.add_Tick({
    if (-not $tela.Visible) { return }
    $tela.Ajustar()
    $pids = @(Get-Process -Name $PLAYERS -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    if ($pids.Count) {
        $alvo = $tela.Alvo()
        if ($alvo -and [OlgaTelaForm]::PlayerTelaCheia([int[]]$pids, $alvo.R)) {
            Close-Tela
            $tray.ShowBalloonTip(2500, 'Tela preta', 'Fechada: um player entrou em tela cheia nesta tela.', 'Info')
        }
    }
})
$timer.Start()

# atalho global Ctrl+Alt+B: abre (preto) / fecha
$atalho = New-Object OlgaAtalho(3, 0x42)   # 1 = Alt, 2 = Ctrl; 0x42 = B
$atalho.add_Disparou({ if ($tela.Visible) { Close-Tela } else { Open-Tela 'Preto' } })
if (-not $atalho.Ok) { $tray.ShowBalloonTip(4000, 'Tela preta', 'O atalho Ctrl+Alt+B esta em uso por outro programa.', 'Warning') }

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'TelaPreta', 52) } catch { }

[System.Windows.Forms.Application]::Run()

$timer.Stop()
$atalho.Soltar()
$tela.Encerrar()
$tela.Close()
$tray.Dispose()
if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaTelaForm]::DestroyIcon($script:hIcone) }
$mutex.ReleaseMutex()
