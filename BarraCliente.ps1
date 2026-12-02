# BarraCliente.ps1 - liga um icone de bandeja OLGA a Barra OLGA (barra que desce no topo da tela)
# Uso dentro de cada alternador, logo antes do Application.Run():
#   try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'Nome', ordem) } catch { }
# Enquanto a Barra OLGA estiver aberta, o icone e a dica (tooltip) sao enviados a ela (WM_COPYDATA);
# cliques na barra chegam de volta e sao executados como se fossem na bandeja (clique esquerdo = mesmo
# evento MouseClick; direito = o mesmo menu). Sem a barra aberta, nao faz nada alem de procura-la.
# Painel da barra: comandos 3 (encaixar) e 4 (soltar) vao para [OlgaBarCliente]::AoComando (Retorno e VUMeter).
# Arquivo em ASCII puro.

if (-not ('OlgaBarCliente' -as [type])) {
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

public static class OlgaBarCliente {
    [StructLayout(LayoutKind.Sequential)]
    struct COPYDATASTRUCT { public IntPtr dwData; public int cbData; public IntPtr lpData; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, int msg, IntPtr w, ref COPYDATASTRUCT l, int f, int t, out IntPtr r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int RegisterWindowMessage(string s);
    [DllImport("user32.dll")] static extern bool ChangeWindowMessageFilterEx(IntPtr h, int msg, int acao, IntPtr x);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);

    public const string TITULO_VISIVEL = "OLGA_Barra", TITULO_OCULTA = "OLGA_Barra_oculta";
    static int MSG = 0;
    static NotifyIcon ni;
    static string nome = "";
    static int ordem;
    static Janela jan;
    static Timer t;
    static IntPtr ultIcone = IntPtr.Zero, ultBarra = IntPtr.Zero;
    static string ultDica = null;
    static DateTime ultEnvio = DateTime.MinValue;
    // painel da barra (Retorno e VU presos embaixo da barra): o alternador trata os comandos 3/4 aqui
    public static Action<int> AoComando;
    public static bool Encaixado = false;
    // true so enquanto um clique esquerdo vindo da barra esta sendo tratado
    public static bool VindoDaBarra = false;

    // Menu de um icone aberto pela barra: PARA BAIXO, a partir da base da barra. O jeito da bandeja
    // (ShowContextMenu) abre para cima do cursor e, com a barra no topo, o menu caia na tela de cima
    // (projetor acima da principal). Sem caber embaixo, o WinForms ajusta dentro da mesma tela.
    public static void MenuAbaixo(NotifyIcon n) {
        var cms = n == null ? null : n.ContextMenuStrip;
        if (cms == null) {
            var mi = typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.NonPublic | BindingFlags.Instance);
            if (n != null) mi.Invoke(n, null);
            return;
        }
        var p = Cursor.Position;
        int y = p.Y;
        IntPtr b = FindWindow(null, TITULO_VISIVEL);
        RECT r;
        if (b != IntPtr.Zero && GetWindowRect(b, out r) && p.X >= r.L - 4 && p.X <= r.R + 4) y = Math.Max(y, r.B);
        // como a bandeja: o processo vira o da frente, assim clicar fora fecha o menu
        if (jan != null) SetForegroundWindow(jan.Handle);
        cms.Show(new Point(p.X, y), ToolStripDropDownDirection.BelowRight);
    }
    static int semBarra = 0;

    class Janela : NativeWindow {
        protected override void WndProc(ref Message m) {
            if (MSG != 0 && m.Msg == MSG) {
                int b = m.WParam.ToInt32();
                try {
                    if (b == 1) {
                        var mi = typeof(NotifyIcon).GetMethod("OnMouseClick", BindingFlags.NonPublic | BindingFlags.Instance);
                        var p = Cursor.Position;
                        // durante o clique vindo da barra, quem abre menu no clique esquerdo usa MenuAbaixo
                        VindoDaBarra = true;
                        try { mi.Invoke(ni, new object[] { new MouseEventArgs(MouseButtons.Left, 1, p.X, p.Y, 0) }); }
                        finally { VindoDaBarra = false; }
                    } else if (b == 2) {
                        MenuAbaixo(ni);
                    } else if ((b == 3 || b == 4) && AoComando != null) {
                        // painel da barra: 3 = encaixar (retangulo em HKCU\Software\OLGA\BarraOLGA, Painel_<Nome>), 4 = soltar
                        Encaixado = b == 3; semBarra = 0;
                        AoComando(b);
                    }
                } catch { }
                m.Result = IntPtr.Zero;
                return;
            }
            base.WndProc(ref m);
        }
    }

    public static void Ligar(NotifyIcon icone, string nm, int ord) {
        if (jan != null) return;
        ni = icone; nome = nm; ordem = ord;
        MSG = RegisterWindowMessage("OLGA_Barra_Comando");
        jan = new Janela();
        var cp = new CreateParams(); cp.Caption = "OLGA_BarraCliente_" + nm;
        jan.CreateHandle(cp);
        // o Monitor roda como administrador: liberar o comando vindo da barra (processo comum)
        try { ChangeWindowMessageFilterEx(jan.Handle, MSG, 1, IntPtr.Zero); } catch { }
        t = new Timer(); t.Interval = 200; t.Tick += Tick; t.Start();
        // opcao "IconesVisiveis" do instalar.ps1 (Windows 11): marcar os icones do PowerShell como sempre visiveis
        if (Environment.OSVersion.Version.Build >= 22000 && Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\OLGA\IconesVisiveis") != null) {
            var t2 = new Timer(); t2.Interval = 4000;
            t2.Tick += delegate { t2.Stop(); t2.Dispose(); Promover(); };
            t2.Start();
        }
    }

    static void Promover() {
        try {
            using (var raiz = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Control Panel\NotifyIconSettings")) {
                if (raiz == null) return;
                foreach (var nome in raiz.GetSubKeyNames()) {
                    using (var k = raiz.OpenSubKey(nome, true)) {
                        if (k == null) continue;
                        var exe = k.GetValue("ExecutablePath") as string;
                        if (exe == null || !exe.EndsWith("\\powershell.exe", StringComparison.OrdinalIgnoreCase)) continue;
                        var v = k.GetValue("IsPromoted");
                        if (v == null || (int)v != 1) k.SetValue("IsPromoted", 1, Microsoft.Win32.RegistryValueKind.DWord);
                    }
                }
            }
        } catch { }
    }

    static void Tick(object s, EventArgs e) {
        IntPtr b = FindWindow(null, TITULO_VISIVEL);
        bool visivel = b != IntPtr.Zero;
        // encaixado e a barra sumiu (fechou, travou): solta sozinho depois de ~1 s
        if (Encaixado) {
            if (visivel) semBarra = 0;
            else if (++semBarra >= 5) { Encaixado = false; semBarra = 0; try { if (AoComando != null) AoComando(4); } catch { } }
        }
        if (!visivel) b = FindWindow(null, TITULO_OCULTA);
        if (b == IntPtr.Zero) { ultBarra = IntPtr.Zero; return; }
        if (ni == null || ni.Icon == null || !ni.Visible) return;
        IntPtr h = ni.Icon.Handle;
        string dica = ni.Text ?? "";
        bool mudou = h != ultIcone || dica != ultDica || b != ultBarra;
        double desde = (DateTime.Now - ultEnvio).TotalMilliseconds;
        // icone animado (VU): no maximo ~6 por segundo com a barra a mostra; escondida, a cada 2 s
        if ((mudou && desde >= (visivel ? 150 : 2000)) || desde >= 3000) {
            if (Enviar(b, dica)) { ultIcone = h; ultDica = dica; ultBarra = b; ultEnvio = DateTime.Now; }
        }
    }

    static bool Enviar(IntPtr barra, string dica) {
        byte[] png;
        try {
            using (var bmp = ni.Icon.ToBitmap()) using (var ms = new MemoryStream()) { bmp.Save(ms, ImageFormat.Png); png = ms.ToArray(); }
        } catch { return false; }
        byte[] cab = Encoding.UTF8.GetBytes(nome + "\t" + ordem + "\t" + dica.Replace("\t", " ").Replace("\n", " ") + "\t" +
            jan.Handle.ToInt64() + "\t" + System.Diagnostics.Process.GetCurrentProcess().Id + "\n");
        byte[] dados = new byte[cab.Length + png.Length];
        Buffer.BlockCopy(cab, 0, dados, 0, cab.Length);
        Buffer.BlockCopy(png, 0, dados, cab.Length, png.Length);
        IntPtr mem = Marshal.AllocHGlobal(dados.Length);
        try {
            Marshal.Copy(dados, 0, mem, dados.Length);
            var cds = new COPYDATASTRUCT(); cds.dwData = (IntPtr)0x4F4C4741; cds.cbData = dados.Length; cds.lpData = mem;
            IntPtr r;
            return SendMessageTimeout(barra, 0x004A, jan.Handle, ref cds, 0x0002, 300, out r) != IntPtr.Zero;
        } finally { Marshal.FreeHGlobal(mem); }
    }
}
'@
}
