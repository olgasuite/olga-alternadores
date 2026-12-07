# BarraOLGA.ps1 - barra que desce no topo da tela com os icones OLGA (para quando a bandeja os esconde)
# Estados (sempre no topo do monitor principal, no meio):
#  - aberta: some sozinha 2,5 s depois que o mouse sai, ou com clique numa parte vazia
#  - recolhida (botao seta): volta ao pousar o mouse (parado 0,5 s) no lugar dela
#  - desativada (botao x): some e nao volta com o mouse
#  - fixa (clique direito na parte vazia > Fixar): nao some sozinha; so pelos botoes; ja abre no logon
# Icone da bandeja: barra ativa -> desativa; desativada -> reativa e mostra. Estados salvos no registro. Na barra, cada icone funciona como na bandeja:
# clique esquerdo = mesmo clique; direito = mesmo menu. Os icones chegam vivos (temperatura, VU, Hz...)
# porque cada alternador, pelo BarraCliente.ps1, manda o proprio icone para ca enquanto a barra existe.
# Botao PAINEL (antes do "..."): abre embaixo da barra o Retorno (imagem do projetor, o maior possivel) e
# o VU ao lado, mesma altura, os dois juntos na largura da barra. Sao as proprias janelas do Retorno e
# do VUMeter, encaixadas (BarraCliente comando 3, retangulo em HKCU\Software\OLGA\BarraOLGA Painel_*):
# se estavam abertas soltas, saem de onde estavam e ficam so no painel. Clique de novo (ou a barra
# sumir/recolher/desativar) solta e elas voltam como estavam. Com o painel aberto a barra nao some sozinha.
# Botao "..." > "Icones na bandeja do sistema": marcado = o icone tambem fica na bandeja; desmarcado = so aqui na barra
# (HKCU\Software\OLGA\Relogio, <Nome> = 0; cada icone le pelo BarraCliente em ~1 s). A Barra OLGA e obrigatoria
# e nunca sai da bandeja: e o caminho para os icones tirados de la.
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

public class OlgaBarItem {
    public string Nome, Dica = ""; public int Ordem; public IntPtr Janela; public int Pid;
    public Bitmap Imagem; public DateTime Visto;
}

public class OlgaBarraForm : Form {
    [StructLayout(LayoutKind.Sequential)]
    struct COPYDATASTRUCT { public IntPtr dwData; public int cbData; public IntPtr lpData; }
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int RegisterWindowMessage(string s);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int pid);

    const int CEL = 34, ICO = 24, ALT = 40, MARGEM = 8, BTN = 28;
    const string REG = @"Software\OLGA\BarraOLGA";
    // estados: ATIVA (aberta, ou recolhida = volta ao pousar o mouse no lugar dela) e DESATIVADA
    // (some e nao volta com o mouse; o icone da bandeja reativa). Fica salvo no registro.
    public bool BordaAtiva = true;
    Rectangle btnRecolher = Rectangle.Empty, btnDesativar = Rectangle.Empty, btnMais = Rectangle.Empty, btnPainel = Rectangle.Empty;
    int sobreBtn = 0;   // 1 = recolher, 2 = desativar, 3 = "..." (alternadores deste PC), 4 = painel

    // ---------- painel: Retorno + VU encaixados embaixo da barra ----------
    public bool PainelAberto = false;
    string chavePainel = "";
    const int VU_MIN = 150, VU_MAX = 230;
    public void AlternarPainel() { if (PainelAberto) FecharPainel(); else AbrirPainel(); }
    public void AbrirPainel() {
        if (!Visible) return;
        PainelAberto = true; chavePainel = "";
        AtualizarPainel();
        Invalidate();
    }
    public void FecharPainel() {
        if (!PainelAberto) return;
        PainelAberto = false; chavePainel = "";
        foreach (var n in new[] { "Retorno", "VUMeter" }) {
            OlgaBarItem it;
            if (itens.TryGetValue(n, out it)) PostMessage(it.Janela, MSG, (IntPtr)4, IntPtr.Zero);
        }
        ultDentro = DateTime.Now;
        Invalidate();
    }
    // calcula os retangulos e manda encaixar (so quando algo muda: largura, telas, quem esta aberto)
    void AtualizarPainel() {
        if (!PainelAberto || !Visible) return;
        OlgaBarItem rt, vu;
        itens.TryGetValue("Retorno", out rt);
        itens.TryGetValue("VUMeter", out vu);
        // proporcao da tela do projetor (a primeira que nao e a principal), senao 16:9
        double asp = 16.0 / 9.0;
        foreach (var sc in Screen.AllScreens) if (!sc.Primary && sc.Bounds.Height > 0) { asp = (double)sc.Bounds.Width / sc.Bounds.Height; break; }
        int x = Left, y = Top + Height, w = Width;
        int maxH = Math.Max(120, (Screen.PrimaryScreen.WorkingArea.Bottom - y) * 2 / 3);
        Rectangle rV = Rectangle.Empty, rR = Rectangle.Empty;
        if (rt != null) {
            int vuW = vu != null ? Math.Max(VU_MIN, Math.Min(VU_MAX, w / 4)) : 0;
            int vidW = w - vuW;
            int h = Math.Min(maxH, (int)Math.Round(vidW / asp));
            rR = new Rectangle(x, y, vidW, h);
            if (vu != null) rV = new Rectangle(x + vidW, y, vuW, h);
        } else if (vu != null) {
            rV = new Rectangle(x, y, w, 200);
        }
        string chave = rR + "|" + rV + "|" + (rt != null ? rt.Janela.ToString() : "-") + "|" + (vu != null ? vu.Janela.ToString() : "-");
        if (chave == chavePainel) return;
        chavePainel = chave;
        try {
            var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(REG);
            if (rt != null) k.SetValue("Painel_Retorno", rR.X + "," + rR.Y + "," + rR.Width + "," + rR.Height);
            if (vu != null) k.SetValue("Painel_VUMeter", rV.X + "," + rV.Y + "," + rV.Width + "," + rV.Height);
            k.Close();
        } catch { }
        if (rt != null) { try { AllowSetForegroundWindow(rt.Pid); } catch { } PostMessage(rt.Janela, MSG, (IntPtr)3, IntPtr.Zero); }
        if (vu != null) PostMessage(vu.Janela, MSG, (IntPtr)3, IntPtr.Zero);
    }
    // botao "...": o menu e montado no PowerShell (le o estado pelo instalar.ps1 -Estado)
    public event EventHandler PedirMenuConfig;
    public Point PontoMenuConfig;
    public bool MenuConfigAberto = false;
    public void DefinirBorda(bool sim) {
        BordaAtiva = sim;
        try { var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(REG); k.SetValue("Borda", sim ? "1" : "0"); k.Close(); } catch { }
    }
    // FIXA (4o estado): nao some sozinha nem com clique na parte vazia; so pelos botoes. Fica salvo.
    public bool Fixa = false;
    public void DefinirFixa(bool sim) {
        Fixa = sim;
        try { var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(REG); k.SetValue("Fixa", sim ? "1" : "0"); k.Close(); } catch { }
        if (sim && !Mostrando) Mostrar();
        Invalidate();
    }
    ContextMenuStrip menuBarra;
    ToolStripMenuItem miFixa;
    public void Recolher() { Esconder(); }                       // volta ao pousar o mouse
    public void Desativar() { DefinirBorda(false); Esconder(); }  // so o icone da bandeja reativa
    public void Reativar() { DefinirBorda(true); Mostrar(); }
    // clique no icone da bandeja: ativa -> desativa; desativada -> reativa (e mostra)
    public void CliqueIcone() { if (BordaAtiva) Desativar(); else Reativar(); }
    const double ESPERA = 2.5;   // segundos fora da barra ate ela subir
    int MSG;
    Dictionary<string, OlgaBarItem> itens = new Dictionary<string, OlgaBarItem>();
    List<OlgaBarItem> ordem = new List<OlgaBarItem>();
    Timer tmr;
    DateTime ultDentro;
    int alvoTop, passo = 0;   // animacao: +1 descendo, -1 subindo
    int sobre = -1, cont = 0;
    ToolTip dica = new ToolTip();
    public bool Mostrando { get { return Visible && passo >= 0; } }

    public OlgaBarraForm() {
        Text = "OLGA_Barra_oculta";
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        BackColor = Color.FromArgb(28, 28, 28);
        MSG = RegisterWindowMessage("OLGA_Barra_Comando");
        dica.InitialDelay = 300; dica.ShowAlways = true;
        try { var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(REG); if (k != null) { BordaAtiva = (string)k.GetValue("Borda", "1") == "1"; Fixa = (string)k.GetValue("Fixa", "0") == "1"; k.Close(); } } catch { }
        // menu do clique direito na parte vazia da barra
        menuBarra = new ContextMenuStrip();
        miFixa = new ToolStripMenuItem("Fixar (nao ocultar sozinha)");
        miFixa.Click += delegate { DefinirFixa(!Fixa); };
        var miRec = new ToolStripMenuItem("Recolher (volta ao pousar o mouse no lugar dela)");
        miRec.Click += delegate { Recolher(); };
        var miDes = new ToolStripMenuItem("Desativar (o icone da Barra OLGA na bandeja reativa)");
        miDes.Click += delegate { Desativar(); };
        menuBarra.Items.Add(miFixa); menuBarra.Items.Add(new ToolStripSeparator()); menuBarra.Items.Add(miRec); menuBarra.Items.Add(miDes);
        menuBarra.Opening += delegate { miFixa.Checked = Fixa; };
        menuBarra.Closed += delegate { ultDentro = DateTime.Now; };
        tmr = new Timer(); tmr.Interval = 20; tmr.Tick += Tick; tmr.Start();
        // cria a janela ja (escondida) para os alternadores acharem e mandarem os icones
        CreateHandle();
    }

    protected override CreateParams CreateParams {
        get { var cp = base.CreateParams; cp.ExStyle |= 0x80; return cp; }   // fora do Alt+Tab
    }

    // ---------- recebe os icones (WM_COPYDATA) ----------
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x004A) {
            try {
                var cds = (COPYDATASTRUCT)Marshal.PtrToStructure(m.LParam, typeof(COPYDATASTRUCT));
                if (cds.dwData.ToInt64() == 0x4F4C4741 && cds.cbData > 0) {
                    var dados = new byte[cds.cbData];
                    Marshal.Copy(cds.lpData, dados, 0, cds.cbData);
                    int nl = Array.IndexOf(dados, (byte)10);
                    var cab = Encoding.UTF8.GetString(dados, 0, nl).Split('\t');
                    OlgaBarItem it;
                    if (!itens.TryGetValue(cab[0], out it)) { it = new OlgaBarItem(); it.Nome = cab[0]; itens[cab[0]] = it; }
                    int.TryParse(cab[1], out it.Ordem);
                    it.Dica = cab[2];
                    it.Janela = new IntPtr(long.Parse(cab[3]));
                    int.TryParse(cab[4], out it.Pid);
                    using (var ms = new MemoryStream(dados, nl + 1, dados.Length - nl - 1)) using (var b = new Bitmap(ms)) {
                        var novo = new Bitmap(b);
                        if (it.Imagem != null) it.Imagem.Dispose();
                        it.Imagem = novo;
                    }
                    it.Visto = DateTime.Now;
                    Reordenar();
                    if (Visible) Invalidate();
                }
                m.Result = (IntPtr)1;
            } catch { m.Result = IntPtr.Zero; }
            return;
        }
        base.WndProc(ref m);
    }

    void Reordenar() {
        // tira os que fecharam (janela sumiu ou sem noticias ha 10 s)
        foreach (var k in itens.Keys.ToList()) {
            var it = itens[k];
            if (!IsWindow(it.Janela) || (DateTime.Now - it.Visto).TotalSeconds > 10) { if (it.Imagem != null) it.Imagem.Dispose(); itens.Remove(k); }
        }
        ordem = itens.Values.OrderBy(x => x.Ordem).ThenBy(x => x.Nome).ToList();
        int w = Math.Max(220, MARGEM * 2 + ordem.Count * CEL + BTN * 4 + 6);
        if (Width != w) { Width = w; Posicionar(false); }
        AtualizarPainel();
    }

    // ---------- mostrar / esconder ----------
    // sempre no monitor principal. A animacao e de transparencia (esmaecer), sempre no lugar final:
    // deslizar para cima/baixo atravessava a tela que fica ACIMA da principal (o projetor) - 30/11/2026
    void Posicionar(bool inicio) {
        var tela = Screen.PrimaryScreen.WorkingArea;
        Height = ALT;
        Left = tela.Left + (tela.Width - Width) / 2;
        alvoTop = tela.Top;
        Top = tela.Top;
    }

    public void Mostrar() {
        Reordenar();
        Posicionar(!Visible);
        Text = "OLGA_Barra";
        if (!Visible) { Opacity = 0; Show(); }
        Activate();
        passo = 1;
        ultDentro = DateTime.Now.AddSeconds(2);   // da tempo de levar o mouse ate ela
    }
    // depois de esconder, o mouse precisa sair do lugar da barra antes de ela poder voltar
    // (senao recolher com o mouse em cima faria ela descer de novo na hora)
    bool precisaSair = false;
    public void Esconder() { FecharPainel(); if (Visible) { passo = -1; precisaSair = true; } }
    public void Alternar() { if (Mostrando) Esconder(); else Mostrar(); }

    // escondida: mouse parado 0,4 s na borda de cima do monitor principal, na faixa da barra, faz ela descer
    // (o proprio icone da Barra OLGA tambem fica atras da setinha ^ da bandeja)
    // escondida: mouse PARADO 0,5 s no lugar onde a barra fica (topo do monitor principal, no meio,
    // na largura e altura da barra) faz ela descer. Passar o mouse por ali sem parar nao chama.
    DateTime naBorda = DateTime.MinValue;
    Point ultPos = Point.Empty;
    bool NoLugarDaBarra() {
        var p = Cursor.Position;
        var t = Screen.PrimaryScreen.WorkingArea;
        int larg = Math.Max(Width, 180);
        int x0 = t.Left + (t.Width - larg) / 2;
        return p.Y >= t.Top - 2 && p.Y < t.Top + ALT && p.X >= x0 && p.X <= x0 + larg && Control.MouseButtons == MouseButtons.None;
    }

    void Tick(object s, EventArgs e) {
        if (!Visible) {
            var p = Cursor.Position;
            bool parado = Math.Abs(p.X - ultPos.X) <= 3 && Math.Abs(p.Y - ultPos.Y) <= 3;
            if (!parado) ultPos = p;
            bool noLugar = NoLugarDaBarra();
            if (!noLugar) precisaSair = false;
            if (!BordaAtiva || !noLugar || precisaSair || !parado) { naBorda = DateTime.MinValue; return; }
            if (naBorda == DateTime.MinValue) naBorda = DateTime.Now;
            else if ((DateTime.Now - naBorda).TotalMilliseconds >= 500) { naBorda = DateTime.MinValue; Mostrar(); }
            return;
        }
        if (passo == 1) {
            Opacity = Math.Min(1.0, Opacity + 0.17);
            if (Opacity >= 1.0) passo = 0;
        } else if (passo == -1) {
            Opacity = Math.Max(0.0, Opacity - 0.17);
            if (Opacity <= 0.0) { Hide(); Text = "OLGA_Barra_oculta"; passo = 0; sobre = -1; }
            return;
        }
        var r = Bounds; r.Inflate(6, 6);
        if (r.Contains(Cursor.Position) || Fixa || PainelAberto || menuBarra.Visible || MenuConfigAberto) ultDentro = DateTime.Now;
        else if ((DateTime.Now - ultDentro).TotalSeconds > ESPERA) Esconder();
        if (++cont % 25 == 0) { Reordenar(); Invalidate(); }   // a cada ~0,5 s
    }

    // ---------- desenho ----------
    int Celula(Point p) {
        int i = (p.X - MARGEM) / CEL;
        if (p.X < MARGEM || i < 0 || i >= ordem.Count || p.Y < 3 || p.Y > ALT - 3) return -1;
        return i;
    }
    protected override void OnPaint(PaintEventArgs e) {
        var g = e.Graphics;
        g.Clear(BackColor);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        using (var p = new Pen(Color.FromArgb(70, 70, 70))) g.DrawRectangle(p, 0, -1, Width - 1, Height);
        using (var p = new Pen(Color.FromArgb(255, 150, 30), 2)) g.DrawLine(p, 1, Height - 1, Width - 2, Height - 1);
        // fixa: pontinho laranja na ponta esquerda
        if (Fixa) using (var b = new SolidBrush(Color.FromArgb(255, 150, 30))) g.FillEllipse(b, 2, ALT / 2 - 3, 5, 5);
        // na ponta direita: recolher (seta para cima num traco) e desativar (x)
        btnDesativar = new Rectangle(Width - BTN - 4, 7, BTN - 4, ALT - 15);
        btnRecolher = new Rectangle(btnDesativar.X - BTN, 7, BTN - 4, ALT - 15);
        btnMais = new Rectangle(btnRecolher.X - BTN, 7, BTN - 4, ALT - 15);
        btnPainel = new Rectangle(btnMais.X - BTN, 7, BTN - 4, ALT - 15);
        using (var sep = new Pen(Color.FromArgb(60, 60, 60))) g.DrawLine(sep, btnPainel.X - 4, 8, btnPainel.X - 4, ALT - 9);
        // painel: telinha + duas barrinhas de VU; laranja quando aberto
        if (sobreBtn == 4 || PainelAberto) using (var b = new SolidBrush(PainelAberto ? Color.FromArgb(90, 60, 20) : Color.FromArgb(50, 70, 90))) g.FillRectangle(b, btnPainel);
        {
            var cor = PainelAberto ? Color.FromArgb(255, 150, 30) : sobreBtn == 4 ? Color.White : Color.FromArgb(170, 170, 170);
            int cx = btnPainel.X + btnPainel.Width / 2, cy = btnPainel.Y + btnPainel.Height / 2;
            using (var p = new Pen(cor, 1.6f)) g.DrawRectangle(p, cx - 9, cy - 5, 12, 9);
            using (var b = new SolidBrush(cor)) { g.FillRectangle(b, cx + 5, cy - 2, 2, 6); g.FillRectangle(b, cx + 8, cy - 5, 2, 9); }
        }
        if (sobreBtn == 3 || MenuConfigAberto) using (var b = new SolidBrush(Color.FromArgb(50, 70, 90))) g.FillRectangle(b, btnMais);
        using (var b = new SolidBrush(sobreBtn == 3 || MenuConfigAberto ? Color.White : Color.FromArgb(170, 170, 170))) {
            int cx = btnMais.X + btnMais.Width / 2, cy = btnMais.Y + btnMais.Height / 2;
            for (int k = -1; k <= 1; k++) g.FillEllipse(b, cx + k * 6 - 2, cy - 2, 4, 4);   // "..."
        }
        if (sobreBtn == 1) using (var b = new SolidBrush(Color.FromArgb(50, 70, 90))) g.FillRectangle(b, btnRecolher);
        if (sobreBtn == 2) using (var b = new SolidBrush(Color.FromArgb(75, 55, 55))) g.FillRectangle(b, btnDesativar);
        using (var p = new Pen(sobreBtn == 1 ? Color.White : Color.FromArgb(170, 170, 170), 2f)) {
            p.StartCap = LineCap.Round; p.EndCap = LineCap.Round;
            int cx = btnRecolher.X + btnRecolher.Width / 2, cy = btnRecolher.Y + btnRecolher.Height / 2;
            g.DrawLine(p, cx - 7, cy - 7, cx + 7, cy - 7);   // traco (o topo da tela)
            g.DrawLine(p, cx, cy - 3, cx, cy + 8);           // haste
            g.DrawLine(p, cx - 5, cy + 2, cx, cy - 3);       // ponta da seta
            g.DrawLine(p, cx + 5, cy + 2, cx, cy - 3);
        }
        using (var p = new Pen(sobreBtn == 2 ? Color.White : Color.FromArgb(170, 170, 170), 2f)) {
            p.StartCap = LineCap.Round; p.EndCap = LineCap.Round;
            int cx = btnDesativar.X + btnDesativar.Width / 2, cy = btnDesativar.Y + btnDesativar.Height / 2, r = 6;
            g.DrawLine(p, cx - r, cy - r, cx + r, cy + r);
            g.DrawLine(p, cx + r, cy - r, cx - r, cy + r);
        }
        if (ordem.Count == 0) {
            TextRenderer.DrawText(g, "nenhum icone OLGA aberto", Font, new Rectangle(0, 0, Width - BTN - 8, Height), Color.FromArgb(150, 150, 150),
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
            return;
        }
        for (int i = 0; i < ordem.Count; i++) {
            var it = ordem[i];
            var cel = new Rectangle(MARGEM + i * CEL, 3, CEL - 2, ALT - 7);
            if (i == sobre) using (var b = new SolidBrush(Color.FromArgb(58, 58, 58))) g.FillRectangle(b, cel);
            if (it.Imagem != null)
                g.DrawImage(it.Imagem, new Rectangle(cel.X + (cel.Width - ICO) / 2, cel.Y + (cel.Height - ICO) / 2, ICO, ICO));
        }
    }

    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        int c = Celula(e.Location);
        int nb = btnRecolher.Contains(e.Location) ? 1 : btnDesativar.Contains(e.Location) ? 2 : btnMais.Contains(e.Location) ? 3 : btnPainel.Contains(e.Location) ? 4 : 0;
        if (c != sobre || nb != sobreBtn) {
            sobre = c; sobreBtn = nb; Invalidate();
            dica.SetToolTip(this, nb == 4 ? (PainelAberto ? "Fechar o painel (Retorno e VU voltam como estavam)" : "Painel: retorno do projetor + VU embaixo da barra")
                : nb == 3 ? "Alternadores deste PC: instalar, desinstalar, icones na bandeja ou so na barra"
                : nb == 1 ? "Recolher (pousar o mouse aqui em cima traz de volta)"
                : nb == 2 ? "Desativar a barra (nao volta com o mouse; o icone da Barra OLGA na bandeja reativa)"
                : c >= 0 ? ordem[c].Dica : "");
        }
        Cursor = c >= 0 || nb > 0 ? Cursors.Hand : Cursors.Default;
    }
    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); sobre = -1; sobreBtn = 0; Invalidate(); }

    protected override void OnMouseUp(MouseEventArgs e) {
        base.OnMouseUp(e);
        int c = Celula(e.Location);
        // direito fora dos icones (parte vazia ou botoes): menu da barra (fixar, recolher, desativar)
        if (e.Button == MouseButtons.Right && c < 0) { menuBarra.Show(this, e.Location, ToolStripDropDownDirection.BelowRight); return; }
        if (btnMais.Contains(e.Location)) {
            PontoMenuConfig = PointToScreen(new Point(btnMais.Left, btnMais.Bottom + 4));
            if (PedirMenuConfig != null) PedirMenuConfig(this, EventArgs.Empty);
            return;
        }
        if (btnPainel.Contains(e.Location)) { if (e.Button == MouseButtons.Left) AlternarPainel(); return; }
        if (btnRecolher.Contains(e.Location)) { Recolher(); return; }
        if (btnDesativar.Contains(e.Location)) { Desativar(); return; }
        if (c < 0) { if (!Fixa) Esconder(); return; }   // clique numa parte vazia: a barra sobe (se nao estiver fixa)
        var it = ordem[c];
        try { AllowSetForegroundWindow(it.Pid); } catch { }
        PostMessage(it.Janela, MSG, (IntPtr)(e.Button == MouseButtons.Right ? 2 : 1), IntPtr.Zero);
        ultDentro = DateTime.Now.AddSeconds(3);   // menus e janelas abertas pelo icone: nao subir na hora
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_BarraOLGA')
if (-not $mutex.WaitOne(0)) { exit }

# icone: tela com uma barrinha laranja no topo e tres pontos
function New-IconeBarra {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $azul = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(0, 120, 215)), 3
    $g.DrawRectangle($azul, 2, 4, 28, 24)
    $lar = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 140, 0))
    $g.FillRectangle($lar, 4, 6, 25, 8)
    $branco = [System.Drawing.Brushes]::White
    foreach ($x in 9, 15, 21) { $g.FillEllipse($branco, $x, 8, 4, 4) }
    $azul.Dispose(); $lar.Dispose(); $g.Dispose()
    $h = $bmp.GetHicon(); $bmp.Dispose()
    return $h
}

[System.Windows.Forms.Application]::EnableVisualStyles()
$hIcone = New-IconeBarra
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.Icon]::FromHandle($hIcone)
$tray.Text = 'Barra OLGA (clique: mostra os icones OLGA no topo da tela)'
$barra = New-Object OlgaBarraForm

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miMostrar = $menu.Items.Add('Mostrar barra no topo')
$miBorda = $menu.Items.Add('Barra ativa (volta ao pousar o mouse no lugar dela)')
$miFixa = $menu.Items.Add('Fixar (nao ocultar sozinha)')
$miFixa.add_Click({ if (-not $barra.BordaAtiva) { $barra.Reativar() }; $barra.DefinirFixa(-not $barra.Fixa) })
$miMostrar.add_Click({ $barra.Reativar() })
$miBorda.add_Click({ if ($barra.BordaAtiva) { $barra.Desativar() } else { $barra.Reativar() } })
$menu.add_Opening({ $miBorda.Checked = $barra.BordaAtiva; $miFixa.Checked = $barra.Fixa })
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    # clique no icone: barra ativa (aberta ou recolhida) -> desativa; desativada -> reativa e mostra
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $barra.CliqueIcone() }
})
# ---------- "Alternadores deste PC": rever a instalacao (botao "..." da barra e clique direito no icone) ----------
function Find-Instalador {
    $o = (Get-ItemProperty 'HKCU:\Software\OLGA\Alternadores' -ErrorAction SilentlyContinue).Origem
    if ($o -and (Test-Path (Join-Path $o 'instalar.ps1'))) { return (Join-Path $o 'instalar.ps1') }
    # sem registro: procura a copia do Meu Drive (pula discos de rede, que podem demorar)
    foreach ($d in Get-PSDrive -PSProvider FileSystem) {
        if ($d.DisplayRoot -like '\\*') { continue }
        $c = Join-Path $d.Root 'Meu Drive\07_Software\OLGA\ALTERNADORES\instalar.ps1'
        if (Test-Path $c) { return $c }
    }
    return $null
}

$script:instalador = $null
$script:tarefa = $null
function Invoke-Alternador($nome, [bool]$instalar, $titulo) {
    $verbo = $(if ($instalar) { 'Instalar' } else { 'Desinstalar' })
    $extra = ''
    if ($nome -eq 'Monitor') { $extra = "`n`nO Monitor pede permissao de administrador." }
    if ($nome -eq 'BarraOLGA' -and -not $instalar) { $extra = "`n`nA propria Barra OLGA vai fechar." }
    if ($nome -in 'DetalhesPastas', 'BarraLimpa', 'MenuClassico') { $extra = "`n`nO Explorador sera reiniciado (alguns segundos sem barra de tarefas)." }
    if ($nome -eq 'IconesVisiveis') { $extra = "`n`nWindows 10 e RetroBar: vale para todos os icones da bandeja." }
    $r = [System.Windows.Forms.MessageBox]::Show("$verbo '$titulo'?$extra", 'Alternadores OLGA', 'OKCancel', 'Question')
    if ($r -ne 'OK') { return }
    if ($script:tarefa -and -not $script:tarefa.Proc.HasExited) {
        [void][System.Windows.Forms.MessageBox]::Show('Ainda tem uma instalacao em andamento. Espere terminar.', 'Alternadores OLGA'); return
    }
    $log = Join-Path $env:TEMP 'olga_alternadores_menu.log'
    Remove-Item $log -ErrorAction SilentlyContinue
    $acao = $(if ($instalar) { '-Itens' } else { '-Remover' })
    $arg = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$script:instalador`"", $acao, $nome, '-ArquivoLog', "`"$log`"")
    $proc = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru
    $script:tarefa = @{ Proc = $proc; Log = $log; Titulo = "$verbo $titulo" }
    $tray.ShowBalloonTip(2000, 'Alternadores OLGA', "$verbo '$titulo'...", 'Info')
}

# resultado da instalacao feita pelo menu
$tmrTarefa = New-Object System.Windows.Forms.Timer
$tmrTarefa.Interval = 1000
$tmrTarefa.add_Tick({
    if (-not $script:tarefa -or -not $script:tarefa.Proc.HasExited) { return }
    $t = $script:tarefa; $script:tarefa = $null
    $txt = $(if (Test-Path $t.Log) { (Get-Content $t.Log | Where-Object { $_ -and $_ -notmatch 'setinha \^' }) -join "`n" } else { 'Terminou (sem relatorio).' })
    [void][System.Windows.Forms.MessageBox]::Show($txt, $t.Titulo, 'OK', 'Information')
})
$tmrTarefa.Start()

# "Icones na bandeja do sistema": marcado = na bandeja tambem; desmarcado = so na Barra OLGA. Grava direto no registro
# (sem instalador); o icone sai ou volta em ~1 s. O submenu fica aberto para marcar varios de uma vez.
$REGRELOGIO = 'HKCU:\Software\OLGA\Relogio'
function Set-Relogio([string]$nome, [bool]$noRelogio) {
    if (-not (Test-Path $REGRELOGIO)) { New-Item -Path $REGRELOGIO -Force | Out-Null }
    New-ItemProperty $REGRELOGIO -Name $nome -Value ([int]$noRelogio) -PropertyType DWord -Force | Out-Null
}
function Add-MenuRelogio($itens, $estado) {
    $com = @($estado | Where-Object { $_.Icone -and $_.Instalado })
    if (-not $com) { return }
    $sub = New-Object System.Windows.Forms.ToolStripMenuItem 'Icones na bandeja do sistema'
    $cab = $sub.DropDownItems.Add('Marcado = na bandeja (ao lado do relogio) e na barra. Desmarcado = so na barra:'); $cab.Enabled = $false
    $marcas = @()
    foreach ($e in $com) {
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem ([string]$e.Titulo)
        $mi.Checked = [bool]$e.Relogio; $mi.Tag = [string]$e.Nome
        $mi.add_Click({ param($s, $a) $s.Checked = -not $s.Checked; Set-Relogio $s.Tag $s.Checked })
        [void]$sub.DropDownItems.Add($mi); $marcas += $mi
    }
    [void]$sub.DropDownItems.Add('-')
    $todos = $sub.DropDownItems.Add('Todos na bandeja')
    $todos.Tag = $marcas
    $todos.add_Click({ param($s, $a) foreach ($m in $s.Tag) { $m.Checked = $true; Set-Relogio $m.Tag $true } })
    $nenhum = $sub.DropDownItems.Add('Todos so na barra')
    $nenhum.Tag = $marcas
    $nenhum.add_Click({ param($s, $a) foreach ($m in $s.Tag) { $m.Checked = $false; Set-Relogio $m.Tag $false } })
    $fixa = $sub.DropDownItems.Add('A Barra OLGA fica sempre na bandeja (e por ela que se chega aos outros).'); $fixa.Enabled = $false
    # clicar num item nao fecha o submenu
    $sub.DropDown.add_Closing({ param($s, $a) if ($a.CloseReason -eq [System.Windows.Forms.ToolStripDropDownCloseReason]::ItemClicked) { $a.Cancel = $true } })
    [void]$itens.Add($sub)
}

function Fill-MenuAlternadores($itens) {
    $itens.Clear()
    $script:instalador = Find-Instalador
    if (-not $script:instalador) {
        $x = $itens.Add('Instalador nao encontrado: rode o instalar.ps1 uma vez (Meu Drive\07_Software\OLGA\ALTERNADORES)'); $x.Enabled = $false
        return
    }
    try {
        $json = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script:instalador -Estado
        # no PowerShell 5.1 o ConvertFrom-Json devolve a lista inteira como um objeto so: desembrulhar
        $estado = @($json | ConvertFrom-Json | ForEach-Object { $_ })
    } catch { $estado = @() }
    if (-not $estado) { $x = $itens.Add('Nao consegui ler o estado da instalacao'); $x.Enabled = $false; return }
    $cab = $itens.Add('Marcados = instalados. Clique para instalar / desinstalar:'); $cab.Enabled = $false
    foreach ($e in $estado) {
        if ($e.Nome -eq 'IconesVisiveis') { continue }
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem ([string]$e.Titulo)
        $mi.Checked = [bool]$e.Instalado; $mi.Tag = $e
        # a Barra OLGA e obrigatoria: nao sai por aqui
        if ($e.Nome -eq 'BarraOLGA') { $mi.Enabled = $false; [void]$itens.Add($mi); continue }
        $mi.add_Click({ param($s, $a) $t = $s.Tag; Invoke-Alternador $t.Nome (-not [bool]$t.Instalado) $t.Titulo })
        [void]$itens.Add($mi)
    }
    [void]$itens.Add('-')
    Add-MenuRelogio $itens $estado
    $vis = $estado | Where-Object { $_.Nome -eq 'IconesVisiveis' } | Select-Object -First 1
    if ($vis) {
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem ([string]$vis.Titulo)
        $mi.Checked = [bool]$vis.Instalado; $mi.Tag = $vis
        $mi.add_Click({ param($s, $a) $t = $s.Tag; Invoke-Alternador $t.Nome (-not [bool]$t.Instalado) $t.Titulo })
        [void]$itens.Add($mi)
    }
    [void]$itens.Add('-')
    $abrir = $itens.Add('Abrir o instalador completo...')
    $abrir.add_Click({ Start-Process powershell.exe -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$script:instalador`"" })
}

# botao "..." da barra
$menuCfg = New-Object System.Windows.Forms.ContextMenuStrip
$menuCfg.add_Closed({ $barra.MenuConfigAberto = $false; $barra.Invalidate() })
$barra.add_PedirMenuConfig({
    $barra.MenuConfigAberto = $true; $barra.Invalidate()
    $barra.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    Fill-MenuAlternadores $menuCfg.Items
    $barra.Cursor = [System.Windows.Forms.Cursors]::Default
    # sempre para baixo: com a tela do projetor acima da principal, para cima vazaria nela
    $menuCfg.Show($barra.PontoMenuConfig, [System.Windows.Forms.ToolStripDropDownDirection]::BelowRight)
})

# clique direito no icone da bandeja: o mesmo menu como submenu
$miAlt = New-Object System.Windows.Forms.ToolStripMenuItem 'Alternadores deste PC'
[void]$miAlt.DropDownItems.Add('carregando...')
$miAlt.add_DropDownOpening({ Fill-MenuAlternadores $miAlt.DropDownItems })
$menu.Items.Insert(0, (New-Object System.Windows.Forms.ToolStripSeparator))
$menu.Items.Insert(0, $miAlt)

$tray.Visible = $true
# o proprio icone da Barra OLGA tambem aparece na barra (primeiro, a esquerda), com o mesmo clique e menu
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'BarraOLGA', 5) } catch { }
# fixa e ativa: ja abre com a barra no topo
if ($barra.Fixa -and $barra.BordaAtiva) { $barra.Mostrar() }

[System.Windows.Forms.Application]::Run()

$tray.Visible = $false
$tray.Dispose()
Add-Type -Name OlgaBarDI -Namespace '' -MemberDefinition '[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);'
[void][OlgaBarDI]::DestroyIcon($hIcone)
$mutex.ReleaseMutex()
