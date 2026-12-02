# VUMeter.ps1 - VU meter da saida de audio padrao do Windows
# Icone da bandeja = mini VU ao vivo (uma barrinha por canal).
# Clique esquerdo: mostra/esconde a janela do medidor. Clique direito (bandeja ou janela): menu.
# Janela: uma barra por canal (L R C LFE Ls Rs...), escala em dBFS, pico segurado, aviso de CLIP
# e nome do canal em vermelho quando ele fica mudo enquanto os outros tocam (falso 5.1 etc.).
# Arrastar pela janela move; puxar as bordas redimensiona. Posicao e tamanho ficam salvos.
# Painel da Barra OLGA: "encaixar" (BarraCliente, comando 3) leva a janela para baixo da barra, ao lado do
# Retorno (retangulo em HKCU\Software\OLGA\BarraOLGA, Painel_VUMeter); "soltar" (4) devolve como estava.
# Le o medidor de pico do proprio Windows (IAudioMeterInformation, o mesmo do painel de som):
# nao captura o audio. Segue a saida padrao (troca junto com o AlternarAudio).
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using Microsoft.Win32;

[StructLayout(LayoutKind.Sequential)]
public struct VuPROPERTYKEY { public Guid fmtid; public int pid; }

[StructLayout(LayoutKind.Sequential)]
public struct VuPROPVARIANT { public short vt; public short r1, r2, r3; public IntPtr p; public int p2; }

[Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IVuPropertyStore {
    int GetCount(out int c);
    int GetAt(int i, out VuPROPERTYKEY k);
    int GetValue(ref VuPROPERTYKEY k, out VuPROPVARIANT v);
    int SetValue(ref VuPROPERTYKEY k, ref VuPROPVARIANT v);
    int Commit();
}

[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IVuDevice {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int access, out IVuPropertyStore ps);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetState(out int st);
}

[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IVuEnumerator {
    int EnumAudioEndpoints(int flow, int mask, out IntPtr col);
    int GetDefaultAudioEndpoint(int flow, int role, out IVuDevice d);
    int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IVuDevice d);
}

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
class VuEnumeratorCo { }

[Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IVuMeter {
    int GetPeakValue(out float p);
    int GetMeteringChannelCount(out uint n);
    int GetChannelsPeakValues(uint n, [In, Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] float[] v);
    int QueryHardwareSupport(out uint m);
}

[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IVuVolume {
    int RegisterControlChangeNotify(); int UnregisterControlChangeNotify(); int GetChannelCount();
    int SetMasterVolumeLevel(); int SetMasterVolumeLevelScalar(); int GetMasterVolumeLevel();
    int GetMasterVolumeLevelScalar(); int SetChannelVolumeLevel(); int SetChannelVolumeLevelScalar();
    int GetChannelVolumeLevel(); int GetChannelVolumeLevelScalar();
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool mudo, ref Guid ctx);
    int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mudo);
}

public class OlgaVuForm : Form {
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref VuPROPVARIANT v);

    const double PISO = -60.0;      // escala da janela
    const double PISO_ICONE = -48.0; // escala do icone (mais movimento)
    const double QUEDA = 20.0;      // dB/s de retorno da barra
    const string REG = @"Software\OLGA\VUMeter";

    NotifyIcon tray;
    Timer tmr;
    string devId = null, devNome = "";
    IVuMeter meter; IVuVolume vol;
    bool mudo = false;
    int nCh = 0;
    float[] bruto = new float[0];
    double[] disp = new double[0], pico = new double[0];
    DateTime[] picoT = new DateTime[0], sinalT = new DateTime[0], clipT = new DateTime[0];
    string[] nomes = new string[0];
    DateTime ultimoTick, ultimoDev = DateTime.MinValue, ultimaBandeja = DateTime.MinValue;
    IntPtr hIcone = IntPtr.Zero;
    string chaveIcone = null;
    bool saindo = false;
    // painel da Barra OLGA
    bool encaixado, visivelAntes, topoAntes;
    Rectangle soltoBounds;

    // 3 = encaixar embaixo da barra (retangulo no registro), 4 = soltar (volta como estava)
    public void Painel(int cmd) {
        if (cmd == 3) {
            Rectangle r;
            try {
                RegistryKey k = Registry.CurrentUser.OpenSubKey(@"Software\OLGA\BarraOLGA");
                string v = k == null ? null : k.GetValue("Painel_VUMeter") as string;
                if (k != null) k.Close();
                string[] p = v.Split(',');
                r = new Rectangle(int.Parse(p[0]), int.Parse(p[1]), int.Parse(p[2]), int.Parse(p[3]));
            } catch { return; }
            if (!encaixado) { visivelAntes = Visible; soltoBounds = Bounds; topoAntes = TopMost; encaixado = true; }
            MinimumSize = new Size(16, 16);
            Bounds = r;
            TopMost = true;
            if (!Visible) Show();
            TopMost = false; TopMost = true;
        } else if (cmd == 4) {
            if (!encaixado) return;
            encaixado = false;
            if (!visivelAntes) Hide();
            MinimumSize = new Size(100, 140);
            Bounds = soltoBounds;
            TopMost = topoAntes;
        }
        btnRecolher = Rectangle.Empty;
        Invalidate();
    }

    Color cVerde = Color.FromArgb(40, 200, 80), cAmarelo = Color.FromArgb(240, 190, 30), cVermelho = Color.FromArgb(235, 45, 45);
    Color cVerdeOff = Color.FromArgb(22, 48, 28), cAmareloOff = Color.FromArgb(52, 45, 18), cVermelhoOff = Color.FromArgb(55, 22, 22);

    public OlgaVuForm(NotifyIcon t) {
        tray = t;
        Text = "VU meter (OLGA)";
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        SetStyle(ControlStyles.ResizeRedraw | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        BackColor = Color.FromArgb(18, 18, 18);
        Font = new Font("Segoe UI", 8f);
        MinimumSize = new Size(100, 140);
        Opacity = 0.96;
        Carregar();
        ResizeEnd += delegate { Salvar(); };
        ultimoTick = DateTime.Now;
        tmr = new Timer();
        tmr.Interval = 33;
        tmr.Tick += Tick;
        tmr.Start();
    }

    // janela de ferramenta (fora do Alt+Tab) que nao rouba o foco
    protected override CreateParams CreateParams {
        get { CreateParams cp = base.CreateParams; cp.ExStyle |= 0x80 | 0x08000000; return cp; }
    }
    protected override bool ShowWithoutActivation { get { return true; } }

    // ---------- configuracao salva ----------
    void Carregar() {
        int x = int.MinValue, y = 0, w = 230, h = 270; bool topo = true;
        try {
            RegistryKey k = Registry.CurrentUser.OpenSubKey(REG);
            if (k != null) {
                x = int.Parse((string)k.GetValue("X", int.MinValue.ToString()));
                y = int.Parse((string)k.GetValue("Y", "0"));
                w = int.Parse((string)k.GetValue("W", "230"));
                h = int.Parse((string)k.GetValue("H", "270"));
                topo = (string)k.GetValue("Topo", "1") == "1";
                k.Close();
            }
        } catch { x = int.MinValue; }
        Size = new Size(Math.Max(100, w), Math.Max(140, h));
        TopMost = topo;
        Rectangle r = new Rectangle(x, y, Width, Height);
        bool naTela = false;
        if (x != int.MinValue) foreach (Screen s in Screen.AllScreens) if (s.WorkingArea.IntersectsWith(r)) naTela = true;
        if (!naTela) {
            Rectangle wa = Screen.PrimaryScreen.WorkingArea;
            r = new Rectangle(wa.Right - Width - 12, wa.Bottom - Height - 12, Width, Height);
        }
        Location = r.Location;
    }

    public void Salvar() {
        if (encaixado) return;   // no painel: fica gravado o estado de solto
        try {
            RegistryKey k = Registry.CurrentUser.CreateSubKey(REG);
            k.SetValue("X", Left.ToString()); k.SetValue("Y", Top.ToString());
            k.SetValue("W", Width.ToString()); k.SetValue("H", Height.ToString());
            k.SetValue("Topo", TopMost ? "1" : "0");
            k.SetValue("Visivel", Visible ? "1" : "0");
            k.Close();
        } catch { }
    }

    public bool EstavaVisivel() {
        try {
            RegistryKey k = Registry.CurrentUser.OpenSubKey(REG);
            if (k == null) return false;
            bool v = (string)k.GetValue("Visivel", "0") == "1";
            k.Close(); return v;
        } catch { return false; }
    }

    public void Alternar() {
        if (encaixado) return;   // preso na Barra OLGA: so o botao do painel na barra fecha
        if (Visible) Hide(); else { Show(); if (TopMost) { TopMost = false; TopMost = true; } }
        Salvar();
    }

    public void SempreNaFrente(bool sim) { TopMost = sim; Salvar(); }

    public void ZerarPicos() {
        DateTime agora = DateTime.Now;
        for (int i = 0; i < nCh; i++) { pico[i] = PISO - 1; clipT[i] = DateTime.MinValue; sinalT[i] = agora; }
    }

    public string Dispositivo { get { return devNome; } }
    public int Canais { get { return nCh; } }

    public void Encerrar() {
        if (encaixado) Painel(4);
        saindo = true;
        tmr.Stop();
        Salvar();
        if (hIcone != IntPtr.Zero) { DestroyIcon(hIcone); hIcone = IntPtr.Zero; }
    }

    protected override void OnFormClosing(FormClosingEventArgs e) {
        if (!saindo && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); Salvar(); return; }
        base.OnFormClosing(e);
    }

    // ---------- mover e redimensionar sem borda ----------
    Rectangle btnRecolher = Rectangle.Empty;
    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        Cursor = btnRecolher.Contains(e.Location) ? Cursors.Hand : Cursors.Default;
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e);
        if (encaixado) return;
        if (e.Button == MouseButtons.Left && btnRecolher.Contains(e.Location)) { Alternar(); return; }
        if (e.Button == MouseButtons.Left) {
            ReleaseCapture();
            SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); // arrasta como barra de titulo
            Salvar();
        }
    }

    protected override void WndProc(ref Message m) {
        base.WndProc(ref m);
        if (m.Msg == 0x84 && (int)m.Result == 1 && !encaixado) { // WM_NCHITTEST em area cliente: bordas viram alca
            long lp = m.LParam.ToInt64();
            Point p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
            if (btnRecolher.Contains(p)) return;   // o botao de recolher fica no canto: nao vira alca de redimensionar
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

    // ---------- leitura do Windows ----------
    static string[] NomesCanais(int n) {
        if (n == 1) return new string[] { "M" };
        if (n == 2) return new string[] { "L", "R" };
        if (n == 4) return new string[] { "L", "R", "Ls", "Rs" };
        if (n == 6) return new string[] { "L", "R", "C", "LFE", "Ls", "Rs" };
        if (n == 8) return new string[] { "L", "R", "C", "LFE", "Lrs", "Rrs", "Lss", "Rss" };
        string[] r = new string[n];
        for (int i = 0; i < n; i++) r[i] = (i + 1).ToString();
        return r;
    }

    bool EhLfe(int i) { return nCh >= 6 && i == 3; }

    void DefinirCanais(int n) {
        if (n < 0) n = 0;
        if (n > 32) n = 32;
        if (n == nCh) return;
        nCh = n;
        bruto = new float[n]; disp = new double[n]; pico = new double[n];
        picoT = new DateTime[n]; sinalT = new DateTime[n]; clipT = new DateTime[n];
        DateTime agora = DateTime.Now;
        for (int i = 0; i < n; i++) { disp[i] = PISO - 1; pico[i] = PISO - 1; sinalT[i] = agora; clipT[i] = DateTime.MinValue; }
        nomes = NomesCanais(n);
        AtualizarDica();
    }

    void AtualizarDica() {
        string t;
        if (devId == null) t = "VU: sem saida de audio";
        else t = "VU: " + devNome + " (" + nCh + " canais)";
        if (t.Length > 63) t = t.Substring(0, 60) + "...";
        try { tray.Text = t; } catch { }
    }

    static string NomeDo(IVuDevice d) {
        try {
            IVuPropertyStore ps; d.OpenPropertyStore(0, out ps);
            VuPROPERTYKEY k = new VuPROPERTYKEY();
            k.fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"); k.pid = 14;
            VuPROPVARIANT v; ps.GetValue(ref k, out v);
            string s = Marshal.PtrToStringUni(v.p);
            PropVariantClear(ref v);
            return s ?? "";
        } catch { return ""; }
    }

    void ChecarDispositivo() {
        IVuDevice d = null;
        string id = null;
        try {
            IVuEnumerator en = (IVuEnumerator)(new VuEnumeratorCo());
            if (en.GetDefaultAudioEndpoint(0, 0, out d) == 0 && d != null) d.GetId(out id);
        } catch { id = null; }
        if (id == null) {
            if (devId != null) { devId = null; devNome = ""; meter = null; vol = null; DefinirCanais(0); AtualizarDica(); }
            return;
        }
        if (id != devId || meter == null) {
            devId = id; meter = null; vol = null;
            object o;
            Guid g = typeof(IVuMeter).GUID;
            try { if (d.Activate(ref g, 23, IntPtr.Zero, out o) == 0) meter = (IVuMeter)o; } catch { }
            g = typeof(IVuVolume).GUID;
            try { if (d.Activate(ref g, 23, IntPtr.Zero, out o) == 0) vol = (IVuVolume)o; } catch { }
            devNome = NomeDo(d);
            nCh = -1; // forca recriar
        }
        uint n = 0;
        try { if (meter != null) meter.GetMeteringChannelCount(out n); } catch { meter = null; }
        if (nCh == -1) { nCh = 0; DefinirCanais((int)n); }
        else DefinirCanais((int)n);
        bool m = false;
        try { if (vol != null) vol.GetMute(out m); } catch { }
        mudo = m;
        AtualizarDica();
    }

    void Tick(object s, EventArgs e) {
        DateTime agora = DateTime.Now;
        double dt = (agora - ultimoTick).TotalSeconds;
        if (dt > 0.5) dt = 0.5;
        ultimoTick = agora;
        if ((agora - ultimoDev).TotalMilliseconds > 700) { ultimoDev = agora; ChecarDispositivo(); }
        if (meter != null && nCh > 0) {
            try { meter.GetChannelsPeakValues((uint)nCh, bruto); }
            catch { meter = null; devId = null; for (int i = 0; i < nCh; i++) bruto[i] = 0f; }
        }
        for (int i = 0; i < nCh; i++) {
            double db = bruto[i] > 0.000001f ? 20.0 * Math.Log10(bruto[i]) : -120.0;
            if (bruto[i] >= 0.999f) clipT[i] = agora;
            if (db > -70) sinalT[i] = agora;
            if (db >= disp[i]) disp[i] = db; else disp[i] = Math.Max(db, disp[i] - QUEDA * dt);
            if (db >= pico[i]) { pico[i] = db; picoT[i] = agora; }
            else if ((agora - picoT[i]).TotalSeconds > 1.5) pico[i] = Math.Max(disp[i], pico[i] - 30.0 * dt);
        }
        if (Visible) Invalidate();
        AtualizarBandeja(agora);
    }

    // canal mudo ha 3 s enquanto outro (sem contar LFE) esta tocando
    bool CanalCalado(int i, DateTime agora) {
        if (nCh < 2 || EhLfe(i)) return false;
        if ((agora - sinalT[i]).TotalSeconds < 3) return false;
        for (int j = 0; j < nCh; j++)
            if (j != i && !EhLfe(j) && (agora - sinalT[j]).TotalSeconds < 0.5) return true;
        return false;
    }

    Color CorDb(double db, bool aceso) {
        if (db > -6) return aceso ? cVermelho : cVermelhoOff;
        if (db > -18) return aceso ? cAmarelo : cAmareloOff;
        return aceso ? cVerde : cVerdeOff;
    }

    // ---------- desenho da janela ----------
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        int W = ClientSize.Width, H = ClientSize.Height;
        DateTime agora = DateTime.Now;
        g.Clear(BackColor);
        using (Pen borda = new Pen(Color.FromArgb(60, 60, 60))) g.DrawRectangle(borda, 0, 0, W - 1, H - 1);

        string tit = devId == null ? "sem saida de audio" : devNome;
        TextFormatFlags ff = TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter;
        // botao de recolher (esconde a janela, igual ao clique no icone da bandeja)
        // (encaixado na Barra OLGA nao tem: fecha pelo botao do painel na barra)
        btnRecolher = encaixado ? Rectangle.Empty : new Rectangle(W - 22, 3, 18, 15);
        if (!encaixado) {
            using (SolidBrush b = new SolidBrush(Color.FromArgb(45, 45, 45))) g.FillRectangle(b, btnRecolher);
            using (Pen p = new Pen(Color.FromArgb(200, 200, 200), 2)) g.DrawLine(p, btnRecolher.X + 5, btnRecolher.Y + 10, btnRecolher.Right - 5, btnRecolher.Y + 10);
        }
        int wTit = encaixado ? W - 10 : W - 30;
        if (mudo) {
            TextRenderer.DrawText(g, "MUDO", Font, new Rectangle(W - 66, 3, 40, 15), cVermelho, ff | TextFormatFlags.Right);
            TextRenderer.DrawText(g, tit, Font, new Rectangle(6, 3, wTit - 44, 15), Color.FromArgb(150, 150, 150), ff);
        } else {
            TextRenderer.DrawText(g, tit, Font, new Rectangle(6, 3, wTit, 15), Color.FromArgb(150, 150, 150), ff);
        }
        if (nCh == 0) return;

        int topo = 36, base_ = H - 20, esq = 30, dir = W - 7;
        int alt = base_ - topo;
        if (alt < 20) return;

        // escala
        int[] marcas = { 0, -6, -12, -18, -24, -30, -40, -50, -60 };
        using (Pen tr = new Pen(Color.FromArgb(55, 55, 55))) {
            foreach (int db in marcas) {
                int y = base_ - (int)((db - PISO) / -PISO * alt);
                g.DrawLine(tr, esq - 4, y, esq - 1, y);
                TextRenderer.DrawText(g, db.ToString(), Font, new Rectangle(0, y - 7, esq - 5, 14), Color.FromArgb(120, 120, 120),
                    TextFormatFlags.Right | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            }
        }

        // barras
        int gap = 3;
        int bw = (dir - esq - gap * (nCh - 1)) / nCh;
        if (bw < 5) { gap = 1; bw = Math.Max(1, (dir - esq - gap * (nCh - 1)) / nCh); }
        int segH = alt >= 150 ? 4 : 3, passo = segH + 1;
        int nSeg = alt / passo;
        Font fNum = bw >= 30 ? Font : new Font("Segoe UI", 7f);
        for (int i = 0; i < nCh; i++) {
            int x = esq + i * (bw + gap);
            for (int k = 0; k < nSeg; k++) {
                double dbBaixo = PISO + (double)k / nSeg * -PISO;
                double dbAlto = PISO + (double)(k + 1) / nSeg * -PISO;
                bool aceso = disp[i] > dbBaixo;
                using (SolidBrush b = new SolidBrush(CorDb(dbAlto - 0.01, aceso)))
                    g.FillRectangle(b, x, base_ - (k + 1) * passo + 1, bw, segH);
            }
            // pico segurado
            if (pico[i] > PISO) {
                int yp = base_ - (int)((Math.Min(0, pico[i]) - PISO) / -PISO * alt);
                using (SolidBrush b = new SolidBrush(CorDb(pico[i], true))) g.FillRectangle(b, x, yp - 1, bw, 2);
            }
            // numero do pico / CLIP
            Rectangle rn = new Rectangle(x - 2, topo - 15, bw + 4, 13);
            if ((agora - clipT[i]).TotalSeconds < 2) {
                using (SolidBrush b = new SolidBrush(cVermelho)) g.FillRectangle(b, x, topo - 15, bw, 13);
                TextRenderer.DrawText(g, bw >= 22 ? "CLIP" : "C", fNum, rn, Color.White,
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            } else {
                string tx = pico[i] > PISO ? pico[i].ToString(bw >= 26 ? "0.0" : "0") : "";
                TextRenderer.DrawText(g, tx, fNum, rn, Color.FromArgb(170, 170, 170),
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            }
            // nome do canal (vermelho = mudo enquanto os outros tocam)
            Color cn = CanalCalado(i, agora) ? cVermelho : (EhLfe(i) ? Color.FromArgb(120, 120, 120) : Color.FromArgb(200, 200, 200));
            TextRenderer.DrawText(g, i < nomes.Length ? nomes[i] : "", fNum, new Rectangle(x - 4, base_ + 2, bw + 8, 16), cn,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
        }
        if (fNum != Font) fNum.Dispose();
    }

    // ---------- icone da bandeja: mini VU ----------
    void AtualizarBandeja(DateTime agora) {
        if ((agora - ultimaBandeja).TotalMilliseconds < 80) return;
        ultimaBandeja = agora;
        int s = SystemInformation.SmallIconSize.Width;
        if (s < 16) s = 16;
        // ate 6 barras: com 7.1, as surrounds de cada lado viram uma so
        double[] v;
        if (nCh == 0) v = new double[] { -120, -120 };
        else if (nCh == 8) v = new double[] { disp[0], disp[1], disp[2], disp[3], Math.Max(disp[4], disp[6]), Math.Max(disp[5], disp[7]) };
        else if (nCh > 8) { v = new double[6]; for (int i = 0; i < 6; i++) v[i] = disp[i]; }
        else v = (double[])disp.Clone();
        int n = v.Length;
        int util = s - 4;               // altura util (margem de 2 px)
        int[] alt = new int[n];
        System.Text.StringBuilder sb = new System.Text.StringBuilder(mudo ? "M" : "S");
        for (int i = 0; i < n; i++) {
            double f = (v[i] - PISO_ICONE) / -PISO_ICONE;
            if (f < 0) f = 0; if (f > 1) f = 1;
            alt[i] = (int)Math.Round(f * util);
            sb.Append(',').Append(alt[i]);
        }
        string chave = sb.ToString() + "/" + s;
        if (chave == chaveIcone) return;
        chaveIcone = chave;

        using (Bitmap bmp = new Bitmap(s, s)) {
            using (Graphics g = Graphics.FromImage(bmp)) {
                g.Clear(Color.Transparent);
                using (SolidBrush fundo = new SolidBrush(Color.FromArgb(28, 28, 28))) g.FillRectangle(fundo, 0, 0, s, s);
                using (Pen bd = new Pen(Color.FromArgb(90, 90, 90))) g.DrawRectangle(bd, 0, 0, s - 1, s - 1);
                int larg = s - 4;
                int gap = (larg >= n * 2 + (n - 1)) ? 1 : 0;
                int bw = Math.Max(1, (larg - gap * (n - 1)) / n);
                int x0 = 2 + (larg - (bw * n + gap * (n - 1))) / 2;
                for (int i = 0; i < n; i++) {
                    int x = x0 + i * (bw + gap);
                    // trilho apagado
                    using (SolidBrush b = new SolidBrush(Color.FromArgb(gap == 0 && i % 2 == 1 ? 38 : 48, 48, 48)))
                        g.FillRectangle(b, x, 2, bw, util);
                    for (int r = 0; r < alt[i]; r++) {
                        double db = PISO_ICONE + (double)(r + 1) / util * -PISO_ICONE;
                        Color c = mudo ? Color.FromArgb(120, 120, 120) : CorDb(db - 0.01, true);
                        if (gap == 0 && i % 2 == 1) c = Color.FromArgb(c.R * 4 / 5, c.G * 4 / 5, c.B * 4 / 5);
                        using (SolidBrush b = new SolidBrush(c)) g.FillRectangle(b, x, 2 + util - r - 1, bw, 1);
                    }
                }
                if (mudo) using (Pen x = new Pen(cVermelho, Math.Max(2, s / 8))) g.DrawLine(x, 2, s - 3, s - 3, 2);
            }
            IntPtr h = bmp.GetHicon();
            tray.Icon = Icon.FromHandle(h);
            if (hIcone != IntPtr.Zero) DestroyIcon(hIcone);
            hIcone = h;
        }
    }
}
'@

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_VUMeter')
if (-not $mutex.WaitOne(0)) { exit }

[System.Windows.Forms.Application]::EnableVisualStyles()
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Information   # trocado pelo mini VU no primeiro tick
$tray.Text = 'VU meter'
$vu = New-Object OlgaVuForm($tray)

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miMostrar = $menu.Items.Add('Mostrar medidor')
$miTopo = $menu.Items.Add('Sempre na frente')
$miZerar = $menu.Items.Add('Zerar picos e avisos')
[void]$menu.Items.Add('-')
$miSom = $menu.Items.Add('Configuracoes de som do Windows...')
$miMostrar.add_Click({ $vu.Alternar() })
$miTopo.add_Click({ $vu.SempreNaFrente(-not $vu.TopMost) })
$miZerar.add_Click({ $vu.ZerarPicos() })
$miSom.add_Click({ Start-Process 'ms-settings:sound' })
$menu.add_Opening({ $miMostrar.Checked = $vu.Visible; $miTopo.Checked = $vu.TopMost })
$tray.ContextMenuStrip = $menu
$vu.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $vu.Alternar() }
})

$tray.Visible = $true
if ($vu.EstavaVisivel()) { $vu.Alternar() }

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try {
    . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'VUMeter', 30)
    # painel da barra: encaixar (3) / soltar (4)
    [OlgaBarCliente]::AoComando = [Action[int]]{ param($c) $vu.Painel($c) }
} catch { }

[System.Windows.Forms.Application]::Run()

$vu.Encerrar()
$tray.Visible = $false
$tray.Dispose()
$mutex.ReleaseMutex()
