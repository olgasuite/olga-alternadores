# Retorno.ps1 - monitor de retorno: janela flutuante na tela principal com a imagem ao vivo do projetor
# Icone da bandeja (e da Barra OLGA): clique abre/recolhe a janela. Clique direito: menu.
# Captura pela Desktop Duplication (DXGI): a placa de video copia a tela do projetor, reduz por mipmaps
# na propria GPU e so a imagem pequena vem para a memoria. Nao mexe em quem desenha (player etc.).
# Medido no DESKTOP-LG (01/12/2026, filme a 24 Hz): ~1% da CPU, ~2% da GPU, 24/24 qps.
# Recolhida, a captura e solta (nao gasta nada).
# Janela: arrastar move, bordas redimensionam (mantendo a proporcao), botao "-" no canto (aparece com o
# mouse por cima) recolhe. Menu: sempre no topo, informacoes, guias Flat 1.85 / Scope 2.39, 10/24/30 qps.
# Segue a primeira tela que nao e a principal; em Duplicar avisa "sem segunda tela".
# Configuracoes em HKCU\Software\OLGA\Retorno.
# CLIQUE REMOTO: Ctrl+clique (ou Ctrl+duplo clique / Ctrl+botao direito) na imagem = o mesmo clique no ponto
# correspondente do projetor. Executa ao SOLTAR o Ctrl (o programa la nao recebe "Ctrl+clique"): solta a
# trava do mouse, leva o ponteiro, clica e volta, tudo num SendInput so; marca laranja = esperando, verde =
# clicado. Enquanto isso existe o mutex Local\OLGA_CliqueRemoto e o ModoSessao nao reaplica a trava.
# Painel da Barra OLGA: a barra manda "encaixar" (BarraCliente, comando 3) e a janela vai para baixo da barra,
# no retangulo gravado em HKCU\Software\OLGA\BarraOLGA (Painel_Retorno), sem mover/redimensionar; o
# clique no icone fica sem efeito. "Soltar" (4) devolve posicao, tamanho e aberta/recolhida de antes.
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32;

[StructLayout(LayoutKind.Sequential)]
public struct RtTexDesc {
    public uint Width, Height, MipLevels, ArraySize, Format, SampleCount, SampleQuality, Usage, BindFlags, CPUAccessFlags, MiscFlags;
}

[StructLayout(LayoutKind.Sequential)]
public struct RtMapped { public IntPtr pData; public uint RowPitch; public uint DepthPitch; }

public class RtCaptura {
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dEnum(IntPtr s, uint i, out IntPtr o);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dDesc(IntPtr s, IntPtr d);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dDup(IntPtr s, IntPtr dev, out IntPtr dup);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dAcq(IntPtr s, uint t, IntPtr info, out IntPtr res);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dRelFrame(IntPtr s);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dTex(IntPtr s, ref RtTexDesc d, IntPtr init, out IntPtr t);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dSrv(IntPtr s, IntPtr res, IntPtr desc, out IntPtr v);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void dCopySub(IntPtr s, IntPtr dst, uint ds, uint x, uint y, uint z, IntPtr src, uint ss, IntPtr box);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void dGen(IntPtr s, IntPtr srv);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int dMap(IntPtr s, IntPtr res, uint sub, int type, uint flags, out RtMapped m);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void dUnmap(IntPtr s, IntPtr res, uint sub);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void dTexDesc(IntPtr s, out RtTexDesc d);

    [DllImport("dxgi.dll")] static extern int CreateDXGIFactory1(ref Guid riid, out IntPtr f);
    [DllImport("d3d11.dll")] static extern int D3D11CreateDevice(IntPtr adapter, int driverType, IntPtr soft, uint flags,
        IntPtr levels, uint nLevels, uint sdk, out IntPtr dev, out int level, out IntPtr ctx);
    [DllImport("kernel32.dll", EntryPoint = "RtlMoveMemory")] static extern void CopyMem(IntPtr d, IntPtr s, IntPtr n);

    static Guid IID_Factory1 = new Guid("770aae78-f26f-4dba-a829-253c83d1b387");
    static Guid IID_Output1 = new Guid("00cddea8-939b-4b83-a340-a685226666cc");
    static Guid IID_Tex2D = new Guid("6f15aaf2-d208-4e89-9ab4-489535d34f9c");

    const int WAIT_TIMEOUT = unchecked((int)0x887A0027);
    const int ACCESS_LOST = unchecked((int)0x887A0026);
    const int NOT_FOUND = unchecked((int)0x887A0002);
    const uint MIPS = 4;

    static T Fn<T>(IntPtr obj, int idx) where T : class {
        IntPtr vt = Marshal.ReadIntPtr(obj);
        return Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(vt, idx * IntPtr.Size), typeof(T)) as T;
    }
    static void Rel(ref IntPtr p) { if (p != IntPtr.Zero) { Marshal.Release(p); p = IntPtr.Zero; } }

    // ---- publico ----
    public volatile bool Parar;
    public volatile bool Pausado;
    public volatile int Fps = 24;
    public volatile int LarguraDesejada = 640;
    public volatile string Alvo;           // \\.\DISPLAYn
    public string Status = "iniciando";
    public string Modo = "";               // 1920x1080 60 Hz
    public double FpsMedido;
    public Action<Bitmap> AoQuadro;
    public Action AoStatus;

    // ---- estado D3D ----
    IntPtr dev, ctx, dup, mipTex, srv, stag;
    uint W, H, nivel = 99;
    double hzTela;
    IntPtr info = Marshal.AllocHGlobal(64);
    string alvoAtual;
    dAcq fAcq; dRelFrame fRelFrame; dCopySub fCopy; dGen fGen; dMap fMap; dUnmap fUnmap; dTex fTex;
    bool temImagem;

    void SetStatus(string s) { if (s != Status) { Status = s; if (AoStatus != null) AoStatus(); } }

    void Liberar() {
        Rel(ref stag); Rel(ref srv); Rel(ref mipTex); Rel(ref dup); Rel(ref ctx); Rel(ref dev);
        W = H = 0; nivel = 99; temImagem = false;
    }

    bool Iniciar() {
        alvoAtual = Alvo;
        if (string.IsNullOrEmpty(alvoAtual)) { SetStatus("sem segunda tela"); return false; }
        IntPtr fac, adp = IntPtr.Zero, outp = IntPtr.Zero;
        if (CreateDXGIFactory1(ref IID_Factory1, out fac) < 0) { SetStatus("DXGI indisponivel"); return false; }
        IntPtr d = Marshal.AllocHGlobal(128);
        try {
            for (uint a = 0; adp == IntPtr.Zero; a++) {
                IntPtr ad;
                if (Fn<dEnum>(fac, 7)(fac, a, out ad) < 0) break;
                for (uint o = 0; ; o++) {
                    IntPtr op;
                    if (Fn<dEnum>(ad, 7)(ad, o, out op) < 0) break;
                    Fn<dDesc>(op, 7)(op, d);
                    string nome = Marshal.PtrToStringUni(d);
                    if (string.Equals(nome, alvoAtual, StringComparison.OrdinalIgnoreCase)) { adp = ad; outp = op; break; }
                    Marshal.Release(op);
                }
                if (adp == IntPtr.Zero) Marshal.Release(ad);
            }
        } finally { Marshal.FreeHGlobal(d); Marshal.Release(fac); }
        if (outp == IntPtr.Zero) { SetStatus("tela " + alvoAtual + " nao encontrada"); return false; }

        int lvl;
        int hr = D3D11CreateDevice(adp, 0, IntPtr.Zero, 0x20, IntPtr.Zero, 0, 7, out dev, out lvl, out ctx);
        Marshal.Release(adp);
        if (hr < 0) { Marshal.Release(outp); SetStatus("D3D11 falhou 0x" + hr.ToString("X8")); return false; }

        IntPtr out1;
        hr = Marshal.QueryInterface(outp, ref IID_Output1, out out1);
        Marshal.Release(outp);
        if (hr < 0) { Liberar(); SetStatus("sem IDXGIOutput1"); return false; }
        hr = Fn<dDup>(out1, 22)(out1, dev, out dup);
        Marshal.Release(out1);
        if (hr < 0) {
            Liberar();
            if (hr == unchecked((int)0x80070005)) SetStatus("tela protegida (UAC/bloqueio)");
            else if (hr == unchecked((int)0x887A0004)) SetStatus("GPU nao suporta (notebook hibrido?)");
            else SetStatus("DuplicateOutput 0x" + hr.ToString("X8"));
            return false;
        }
        // modo da tela (DXGI_OUTDUPL_DESC: Width, Height, RefreshNum, RefreshDen, ...)
        IntPtr od = Marshal.AllocHGlobal(64);
        Fn<dDesc>(dup, 7)(dup, od);
        int mw = Marshal.ReadInt32(od, 0), mh = Marshal.ReadInt32(od, 4), rn = Marshal.ReadInt32(od, 8), rd = Marshal.ReadInt32(od, 12);
        Marshal.FreeHGlobal(od);
        double hz = rd > 0 ? (double)rn / rd : 0;
        hzTela = hz;
        Modo = mw + "x" + mh + (hz > 0 ? "  " + Math.Round(hz, 2) + " Hz" : "");

        fAcq = Fn<dAcq>(dup, 8); fRelFrame = Fn<dRelFrame>(dup, 14);
        fTex = Fn<dTex>(dev, 5);
        fMap = Fn<dMap>(ctx, 14); fUnmap = Fn<dUnmap>(ctx, 15);
        fCopy = Fn<dCopySub>(ctx, 46); fGen = Fn<dGen>(ctx, 54);
        SetStatus("ok");
        return true;
    }

    bool PrepararTexturas(uint w, uint h) {
        if (w != W || h != H) {
            Rel(ref stag); Rel(ref srv); Rel(ref mipTex); nivel = 99;
            RtTexDesc t = new RtTexDesc();
            t.Width = w; t.Height = h; t.MipLevels = MIPS; t.ArraySize = 1; t.Format = 87; t.SampleCount = 1;
            t.Usage = 0; t.BindFlags = 0x28; t.MiscFlags = 1;
            if (fTex(dev, ref t, IntPtr.Zero, out mipTex) < 0) return false;
            if (Fn<dSrv>(dev, 7)(dev, mipTex, IntPtr.Zero, out srv) < 0) return false;
            W = w; H = h;
        }
        uint k = 0, lw = (uint)Math.Max(64, LarguraDesejada);
        while (k + 1 < MIPS && (W >> (int)(k + 1)) >= lw) k++;
        if (k != nivel) {
            Rel(ref stag);
            RtTexDesc s = new RtTexDesc();
            s.Width = Math.Max(1, W >> (int)k); s.Height = Math.Max(1, H >> (int)k); s.MipLevels = 1; s.ArraySize = 1;
            s.Format = 87; s.SampleCount = 1; s.Usage = 3; s.CPUAccessFlags = 0x20000;
            if (fTex(dev, ref s, IntPtr.Zero, out stag) < 0) return false;
            nivel = k;
        }
        return true;
    }

    public void Rodar() {
        DateTime proximo = DateTime.Now, janela = DateTime.Now;
        int quadros = 0;
        bool pendente = false;
        while (!Parar) {
            // janela recolhida: solta a captura (a GPU nao trabalha a toa)
            if (Pausado) { if (dup != IntPtr.Zero) { Liberar(); SetStatus("pausado"); } Thread.Sleep(200); continue; }
            if (dup != IntPtr.Zero && Alvo != alvoAtual) Liberar();
            if (dup == IntPtr.Zero) {
                pendente = false;
                if (!Iniciar()) { Thread.Sleep(1000); continue; }
            }
            int fps = Math.Max(1, Math.Min(60, Fps));
            double intervalo = 1000.0 / fps;
            // pedido >= Hz do projetor: entrega todo quadro
            bool limitar = fps < hzTela - 0.5;
            // Nunca dorme antes de pegar: o DXGI junta as mudancas acumuladas numa so, e com o projetor a 60 Hz
            // um filme 24p muda em 33/50 ms alternados (3:2) -> dormir perdia quadros (21-23/24 no NITRO 5).
            // Pega toda mudanca (copia so na GPU, barato) e entrega quando chega perto da agenda (tolerancia 40%);
            // se a ultima mudanca ficou guardada (pendente), entrega no horario mesmo sem mudanca nova.
            DateTime limite = proximo.AddMilliseconds(-0.4 * intervalo);
            uint espera = 250;
            if (pendente) espera = (uint)Math.Max(0, Math.Min(250, (limite - DateTime.Now).TotalMilliseconds));

            IntPtr res;
            int hr = fAcq(dup, espera, info, out res);
            if (hr == WAIT_TIMEOUT) {
                if (!(pendente && DateTime.Now >= limite)) { MedirFps(ref quadros, ref janela); continue; }
            } else {
                if (hr < 0) { Liberar(); SetStatus(hr == ACCESS_LOST ? "reconectando" : "captura 0x" + hr.ToString("X8")); Thread.Sleep(300); continue; }

                bool novo = Marshal.ReadInt64(info, 0) != 0 || !temImagem;
                bool ok = true;
                if (novo) {
                    IntPtr tex;
                    ok = Marshal.QueryInterface(res, ref IID_Tex2D, out tex) >= 0;
                    if (ok) {
                        RtTexDesc td;
                        Fn<dTexDesc>(tex, 10)(tex, out td);
                        ok = PrepararTexturas(td.Width, td.Height);
                        if (ok) fCopy(ctx, mipTex, 0, 0, 0, 0, tex, 0, IntPtr.Zero);
                        Marshal.Release(tex);
                    }
                }
                Marshal.Release(res);
                fRelFrame(dup);
                if (!ok) { Liberar(); pendente = false; SetStatus("falha nas texturas"); Thread.Sleep(500); continue; }
                if (novo) pendente = true;
                if (!pendente) continue;
                if (limitar && temImagem && DateTime.Now < limite) continue;
            }
            pendente = false;

            fGen(ctx, srv);
            fCopy(ctx, stag, 0, 0, 0, 0, mipTex, nivel, IntPtr.Zero);
            RtMapped m;
            if (fMap(ctx, stag, 0, 1, 0, out m) >= 0) {
                int bw = (int)Math.Max(1, W >> (int)nivel), bh = (int)Math.Max(1, H >> (int)nivel);
                Bitmap bmp = new Bitmap(bw, bh, PixelFormat.Format32bppRgb);
                BitmapData bd = bmp.LockBits(new Rectangle(0, 0, bw, bh), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb);
                for (int y = 0; y < bh; y++)
                    CopyMem(bd.Scan0 + y * bd.Stride, m.pData + (int)(y * m.RowPitch), (IntPtr)(bw * 4));
                bmp.UnlockBits(bd);
                fUnmap(ctx, stag, 0);
                temImagem = true;
                quadros++;
                if (AoQuadro != null) AoQuadro(bmp); else bmp.Dispose();
            }
            // agenda em ritmo fixo (proximo += intervalo); atrasada (tela parada, pausa) recomeca de agora
            DateTime agora = DateTime.Now, porRitmo = proximo.AddMilliseconds(intervalo);
            proximo = porRitmo < agora ? agora.AddMilliseconds(intervalo) : porRitmo;
            MedirFps(ref quadros, ref janela);
        }
        Liberar();
    }

    void MedirFps(ref int quadros, ref DateTime janela) {
        double s = (DateTime.Now - janela).TotalSeconds;
        if (s >= 1) { FpsMedido = quadros / s; quadros = 0; janela = DateTime.Now; if (AoStatus != null) AoStatus(); }
    }
}

public class RtJanela : Form {
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    // clique remoto
    [StructLayout(LayoutKind.Sequential)] struct PT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public MOUSEINPUT mi; }   // x64: 40 bytes (MOUSEINPUT e o maior da union)
    [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out PT p);
    [DllImport("user32.dll")] static extern bool GetClipCursor(out RECT r);
    [DllImport("user32.dll")] static extern bool ClipCursor(ref RECT r);
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] static extern bool ClipCursorNulo(IntPtr r);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT r, IntPtr l);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);

    const string CHAVE = @"Software\OLGA\Retorno";
    RtCaptura cap = new RtCaptura();
    Thread th;
    Bitmap img;
    readonly object trava = new object();
    bool info = true, saindo, mouseDentro;
    int guias;   // 0 nenhuma, 1 Flat 1.85, 2 Scope 2.39, 3 as duas
    double aspecto = 16.0 / 9.0;
    System.Windows.Forms.Timer tmrTelas = new System.Windows.Forms.Timer();
    System.Windows.Forms.Timer tmrMouse = new System.Windows.Forms.Timer();
    ContextMenuStrip menu = new ContextMenuStrip();
    ToolStripMenuItem miMostrar, miTopo, miInfo;
    ToolStripMenuItem[] miFps, miGuias;
    static readonly int[] FPS = { 10, 24, 30 };
    static readonly string[] GUIAS = { "Sem guias", "Guia Flat 1.85", "Guia Scope 2.39", "Guias Flat e Scope" };
    static Color LARANJA = Color.FromArgb(255, 140, 0);
    static Color AZUL = Color.FromArgb(0, 120, 215);
    public NotifyIcon Tray = new NotifyIcon();
    IntPtr hIcone = IntPtr.Zero;
    string chaveIcone = "";
    Rectangle btnMin = Rectangle.Empty;
    bool estavaVisivel;
    // painel da Barra OLGA
    bool encaixado, visivelAntes, topoAntes;
    Rectangle soltoBounds;
    // clique remoto
    Rectangle ultQuadro = Rectangle.Empty;
    bool remPendente;
    Point remAlvo, remMarca;
    MouseButtons remBotao;
    int remCliques;
    DateTime remDesde, remMarcaAte = DateTime.MinValue;
    System.Windows.Forms.Timer tmrRemoto = new System.Windows.Forms.Timer();

    public RtJanela() {
        Text = "Retorno (OLGA)";
        FormBorderStyle = FormBorderStyle.None;
        BackColor = Color.Black;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        MinimumSize = new Size(160, 90);
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);

        RegistryKey k = Registry.CurrentUser.CreateSubKey(CHAVE);
        Rectangle wa = Screen.PrimaryScreen.WorkingArea;
        int w = (int)k.GetValue("W", 480), h = (int)k.GetValue("H", 270);
        int x = (int)k.GetValue("X", wa.Right - w - 20), y = (int)k.GetValue("Y", wa.Bottom - h - 20);
        Bounds = new Rectangle(x, y, w, h);
        bool visivel = false;
        foreach (Screen s in Screen.AllScreens) if (s.WorkingArea.IntersectsWith(Bounds)) visivel = true;
        if (!visivel) Bounds = new Rectangle(wa.Right - w - 20, wa.Bottom - h - 20, w, h);
        TopMost = (int)k.GetValue("Topo", 1) == 1;
        info = (int)k.GetValue("Info", 1) == 1;
        guias = Math.Max(0, Math.Min(3, (int)k.GetValue("Guias", 0)));
        cap.Fps = (int)k.GetValue("Fps", 24);
        estavaVisivel = (int)k.GetValue("Visivel", 1) == 1;
        k.Close();

        miMostrar = new ToolStripMenuItem("Mostrar retorno", null, delegate { Alternar(); });
        miTopo = new ToolStripMenuItem("Sempre no topo", null, delegate { TopMost = !TopMost; Salvar(); });
        miInfo = new ToolStripMenuItem("Mostrar informacoes", null, delegate { info = !info; Salvar(); Invalidate(); });
        menu.Items.Add(miMostrar);
        var miDica = new ToolStripMenuItem("Ctrl+clique na imagem: clica no projetor"); miDica.Enabled = false;
        menu.Items.Add(miDica);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(miTopo);
        menu.Items.Add(miInfo);
        menu.Items.Add(new ToolStripSeparator());
        miGuias = new ToolStripMenuItem[GUIAS.Length];
        for (int i = 0; i < GUIAS.Length; i++) {
            int gi = i;
            miGuias[i] = new ToolStripMenuItem(GUIAS[i], null, delegate { guias = gi; Salvar(); Invalidate(); });
            menu.Items.Add(miGuias[i]);
        }
        menu.Items.Add(new ToolStripSeparator());
        miFps = new ToolStripMenuItem[FPS.Length];
        for (int i = 0; i < FPS.Length; i++) {
            int f = FPS[i];
            miFps[i] = new ToolStripMenuItem(f + " quadros/s", null, delegate { cap.Fps = f; Salvar(); });
            menu.Items.Add(miFps[i]);
        }
        menu.Opening += delegate {
            miMostrar.Checked = Visible; miTopo.Checked = TopMost; miInfo.Checked = info;
            for (int i = 0; i < FPS.Length; i++) miFps[i].Checked = FPS[i] == cap.Fps;
            for (int i = 0; i < GUIAS.Length; i++) miGuias[i].Checked = i == guias;
        };
        ContextMenuStrip = menu;
        Tray.ContextMenuStrip = menu;
        Tray.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) Alternar(); };

        cap.Alvo = TelaAlvo();
        cap.Pausado = true;
        cap.AoQuadro = Receber;
        cap.AoStatus = delegate { try { BeginInvoke((MethodInvoker)delegate { AtualizarIcone(); Invalidate(); }); } catch { } };
        th = new Thread(cap.Rodar);
        th.IsBackground = true;
        th.Priority = ThreadPriority.BelowNormal;
        th.Start();

        tmrTelas.Interval = 2000;
        tmrTelas.Tick += delegate { cap.Alvo = TelaAlvo(); AtualizarIcone(); };
        tmrTelas.Start();
        // o botao de minimizar so aparece com o mouse sobre a imagem
        tmrMouse.Interval = 150;
        tmrMouse.Tick += delegate {
            bool d = Visible && Bounds.Contains(Cursor.Position);
            if (d != mouseDentro) { mouseDentro = d; Invalidate(); }
            // com Ctrl apertado sobre a imagem, mira (clique remoto)
            if (d) {
                Point pc = PointToClient(Cursor.Position);
                Cursor c = (ModifierKeys & Keys.Control) != 0 && ultQuadro.Contains(pc) ? Cursors.Cross
                    : (btnMin.Contains(pc) ? Cursors.Hand : Cursors.Default);
                if (Cursor != c) Cursor = c;
            }
        };
        tmrRemoto.Interval = 30;
        tmrRemoto.Tick += delegate { RemotoTick(); };
        tmrMouse.Start();

        CreateHandle();   // BeginInvoke da captura precisa do handle mesmo com a janela escondida
        AtualizarIcone();
        Tray.Visible = true;
    }

    public bool EstavaVisivel() { return estavaVisivel; }

    // 3 = encaixar embaixo da barra (retangulo no registro), 4 = soltar (volta como estava)
    public void Painel(int cmd) {
        if (cmd == 3) {
            Rectangle r;
            try {
                RegistryKey k = Registry.CurrentUser.OpenSubKey(@"Software\OLGA\BarraOLGA");
                string v = k == null ? null : k.GetValue("Painel_Retorno") as string;
                if (k != null) k.Close();
                string[] p = v.Split(',');
                r = new Rectangle(int.Parse(p[0]), int.Parse(p[1]), int.Parse(p[2]), int.Parse(p[3]));
            } catch { return; }
            if (!encaixado) { visivelAntes = Visible; soltoBounds = Bounds; topoAntes = TopMost; encaixado = true; }
            MinimumSize = new Size(16, 16);
            Bounds = r;
            TopMost = true;
            cap.Pausado = false;
            if (!Visible) Show();
            TopMost = false; TopMost = true;
        } else if (cmd == 4) {
            if (!encaixado) return;
            encaixado = false;
            if (!visivelAntes) { Hide(); cap.Pausado = true; }
            MinimumSize = new Size(160, 90);
            Bounds = soltoBounds;
            TopMost = topoAntes;
        }
        btnMin = Rectangle.Empty;
        AtualizarIcone();
        Invalidate();
    }

    public void Alternar() {
        if (encaixado) return;   // preso na Barra OLGA: so o botao do painel na barra fecha
        if (Visible) { Hide(); cap.Pausado = true; }
        else { cap.Pausado = false; Show(); Activate(); }
        Salvar();
        AtualizarIcone();
    }

    void Sair() {
        Salvar();   // grava "Visivel" antes de marcar a saida
        saindo = true;
        cap.Parar = true;
        tmrTelas.Stop(); tmrMouse.Stop();
        if (th != null) th.Join(1500);
        Tray.Visible = false;
        Application.Exit();
    }

    static string TelaAlvo() {
        foreach (Screen s in Screen.AllScreens) if (!s.Primary) return s.DeviceName;
        return null;
    }

    string NomeTela() { return (cap.Alvo ?? "").Replace(@"\\.\", ""); }

    void Receber(Bitmap b) {
        Bitmap velho;
        lock (trava) { velho = img; img = b; }
        if (velho != null) velho.Dispose();
        try { BeginInvoke((MethodInvoker)Invalidate); } catch { }
    }

    // ---------- icone: telinha azul; miolo laranja com o retorno aberto ----------
    void AtualizarIcone() {
        bool tem = cap.Alvo != null;
        string dica = !tem ? "Retorno: sem segunda tela"
            : "Retorno do projetor (" + NomeTela() + (cap.Modo != "" ? " " + cap.Modo : "") + ")" + (Visible ? "" : " - clique para abrir");
        if (dica.Length > 63) dica = dica.Substring(0, 60) + "...";
        try { if (Tray.Text != dica) Tray.Text = dica; } catch { }
        int s = SystemInformation.SmallIconSize.Width;
        string chave = s + "/" + Visible + "/" + tem;
        if (chave == chaveIcone) return;
        chaveIcone = chave;
        using (Bitmap bmp = new Bitmap(s, s)) {
            using (Graphics g = Graphics.FromImage(bmp)) {
                g.Clear(Color.Transparent);
                g.SmoothingMode = SmoothingMode.None;
                int m = Math.Max(1, s / 16);
                int esp = Math.Max(2, s / 8);
                Rectangle tela = new Rectangle(0, m, s - 1, s * 11 / 16);
                using (SolidBrush fundo = new SolidBrush(Visible ? LARANJA : Color.FromArgb(30, 30, 30))) g.FillRectangle(fundo, tela);
                using (Pen p = new Pen(tem ? AZUL : Color.FromArgb(120, 120, 120), esp)) {
                    p.Alignment = PenAlignment.Inset;
                    g.DrawRectangle(p, tela);
                }
                // pezinho do monitor
                using (SolidBrush b = new SolidBrush(tem ? AZUL : Color.FromArgb(120, 120, 120))) {
                    int py = tela.Bottom + m;
                    g.FillRectangle(b, s / 2 - esp / 2, py, esp, Math.Max(1, s - py - esp));
                    g.FillRectangle(b, s / 4, s - esp, s / 2, esp);
                }
                // seta de retorno (play) no miolo
                int cx = s / 2, cy = tela.Top + tela.Height / 2, r = Math.Max(2, s / 6);
                using (SolidBrush b = new SolidBrush(Visible ? Color.White : LARANJA))
                    g.FillPolygon(b, new Point[] { new Point(cx - r + 1, cy - r), new Point(cx - r + 1, cy + r), new Point(cx + r, cy) });
            }
            IntPtr h = bmp.GetHicon();
            Tray.Icon = Icon.FromHandle(h);
            if (hIcone != IntPtr.Zero) DestroyIcon(hIcone);
            hIcone = h;
        }
    }

    // ---------- desenho ----------
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.Clear(Color.Black);
        Rectangle area = ClientRectangle;
        Rectangle quadro = Rectangle.Empty;
        lock (trava) {
            if (img != null && cap.Status == "ok") {
                aspecto = (double)img.Width / img.Height;
                double r = Math.Min((double)area.Width / img.Width, (double)area.Height / img.Height);
                int dw = (int)(img.Width * r), dh = (int)(img.Height * r);
                quadro = new Rectangle((area.Width - dw) / 2, (area.Height - dh) / 2, dw, dh);
                g.InterpolationMode = InterpolationMode.Bilinear;
                g.PixelOffsetMode = PixelOffsetMode.Half;
                g.DrawImage(img, quadro);
                g.PixelOffsetMode = PixelOffsetMode.Default;
            }
        }
        ultQuadro = quadro;
        if (remPendente || DateTime.Now < remMarcaAte) {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Color c = remPendente ? LARANJA : Color.FromArgb(40, 210, 70);
            using (Pen p = new Pen(Color.Black, 4)) g.DrawEllipse(p, remMarca.X - 9, remMarca.Y - 9, 18, 18);
            using (Pen p = new Pen(c, 2)) {
                g.DrawEllipse(p, remMarca.X - 9, remMarca.Y - 9, 18, 18);
                g.DrawLine(p, remMarca.X - 14, remMarca.Y, remMarca.X - 5, remMarca.Y); g.DrawLine(p, remMarca.X + 5, remMarca.Y, remMarca.X + 14, remMarca.Y);
                g.DrawLine(p, remMarca.X, remMarca.Y - 14, remMarca.X, remMarca.Y - 5); g.DrawLine(p, remMarca.X, remMarca.Y + 5, remMarca.X, remMarca.Y + 14);
            }
            if (remPendente && remCliques == 2)
                using (Font f2 = new Font("Segoe UI", 7f, FontStyle.Bold)) TextRenderer.DrawText(g, "2x", f2, new Point(remMarca.X + 10, remMarca.Y - 20), c);
            g.SmoothingMode = SmoothingMode.Default;
        }
        if (!quadro.IsEmpty && guias != 0) {
            if ((guias & 1) != 0) Guia(g, quadro, 1.85, Color.FromArgb(200, 0, 200, 255), "1.85");
            if ((guias & 2) != 0) Guia(g, quadro, 2.39, Color.FromArgb(200, 255, 140, 0), "2.39");
        }
        using (Font f = new Font("Segoe UI", 8f)) {
            if (cap.Status != "ok") {
                using (Font fb = new Font("Segoe UI", 10f, FontStyle.Bold))
                    TextRenderer.DrawText(g, "PROJETOR: " + cap.Status, fb, area, LARANJA,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak);
            } else if (info) {
                string t = NomeTela() + "  " + cap.Modo + "  |  " + cap.FpsMedido.ToString("0") + "/" + cap.Fps + " qps";
                Size sz = TextRenderer.MeasureText(t, f);
                Rectangle fundo = new Rectangle(4, area.Height - sz.Height - 6, sz.Width + 6, sz.Height + 2);
                using (SolidBrush b = new SolidBrush(Color.FromArgb(150, 0, 0, 0))) g.FillRectangle(b, fundo);
                TextRenderer.DrawText(g, t, f, new Point(fundo.X + 3, fundo.Y + 1), LARANJA);
            }
        }
        // botao minimizar (recolhe para o icone da bandeja / Barra OLGA); encaixado na barra nao tem
        btnMin = encaixado ? Rectangle.Empty : new Rectangle(area.Width - 30, 4, 26, 20);
        if (mouseDentro && !encaixado) {
            bool sobre = btnMin.Contains(PointToClient(Cursor.Position));
            using (SolidBrush b = new SolidBrush(sobre ? Color.FromArgb(220, 255, 140, 0) : Color.FromArgb(170, 0, 0, 0))) g.FillRectangle(b, btnMin);
            using (Pen p = new Pen(sobre ? Color.Black : LARANJA, 2))
                g.DrawLine(p, btnMin.X + 7, btnMin.Y + 13, btnMin.Right - 7, btnMin.Y + 13);
        }
        using (Pen p = new Pen(Color.FromArgb(60, 60, 60))) g.DrawRectangle(p, 0, 0, area.Width - 1, area.Height - 1);
    }

    static void Guia(Graphics g, Rectangle q, double prop, Color c, string rotulo) {
        // proporcao da imagem do projetor x proporcao da guia: barras em cima/baixo ou nas laterais
        double atual = (double)q.Width / q.Height;
        using (Pen p = new Pen(c, 1)) {
            p.DashStyle = DashStyle.Dash;
            using (Font f = new Font("Segoe UI", 7f)) {
                if (prop > atual) {
                    int h = (int)Math.Round(q.Width / prop), y0 = q.Y + (q.Height - h) / 2;
                    g.DrawLine(p, q.X, y0, q.Right - 1, y0);
                    g.DrawLine(p, q.X, y0 + h, q.Right - 1, y0 + h);
                    TextRenderer.DrawText(g, rotulo, f, new Point(q.Right - 28, y0 + 1), c);
                } else {
                    int w = (int)Math.Round(q.Height * prop), x0 = q.X + (q.Width - w) / 2;
                    g.DrawLine(p, x0, q.Y, x0, q.Bottom - 1);
                    g.DrawLine(p, x0 + w, q.Y, x0 + w, q.Bottom - 1);
                    TextRenderer.DrawText(g, rotulo, f, new Point(x0 + 2, q.Y + 2), c);
                }
            }
        }
    }

    protected override void OnResize(EventArgs e) { base.OnResize(e); cap.LarguraDesejada = ClientSize.Width; }
    protected override void OnResizeEnd(EventArgs e) { base.OnResizeEnd(e); Salvar(); }

    void Salvar() {
        try {
            RegistryKey k = Registry.CurrentUser.CreateSubKey(CHAVE);
            if (encaixado) {   // no painel: posicao, tamanho, topo e aberta ficam como estavam soltos
                k.SetValue("Info", info ? 1 : 0); k.SetValue("Fps", cap.Fps); k.SetValue("Guias", guias);
                k.Close(); return;
            }
            k.SetValue("X", Left); k.SetValue("Y", Top); k.SetValue("W", Width); k.SetValue("H", Height);
            k.SetValue("Topo", TopMost ? 1 : 0); k.SetValue("Info", info ? 1 : 0); k.SetValue("Fps", cap.Fps);
            k.SetValue("Guias", guias);
            if (!saindo) k.SetValue("Visivel", Visible ? 1 : 0);
            k.Close();
        } catch { }
    }

    protected override void OnFormClosing(FormClosingEventArgs e) {
        if (!saindo && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Alternar(); return; }
        if (encaixado) Painel(4);   // grava o estado de solto, nao o do painel
        saindo = true;
        Salvar();
        cap.Parar = true;
        tmrTelas.Stop(); tmrMouse.Stop();
        if (th != null) th.Join(1500);
        Tray.Visible = false;
        base.OnFormClosing(e);
    }

    protected override void OnFormClosed(FormClosedEventArgs e) {
        base.OnFormClosed(e);
        Application.Exit();
    }

    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e);
        // Ctrl+clique: clique remoto no projetor (vale tambem encaixado na barra)
        if ((ModifierKeys & Keys.Control) != 0 && (e.Button == MouseButtons.Left || e.Button == MouseButtons.Right)) { RemotoMarcar(e); return; }
        if (e.Button != MouseButtons.Left || encaixado) return;
        if (btnMin.Contains(e.Location)) { Alternar(); return; }
        ReleaseCapture();
        SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero);
        Salvar();
    }

    // ---------- clique remoto ----------
    // retangulo do monitor (pelo nome do dispositivo), lido ao vivo (Screen.AllScreens fica em cache)
    static bool RetMonitor(string dev, out Rectangle r) {
        Rectangle achado = Rectangle.Empty;
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate (IntPtr h, IntPtr dc, ref RECT rr, IntPtr l) {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(mi);
            if (GetMonitorInfo(h, ref mi) && mi.szDevice == dev)
                achado = new Rectangle(mi.rcMonitor.L, mi.rcMonitor.T, mi.rcMonitor.R - mi.rcMonitor.L, mi.rcMonitor.B - mi.rcMonitor.T);
            return true;
        }, IntPtr.Zero);
        r = achado;
        return !r.IsEmpty;
    }

    void RemotoMarcar(MouseEventArgs e) {
        if (ultQuadro.IsEmpty || !ultQuadro.Contains(e.Location) || cap.Alvo == null) return;
        Rectangle mon;
        if (!RetMonitor(cap.Alvo, out mon)) return;
        double fx = (e.X - ultQuadro.X + 0.5) / ultQuadro.Width, fy = (e.Y - ultQuadro.Y + 0.5) / ultQuadro.Height;
        Point alvo = new Point(mon.X + Math.Min(mon.Width - 1, (int)(fx * mon.Width)), mon.Y + Math.Min(mon.Height - 1, (int)(fy * mon.Height)));
        // segundo clique do duplo clique (mesmo botao, ainda esperando o Ctrl): vira 2 cliques no primeiro ponto
        if (remPendente && e.Clicks >= 2 && remBotao == e.Button) remCliques = 2;
        else { remAlvo = alvo; remBotao = e.Button; remCliques = 1; remMarca = e.Location; }
        remPendente = true; remDesde = DateTime.Now;
        tmrRemoto.Start();
        Invalidate();
    }

    void RemotoTick() {
        if (remPendente) {
            bool ctrl = (GetAsyncKeyState(0x11) & 0x8000) != 0;
            bool botao = (GetAsyncKeyState(0x01) & 0x8000) != 0 || (GetAsyncKeyState(0x02) & 0x8000) != 0;
            if ((DateTime.Now - remDesde).TotalSeconds > 6) { remPendente = false; tmrRemoto.Stop(); Invalidate(); return; }   // desistiu
            if (ctrl || botao) return;   // so depois de soltar o Ctrl (e o botao)
            remPendente = false;
            try { RemotoClicar(remAlvo, remBotao == MouseButtons.Right, remCliques); } catch { }
            remMarcaAte = DateTime.Now.AddMilliseconds(900);
            Invalidate();
            return;
        }
        if (DateTime.Now >= remMarcaAte) { tmrRemoto.Stop(); Invalidate(); }
    }

    static INPUT Mov(uint flags, int x, int y) {
        // coordenadas absolutas na area de trabalho virtual (todas as telas), 0..65535
        int vx = GetSystemMetrics(76), vy = GetSystemMetrics(77), vw = GetSystemMetrics(78), vh = GetSystemMetrics(79);
        var i = new INPUT(); i.type = 0;
        i.mi.dx = (int)Math.Round((x - vx) * 65535.0 / Math.Max(1, vw - 1));
        i.mi.dy = (int)Math.Round((y - vy) * 65535.0 / Math.Max(1, vh - 1));
        i.mi.flags = flags | 0x0001 | 0x8000 | 0x4000;   // MOVE | ABSOLUTE | VIRTUALDESK
        return i;
    }

    static void RemotoClicar(Point alvo, bool direito, int cliques) {
        uint down = direito ? 0x0008u : 0x0002u, up = direito ? 0x0010u : 0x0004u;
        using (var mx = new Mutex(true, @"Local\OLGA_CliqueRemoto")) {
            PT orig; GetCursorPos(out orig);
            RECT clip; bool temClip = GetClipCursor(out clip);
            ClipCursorNulo(IntPtr.Zero);
            // tudo num SendInput so: vai, clica (cada evento leva a posicao), volta
            var l = new System.Collections.Generic.List<INPUT>();
            l.Add(Mov(0, alvo.X, alvo.Y));
            for (int c = 0; c < cliques; c++) { l.Add(Mov(down, alvo.X, alvo.Y)); l.Add(Mov(up, alvo.X, alvo.Y)); }
            l.Add(Mov(0, orig.X, orig.Y));
            SendInput((uint)l.Count, l.ToArray(), Marshal.SizeOf(typeof(INPUT)));
            // espera o Windows processar (o ponteiro de volta ao lugar) e devolve a trava
            Thread.Sleep(20);
            DateTime lim = DateTime.Now.AddMilliseconds(300);
            PT p;
            while (DateTime.Now < lim && GetCursorPos(out p) && (p.X != orig.X || p.Y != orig.Y)) Thread.Sleep(5);
            if (temClip) ClipCursor(ref clip);
        }
    }

    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        Cursor = (ModifierKeys & Keys.Control) != 0 && ultQuadro.Contains(e.Location) ? Cursors.Cross
            : (btnMin.Contains(e.Location) ? Cursors.Hand : Cursors.Default);
        Invalidate(btnMin);
    }

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }

    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x7B && (ModifierKeys & Keys.Control) != 0) return;   // Ctrl+direito = clique remoto, sem menu
        if (m.Msg == 0x214) { // WM_SIZING: mantem a proporcao do projetor
            RECT r = (RECT)Marshal.PtrToStructure(m.LParam, typeof(RECT));
            int lado = m.WParam.ToInt32();
            int w = r.R - r.L, h = r.B - r.T;
            if (lado == 3 || lado == 6) { // cima / baixo: altura manda
                w = (int)Math.Round(h * aspecto); r.R = r.L + w;
            } else {
                h = (int)Math.Round(w / aspecto);
                if (lado == 4 || lado == 5) r.T = r.B - h; else r.B = r.T + h;
            }
            Marshal.StructureToPtr(r, m.LParam, false);
            m.Result = (IntPtr)1;
            return;
        }
        base.WndProc(ref m);
        if (m.Msg == 0x84 && (int)m.Result == 1 && !encaixado && (ModifierKeys & Keys.Control) == 0) { // bordas viram alca de redimensionar
            long lp = m.LParam.ToInt64();
            Point p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
            if (btnMin.Contains(p)) return;
            int b = 7;
            bool esq = p.X < b, dir = p.X >= ClientSize.Width - b, cima = p.Y < b, baixo = p.Y >= ClientSize.Height - b;
            if (dir && baixo) m.Result = (IntPtr)17;
            else if (esq && baixo) m.Result = (IntPtr)16;
            else if (dir && cima) m.Result = (IntPtr)14;
            else if (esq && cima) m.Result = (IntPtr)13;
            else if (dir) m.Result = (IntPtr)11;
            else if (esq) m.Result = (IntPtr)10;
            else if (baixo) m.Result = (IntPtr)15;
            else if (cima) m.Result = (IntPtr)12;
        }
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_Retorno')
if (-not $mutex.WaitOne(0)) { exit }

[RtJanela]::SetProcessDPIAware() | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()
$rt = New-Object RtJanela
if ($rt.EstavaVisivel()) { $rt.Alternar() }

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try {
    . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($rt.Tray, 'Retorno', 54)
    # painel da barra: encaixar (3) / soltar (4)
    [OlgaBarCliente]::AoComando = [Action[int]]{ param($c) $rt.Painel($c) }
} catch { }

[System.Windows.Forms.Application]::Run()

$rt.Tray.Visible = $false
$rt.Tray.Dispose()
$mutex.ReleaseMutex()
