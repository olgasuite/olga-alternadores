# ModoSessao.ps1 - liga num clique o que garante uma sessao sem surpresa; clicar de novo devolve tudo
# Ao ligar: impede suspensao e desligamento do monitor (SetThreadExecutionState), desliga a protecao de
# tela (sem gravar: um reboot ja devolve), troca o plano de energia para Alto desempenho e, no Windows 10,
# liga o Assistente de foco em "so alarmes"; deixa mudos os "Sons do sistema" (bip do volume, avisos,
# notificacoes) em todas as saidas, sem tocar no som dos players. Ao desligar, volta tudo ao que estava.
# Windows 11: o "Nao incomodar" novo nao tem caminho para programa comum (WNF ignorado, API de sessao de
# foco restrita); o menu abre a regra do proprio Windows "Nao incomodar automatico em tela inteira".
# O estado anterior fica em HKCU\Software\OLGA\ModoSessao; se o script abrir com Ligado=1 sobrando
# (queda ou reboot no meio), restaura tudo antes de comecar.
# Menu: "Ligar sozinho com o DCP-o-matic Player ou o PotPlayer em tela cheia" (liga quando um player entra em
# tela cheia; se ligou sozinho, desliga quando o player fecha ou fica 5 min sem tela cheia; desligado a mao com o
# player em tela cheia, so religa depois que ele sair da tela cheia e entrar de novo) e pausar/retomar o Windows Update (UAC).
# Tambem liga sozinho com o Playback OLGA aberto (fora do repouso): mutex Local\OLGA_Playback_Ativo, desde que o
# Playback nao esteja com a sessao propria (Local\OLGA_Playback_SessaoPropria); desliga quando o Playback recolhe.
# Clique remoto do Retorno (Ctrl+clique): enquanto existir o mutex Local\OLGA_CliqueRemoto, a trava nao e reaplicada.
# Trava do mouse (era o TravaMouse): com o modo ligado, o ponteiro fica preso na tela escolhida (padrao: a
# principal), reaplicando a cada 150 ms se o Windows soltar; Ctrl+Alt+Del solta em emergencia. Submenu
# "Trava do mouse": travar junto com o modo sessao (padrao), travar agora sem o modo, tela e "esconder o
# ponteiro parado (3 s)" (cursores do sistema transparentes; recarregados ao abrir, sair e desligar).
# UAC: com o modo ligado, o pedido de administrador aparece como janela comum na tela principal, sem escurecer
# as telas (a area de trabalho segura congelava o video no projetor); desligar devolve. Precisa da tarefa
# OLGA_SessaoUAC, que o instalar.ps1 cria (um UAC na instalacao).
# Janelas: com o modo ligado, janela comum que abrir ou ja estiver em outra tela (o projetor) vai para a tela da
# trava, mantendo o tamanho e o maximizado; players e janelas OLGA ficam. Item do menu desliga (JanelasForaProjetor).
# Icone: play branco em circulo vermelho (ligado) / play cinza em contorno (desligado); cadeadinho laranja
# no canto quando o mouse esta preso.
# Fundo preto (FundoPreto, padrao 1): com o modo ligado, o papel de parede das telas fora da trava vira preto (se o
# player fechar, o projetor nao mostra a area de trabalho); em Duplicar, nas duas. Original por monitor em ...\Fundo.
# Impor tela estendida (ImporEstendida, padrao 1): com o modo ligado, Duplicar volta para Estender (como o Playback).
# -Restaurar: so devolve o estado salvo e sai (usado pelo instalar.ps1 ao desinstalar).
# Arquivo em ASCII puro.

param([switch]$Restaurar)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# avisos pelo BarraCliente ([OlgaBarCliente]::Aviso): respeitam o icone 'so na Barra OLGA'
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1') } catch { }
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessEnumDisp {
    int EnumAudioEndpoints(int flow, int mask, out ISessColecao col);
    int GetDefaultAudioEndpoint(int flow, int role, out ISessDisp d);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class SessEnumDispCo { }
[Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessColecao { int GetCount(out uint n); int Item(uint i, out ISessDisp d); }
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessDisp {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int a, out IntPtr ps);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
}
[Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessGerente2 {
    int GetAudioSessionControl(); int GetSimpleAudioVolume();
    int GetSessionEnumerator(out ISessEnum e);
}
[Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessEnum { int GetCount(out int n); int GetSession(int i, out ISessCtl2 s); }
[Guid("bfb7ff88-7239-4fc9-8fa2-07c950be9c6d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessCtl2 {
    int GetState(); int GetDisplayName(); int SetDisplayName(); int GetIconPath(); int SetIconPath();
    int GetGroupingParam(); int SetGroupingParam(); int RegisterAudioSessionNotification(); int UnregisterAudioSessionNotification();
    int GetSessionIdentifier(); int GetSessionInstanceIdentifier(); int GetProcessId();
    [PreserveSig] int IsSystemSoundsSession();
}
[Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISessVolume {
    int SetMasterVolume(float v, ref Guid ctx); int GetMasterVolume(out float v);
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx); int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
}

public static class OlgaSessao {
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint p, ref int v, uint w);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint p, IntPtr v, uint w);
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("ntdll.dll")] static extern int NtQueryWnfStateData(ref ulong nome, IntPtr tipo, IntPtr escopo, out uint carimbo, byte[] buf, ref uint tam);
    [DllImport("ntdll.dll")] static extern int NtUpdateWnfStateData(ref ulong nome, byte[] buf, uint tam, IntPtr tipo, IntPtr escopo, uint carimbo, uint conferir);

    // ---- suspensao / monitor ----
    public static void ManterAcordado(bool sim) {
        // ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED ; so ES_CONTINUOUS devolve
        SetThreadExecutionState(sim ? 0x80000003u : 0x80000000u);
    }

    // ---- protecao de tela (sem SPIF_UPDATEINIFILE: nao fica gravado) ----
    public static int ProtecaoAtiva() { int v = 0; SystemParametersInfo(0x10, 0, ref v, 0); return v; }
    public static void DefinirProtecao(int ativa) { SystemParametersInfo(0x11, (uint)ativa, IntPtr.Zero, 0x2); }   // SPIF_SENDCHANGE

    // ---- Nao perturbe / Assistente de foco (WNF_SHEL_QUIETHOURS_ACTIVE_PROFILE_CHANGED) ----
    // 0 = desligado, 1 = so prioridade, 2 = so alarmes ; -1 = nao consegui ler
    const ulong WNF_FOCO = 0x0D83063EA3BF1C75UL;
    public static int LerFoco() {
        try {
            ulong n = WNF_FOCO; uint c; byte[] b = new byte[4]; uint t = 4;
            int r = NtQueryWnfStateData(ref n, IntPtr.Zero, IntPtr.Zero, out c, b, ref t);
            if (r != 0) return -1;
            return t >= 4 ? BitConverter.ToInt32(b, 0) : 0;
        } catch { return -1; }
    }
    public static bool DefinirFoco(int v) {
        try {
            ulong n = WNF_FOCO; byte[] b = BitConverter.GetBytes(v);
            return NtUpdateWnfStateData(ref n, b, 4, IntPtr.Zero, IntPtr.Zero, 0, 0) == 0;
        } catch { return false; }
    }

    // ---- "Sons do sistema" (bip do volume, avisos, notificacoes): mudo so nessa sessao do mixer ----
    // lista = "idDispositivo|mudoAntes;..." para devolver depois
    public static string SilenciarSistema(string lista) {
        var antes = new Dictionary<string, string>();
        foreach (var it in (lista ?? "").Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries)) {
            int k = it.LastIndexOf('|'); if (k > 0) antes[it.Substring(0, k)] = it.Substring(k + 1);
        }
        try {
            foreach (var par in SessoesSistema()) {
                bool mudo; par.Value.GetMute(out mudo);
                if (!antes.ContainsKey(par.Key)) antes[par.Key] = mudo ? "1" : "0";
                if (!mudo) { Guid g = Guid.Empty; par.Value.SetMute(true, ref g); }
            }
        } catch { }
        var sb = new System.Text.StringBuilder();
        foreach (var kv in antes) sb.Append(kv.Key).Append('|').Append(kv.Value).Append(';');
        return sb.ToString();
    }
    public static void RestaurarSistema(string lista) {
        var antes = new Dictionary<string, bool>();
        foreach (var it in (lista ?? "").Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries)) {
            int k = it.LastIndexOf('|'); if (k > 0) antes[it.Substring(0, k)] = it.Substring(k + 1) == "1";
        }
        try {
            foreach (var par in SessoesSistema()) {
                bool mudo;
                if (antes.TryGetValue(par.Key, out mudo)) { Guid g = Guid.Empty; par.Value.SetMute(mudo, ref g); }
            }
        } catch { }
    }
    public static bool SistemaMudo() {
        try { foreach (var par in SessoesSistema()) { bool m; par.Value.GetMute(out m); if (!m) return false; } } catch { }
        return true;
    }
    // sessao "Sons do sistema" de cada saida de audio ativa
    static List<KeyValuePair<string, ISessVolume>> SessoesSistema() {
        var res = new List<KeyValuePair<string, ISessVolume>>();
        var en = (ISessEnumDisp)(new SessEnumDispCo());
        ISessColecao col;
        if (en.EnumAudioEndpoints(0, 1, out col) != 0 || col == null) return res;
        uint n; col.GetCount(out n);
        for (uint i = 0; i < n; i++) {
            ISessDisp d; if (col.Item(i, out d) != 0 || d == null) continue;
            string id; d.GetId(out id);
            Guid iid = typeof(ISessGerente2).GUID; object o;
            if (d.Activate(ref iid, 23, IntPtr.Zero, out o) != 0 || o == null) continue;
            ISessEnum se; if (((ISessGerente2)o).GetSessionEnumerator(out se) != 0 || se == null) continue;
            int c; se.GetCount(out c);
            for (int j = 0; j < c; j++) {
                ISessCtl2 ctl; if (se.GetSession(j, out ctl) != 0 || ctl == null) continue;
                if (ctl.IsSystemSoundsSession() == 0) res.Add(new KeyValuePair<string, ISessVolume>(id, (ISessVolume)ctl));
            }
        }
        return res;
    }

    // ---- DCP-o-matic Player em tela cheia: janela visivel, sem titulo, do tamanho de um monitor ----
    public struct RECT { public int L, T, R, B; }
    delegate bool EnumProc(IntPtr h, IntPtr l);
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT r, IntPtr l);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);

    public static void DpiAware() { SetProcessDPIAware(); }

    static List<RECT> Monitores() {
        var res = new List<RECT>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate (IntPtr h, IntPtr dc, ref RECT rr, IntPtr l) {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(mi);
            if (GetMonitorInfo(h, ref mi)) res.Add(mi.rcMonitor);
            return true;
        }, IntPtr.Zero);
        return res;
    }

    public static bool PlayerTelaCheia(int[] pids) {
        if (pids == null || pids.Length == 0) return false;
        var mons = Monitores();
        bool achou = false;
        // qualquer janela visivel do player com o retangulo exato de um monitor (o DCP-o-matic Player
        // em tela cheia nao tem titulo; o PotPlayer tem o nome do arquivo)
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (Array.IndexOf(pids, (int)pid) < 0) return true;
            RECT r; GetWindowRect(h, out r);
            foreach (var m in mons) if (r.L == m.L && r.T == m.T && r.R == m.R && r.B == m.B) { achou = true; return false; }
            return true;
        }, IntPtr.Zero);
        return achou;
    }
}
'@
[OlgaSessao]::DpiAware()

# ---- trava do mouse (era o TravaMouse; agora parte do modo sessao) ----
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class OlgaSessaoTela { public string Dev; public bool Principal; public int X, Y, W, H; }

public static class OlgaSessaoTrava {
    public struct RECT { public int L, T, R, B; }
    public struct POINT { public int X, Y; }
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT r, IntPtr l);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);
    [DllImport("user32.dll")] static extern bool ClipCursor(ref RECT r);
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] static extern bool ClipCursorNulo(IntPtr r);
    [DllImport("user32.dll")] static extern bool GetClipCursor(out RECT r);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern bool SetSystemCursor(IntPtr hcur, uint id);
    [DllImport("user32.dll")] static extern IntPtr CreateCursor(IntPtr inst, int x, int y, int w, int h, byte[] and, byte[] xor);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint p, IntPtr v, uint w);

    public static List<OlgaSessaoTela> Telas() {
        var res = new List<OlgaSessaoTela>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate (IntPtr h, IntPtr dc, ref RECT rr, IntPtr l) {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(mi);
            if (GetMonitorInfo(h, ref mi)) {
                var t = new OlgaSessaoTela(); t.Dev = mi.szDevice; t.Principal = (mi.dwFlags & 1) != 0;
                t.X = mi.rcMonitor.L; t.Y = mi.rcMonitor.T; t.W = mi.rcMonitor.R - mi.rcMonitor.L; t.H = mi.rcMonitor.B - mi.rcMonitor.T;
                res.Add(t);
            }
            return true;
        }, IntPtr.Zero);
        return res;
    }
    public static OlgaSessaoTela Alvo(string dev) {
        var ts = Telas();
        foreach (var t in ts) if (t.Dev == dev) return t;
        foreach (var t in ts) if (t.Principal) return t;
        return ts.Count > 0 ? ts[0] : null;
    }
    // reaplica se o Windows (troca de janela, UAC, Ctrl+Alt+Del, outro programa) soltou a trava
    public static void Garantir(OlgaSessaoTela t) {
        if (t == null) return;
        RECT a; GetClipCursor(out a);
        if (a.L == t.X && a.T == t.Y && a.R == t.X + t.W && a.B == t.Y + t.H) return;
        var r = new RECT(); r.L = t.X; r.T = t.Y; r.R = t.X + t.W; r.B = t.Y + t.H;
        ClipCursor(ref r);
    }
    public static void Soltar() { ClipCursorNulo(IntPtr.Zero); }
    public static long Posicao() { POINT p; GetCursorPos(out p); return ((long)p.X << 32) | (uint)p.Y; }
    static readonly uint[] OCR = { 32512, 32513, 32514, 32515, 32516, 32642, 32643, 32644, 32645, 32646, 32648, 32649, 32650, 32651 };
    public static void EsconderPonteiro() {
        var and = new byte[128]; for (int i = 0; i < and.Length; i++) and[i] = 0xFF;
        var xor = new byte[128];
        foreach (var id in OCR) { IntPtr c = CreateCursor(IntPtr.Zero, 0, 0, 32, 32, and, xor); if (c != IntPtr.Zero) SetSystemCursor(c, id); }
    }
    public static void RestaurarPonteiro() { SystemParametersInfo(0x57, 0, IntPtr.Zero, 0); }   // SPI_SETCURSORS
}
'@
# seguranca: se uma execucao anterior caiu com o ponteiro escondido, ele volta aqui
[OlgaSessaoTrava]::RestaurarPonteiro()

# ---- janelas fora do projetor: com o modo ligado, janela comum que abrir (ou ja estiver) em outra tela
# vai para a tela da trava (a principal, por padrao). Ficam onde estao: players, janelas OLGA (WinForms do
# PowerShell), barras, menus, dicas e janelas de ferramenta. Evento do Windows (na hora) + varredura 150 ms.
# Tambem ficam as janelas que o Playback OLGA levou para o projetor de proposito (item janela ao vivo, tela cheia
# atras da saida): lista de hwnds em HKCU\Software\OLGA\JanelasNoProjetor (Lista), lida no maximo a cada 0,5 s.
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class OlgaSessaoJanelas {
    public struct RECT { public int L, T, R, B; }
    public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)]
    struct WINDOWPLACEMENT { public int length, flags, showCmd; public POINT minPos, maxPos; public RECT normal; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    delegate void WinEventProc(IntPtr hook, uint ev, IntPtr h, int idObj, int idChild, uint thr, uint t);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT r, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint a, uint b, IntPtr mod, WinEventProc p, uint pid, uint thr, uint flags);
    [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr h);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool GetWindowPlacement(IntPtr h, ref WINDOWPLACEMENT wp);
    [DllImport("user32.dll")] static extern bool SetWindowPlacement(IntPtr h, ref WINDOWPLACEMENT wp);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int n);

    static readonly string[] CLASSES_FORA = { "Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd",
        "Windows.UI.Core.CoreWindow", "#32768", "tooltips_class32", "NotifyIconOverflowWindow", "TopLevelWindowForOverflowXamlIsland",
        "XamlExplorerHostIslandWindow", "ForegroundStaging", "MultitaskingViewFrame", "TaskListThumbnailWnd", "Credential Dialog Xaml Host" };
    static WinEventProc proc;
    static List<IntPtr> hooks = new List<IntPtr>();
    static Dictionary<IntPtr, int> tentativas = new Dictionary<IntPtr, int>();
    static Dictionary<uint, string> nomes = new Dictionary<uint, string>();
    static HashSet<string> livres = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    static string alvoDev;
    public static int Movidas;
    public static string Ultima = "";
    static HashSet<long> doPlayback = new HashSet<long>();
    static DateTime lidoPlayback = DateTime.MinValue;
    static void LerPlayback() {
        if ((DateTime.Now - lidoPlayback).TotalMilliseconds < 500) return;
        lidoPlayback = DateTime.Now;
        var novo = new HashSet<long>();
        try {
            using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\OLGA\JanelasNoProjetor")) {
                var s = k == null ? null : k.GetValue("Lista") as string;
                if (s != null) foreach (var p in s.Split(';')) { long v; if (long.TryParse(p, out v)) novo.Add(v); }
            }
        } catch { }
        doPlayback = novo;
    }

    public static bool Ativo { get { return alvoDev != null; } }

    public static void Ligar(string dev, string[] processosLivres) {
        alvoDev = dev ?? "";
        livres.Clear();
        if (processosLivres != null) foreach (var p in processosLivres) livres.Add(p);
        tentativas.Clear(); nomes.Clear();
        if (hooks.Count == 0) {
            proc = Evento;
            // primeiro plano, fim de mover/redimensionar, restaurar do minimizado, janela aparecendo
            foreach (uint ev in new uint[] { 0x0003, 0x000B, 0x0017, 0x8002 })
                hooks.Add(SetWinEventHook(ev, ev, IntPtr.Zero, proc, 0, 0, 0x0002));   // fora do processo, nao o proprio
        }
        Varrer();
    }

    public static void Desligar() {
        foreach (var h in hooks) if (h != IntPtr.Zero) UnhookWinEvent(h);
        hooks.Clear();
        alvoDev = null;
        tentativas.Clear(); nomes.Clear();
    }

    static void Evento(IntPtr hook, uint ev, IntPtr h, int idObj, int idChild, uint thr, uint t) {
        if (alvoDev == null || h == IntPtr.Zero || idObj != 0 || idChild != 0) return;
        try { IntPtr r = GetAncestor(h, 2); Verificar(r != IntPtr.Zero ? r : h); } catch { }
    }

    public static void Varrer() {
        if (alvoDev == null) return;
        EnumWindows(delegate (IntPtr h, IntPtr l) { try { Verificar(h); } catch { } return true; }, IntPtr.Zero);
    }

    // monitor de destino (tela da trava; se sumiu, a principal) e dados dos monitores
    static bool Monitor(IntPtr procurado, string dev, out IntPtr hMon, out RECT work, out RECT workPrinc, out RECT monPrinc) {
        IntPtr achado = IntPtr.Zero, princ = IntPtr.Zero; RECT w = new RECT(), wp = new RECT(), mp = new RECT(), wPrinc = new RECT();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate (IntPtr h, IntPtr dc, ref RECT rr, IntPtr l) {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(mi);
            if (!GetMonitorInfo(h, ref mi)) return true;
            if ((mi.dwFlags & 1) != 0) { princ = h; wp = mi.rcWork; mp = mi.rcMonitor; wPrinc = mi.rcWork; }
            if ((procurado != IntPtr.Zero && h == procurado) || (procurado == IntPtr.Zero && mi.szDevice == dev)) { achado = h; w = mi.rcWork; }
            return true;
        }, IntPtr.Zero);
        if (achado == IntPtr.Zero && procurado == IntPtr.Zero) { achado = princ; w = wPrinc; }
        hMon = achado; work = w; workPrinc = wp; monPrinc = mp;
        return achado != IntPtr.Zero;
    }

    static string NomeProcesso(uint pid) {
        string n;
        if (nomes.TryGetValue(pid, out n)) return n;
        try { n = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { n = ""; }
        nomes[pid] = n;
        return n;
    }

    static void Verificar(IntPtr h) {
        if (!IsWindowVisible(h) || IsIconic(h)) return;
        int st = GetWindowLong(h, -16), ex = GetWindowLong(h, -20);
        if ((st & 0x40000000) != 0) return;            // WS_CHILD
        if ((ex & 0x80) != 0) return;                  // WS_EX_TOOLWINDOW
        bool titulo = (st & 0x00C00000) == 0x00C00000; // WS_CAPTION
        bool app = (ex & 0x00040000) != 0;             // WS_EX_APPWINDOW
        if (!titulo && !app) return;                   // menus, dicas, popups
        int cl; if (DwmGetWindowAttribute(h, 14, out cl, 4) == 0 && cl != 0) return;   // escondida pelo DWM
        RECT r; GetWindowRect(h, out r);
        if (r.R - r.L < 100 || r.B - r.T < 50) return;

        IntPtr alvo; RECT wDst, wPrinc, mPrinc;
        if (!Monitor(IntPtr.Zero, alvoDev, out alvo, out wDst, out wPrinc, out mPrinc)) return;
        IntPtr mon = MonitorFromWindow(h, 2);
        if (mon == alvo) return;

        var sb = new StringBuilder(256); GetClassName(h, sb, 256);
        string cls = sb.ToString();
        if (Array.IndexOf(CLASSES_FORA, cls) >= 0) return;
        uint pid; GetWindowThreadProcessId(h, out pid);
        string nome = NomeProcesso(pid);
        if (livres.Contains(nome)) return;
        if (string.Equals(nome, "powershell", StringComparison.OrdinalIgnoreCase) && cls.StartsWith("WindowsForms")) return;   // janelas OLGA
        LerPlayback(); if (doPlayback.Contains(h.ToInt64())) return;   // levada para o projetor pelo Playback OLGA

        int n; tentativas.TryGetValue(h, out n);
        if (n >= 5) return;                            // janela que se recusa a sair (ex.: elevada): desiste
        tentativas[h] = n + 1;

        IntPtr src; RECT wSrc, a, b;
        if (!Monitor(mon, null, out src, out wSrc, out a, out b)) return;
        var wp = new WINDOWPLACEMENT(); wp.length = Marshal.SizeOf(wp);
        if (!GetWindowPlacement(h, ref wp) || wp.showCmd == 2) return;
        // rcNormalPosition esta em coordenadas da area de trabalho (sem a barra da principal): passa para a tela
        int dx = wPrinc.L - mPrinc.L, dy = wPrinc.T - mPrinc.T;
        RECT nr = wp.normal;
        int x = nr.L + dx, y = nr.T + dy, w = nr.R - nr.L, hh = nr.B - nr.T;
        int lw = wDst.R - wDst.L, lh = wDst.B - wDst.T;
        if (w > lw) w = lw;
        if (hh > lh) hh = lh;
        x = wDst.L + (x - wSrc.L); y = wDst.T + (y - wSrc.T);
        if (x + w > wDst.R) x = wDst.R - w;
        if (y + hh > wDst.B) y = wDst.B - hh;
        if (x < wDst.L) x = wDst.L;
        if (y < wDst.T) y = wDst.T;
        wp.normal.L = x - dx; wp.normal.T = y - dy; wp.normal.R = x - dx + w; wp.normal.B = y - dy + hh;
        wp.flags = 0;
        if (SetWindowPlacement(h, ref wp)) { Movidas++; Ultima = nome + " (" + cls + ")"; }
    }
}
'@

# papel de parede por monitor (IDesktopWallpaper, Windows 8+): Monitores() lista os monitores com o id do papel de
# parede, a tela do Windows (\\.\DISPLAYn) e o retangulo (Ativo=false se o monitor nao tem area propria, ex. Duplicar)
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class OlgaSessaoMonitor { public string Id, Dev; public bool Ativo; public int X, Y, W, H; }

public static class OlgaSessaoFundo {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDesktopWallpaper {
        void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string m, [MarshalAs(UnmanagedType.LPWStr)] string w);
        [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string m);
        [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint i);
        uint GetMonitorDevicePathCount();
        RECT GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string m);
    }
    [ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")] class DesktopWallpaper { }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevices(string dev, uint i, ref DISPLAY_DEVICE dd, uint flags);

    static IDesktopWallpaper Novo() { return (IDesktopWallpaper)new DesktopWallpaper(); }

    // id do monitor (\\?\DISPLAY#...#{e6f07b5f-...}) -> tela do Windows (\\.\DISPLAYn)
    static Dictionary<string, string> Telas() {
        var r = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        var a = new DISPLAY_DEVICE(); a.cb = Marshal.SizeOf(a);
        for (uint i = 0; EnumDisplayDevices(null, i, ref a, 0); i++) {
            var m = new DISPLAY_DEVICE(); m.cb = Marshal.SizeOf(m);
            for (uint j = 0; EnumDisplayDevices(a.DeviceName, j, ref m, 1); j++) {
                if (!string.IsNullOrEmpty(m.DeviceID)) r[m.DeviceID] = a.DeviceName;
                m = new DISPLAY_DEVICE(); m.cb = Marshal.SizeOf(m);
            }
            a = new DISPLAY_DEVICE(); a.cb = Marshal.SizeOf(a);
        }
        return r;
    }

    public static List<OlgaSessaoMonitor> Monitores() {
        var lista = new List<OlgaSessaoMonitor>();
        var w = Novo();
        var telas = Telas();
        uint n = w.GetMonitorDevicePathCount();
        for (uint i = 0; i < n; i++) {
            var m = new OlgaSessaoMonitor();
            try { m.Id = w.GetMonitorDevicePathAt(i); } catch { continue; }
            if (string.IsNullOrEmpty(m.Id)) continue;
            string d; m.Dev = telas.TryGetValue(m.Id, out d) ? d : "";
            try { RECT r = w.GetMonitorRECT(m.Id); m.X = r.L; m.Y = r.T; m.W = r.R - r.L; m.H = r.B - r.T; m.Ativo = m.W > 0 && m.H > 0; }
            catch { m.Ativo = false; }
            lista.Add(m);
        }
        return lista;
    }

    public static string Ler(string id) { try { return Novo().GetWallpaper(id) ?? ""; } catch { return null; } }
    public static bool Gravar(string id, string arquivo) { try { Novo().SetWallpaper(id, arquivo ?? ""); return true; } catch { return false; } }

    // Estender (SDC_APPLY | SDC_TOPOLOGY_EXTEND), o mesmo do AlternarTela e do Playback; 0 = deu certo
    [DllImport("user32.dll")] static extern int SetDisplayConfig(uint numPaths, IntPtr paths, uint numModes, IntPtr modes, uint flags);
    public static int Estender() { try { return SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, 0x80 | 0x4); } catch { return -1; } }
}
'@

$REG = 'HKCU:\Software\OLGA\ModoSessao'
$WU = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
$ALTO = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'   # Alto desempenho (SCHEME_MIN)
$WIN10 = [Environment]::OSVersion.Version.Build -lt 22000

function Get-Reg([string]$nome, $padrao) {
    $v = (Get-ItemProperty $REG -Name $nome -ErrorAction SilentlyContinue).$nome
    if ($null -eq $v) { return $padrao } else { return $v }
}
function Set-Reg([string]$nome, $valor) {
    if (-not (Test-Path $REG)) { New-Item -Path $REG -Force | Out-Null }
    Set-ItemProperty $REG -Name $nome -Value ([string]$valor)
}

function Get-PlanoAtivo {
    $s = (& powercfg.exe /getactivescheme) -join ' '
    if ($s -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $Matches[1].ToLower() }
    return ''
}

# UAC sem escurecer as telas: o pedido de administrador normal (area de trabalho segura) congela o video no
# projetor. Com o modo ligado, PromptOnSecureDesktop=0 (o pedido vira janela comum na tela principal). Quem
# grava no HKLM e a tarefa OLGA_SessaoUAC (criada pelo instalar.ps1 com um UAC, roda elevada e sem janela):
# ela le UACPedido (sessao|normal) daqui, guarda o valor antigo em UACAnterior e devolve no 'normal'.
$SOMUAC = 'HKCU:\AppEvents\Schemes\Apps\.Default\WindowsUAC\.Current'
function Test-TarefaUAC { & schtasks.exe /query /tn 'OLGA_SessaoUAC' 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) }
function Invoke-SessaoUAC([string]$pedido, [bool]$esperar) {
    if (-not (Test-TarefaUAC)) { return $null }
    Set-Reg 'UACFeito' ''
    Set-Reg 'UACPedido' $pedido
    & schtasks.exe /run /tn 'OLGA_SessaoUAC' 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $false }
    if ($esperar) {
        for ($i = 0; $i -lt 30; $i++) { if ((Get-Reg 'UACFeito' '') -eq $pedido) { return $true }; Start-Sleep -Milliseconds 200 }
        return $false
    }
    return $true
}

# papel de parede: com o modo ligado (opcao FundoPreto, padrao 1) toda tela que nao e a da trava fica com fundo
# preto, para o papel de parede nao aparecer no projetor se o player fechar. Em Duplicar as telas tem um fundo so:
# fica preto nas duas. O original de cada monitor fica em HKCU\Software\OLGA\ModoSessao\Fundo (nome = id do
# monitor) e volta ao desligar (tambem na abertura, se sobrou de uma queda).
$REGFUNDO = 'Software\OLGA\ModoSessao\Fundo'
# a mesma imagem do Playback OLGA (um nao guarda como 'original' o preto que o outro pos)
$PRETO = Join-Path $env:LOCALAPPDATA 'OLGA\fundo_preto.png'
function Get-ImagemPreta {
    if (-not (Test-Path $PRETO)) {
        New-Item -ItemType Directory -Force (Split-Path $PRETO) | Out-Null
        $bmp = New-Object System.Drawing.Bitmap 3840, 2160
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::Black); $g.Dispose()
        $bmp.Save($PRETO, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    }
    return $PRETO
}
function Sync-Fundo([bool]$tudoDeVolta) {
    try {
        $mons = @([OlgaSessaoFundo]::Monitores())
        $querer = @{}
        if (-not $tudoDeVolta -and $script:ligado -and (Get-Reg 'FundoPreto' '1') -eq '1') {
            $ativos = @($mons | Where-Object { $_.Ativo })
            $areas = @($ativos | ForEach-Object { "$($_.X),$($_.Y),$($_.W),$($_.H)" } | Select-Object -Unique)
            if ($areas.Count -le 1) { foreach ($m in $mons) { $querer[$m.Id] = $true } }
            else {
                $a = [OlgaSessaoTrava]::Alvo((Get-Reg 'TravaTela' ''))
                foreach ($m in $ativos) {
                    $daTrava = $a -and $(if ($m.Dev) { $m.Dev -eq $a.Dev } else { $m.X -eq $a.X -and $m.Y -eq $a.Y })
                    if (-not $daTrava) { $querer[$m.Id] = $true }
                }
            }
        }
        $k = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($REGFUNDO)
        try {
            $guard = @{}
            foreach ($n in $k.GetValueNames()) { $guard[$n] = [string]$k.GetValue($n) }
            # fundo preto onde falta
            foreach ($id in @($querer.Keys)) {
                if ($guard.ContainsKey($id)) { continue }
                $preto = Get-ImagemPreta
                $atual = [OlgaSessaoFundo]::Ler($id)
                if ($null -eq $atual -or $atual -ieq $preto) { continue }
                # imagem original apagada do disco: guarda a copia que o Windows mantem, para ter o que devolver
                if ($atual -and -not (Test-Path -LiteralPath $atual)) {
                    $tw = Join-Path $env:APPDATA 'Microsoft\Windows\Themes\TranscodedWallpaper'
                    if (Test-Path -LiteralPath $tw) {
                        $copia = Join-Path (Split-Path $PRETO) ('ModoSessao_fundo_' + $guard.Count + '.jpg')
                        Copy-Item -LiteralPath $tw $copia -Force; $atual = $copia
                    }
                }
                $k.SetValue($id, $atual)
                if (-not [OlgaSessaoFundo]::Gravar($id, $preto)) { $k.DeleteValue($id, $false) }
            }
            # devolve o original onde nao e mais para ficar preto (desligou, opcao desmarcada, tela da trava mudou)
            foreach ($id in @($guard.Keys)) {
                if ($querer.ContainsKey($id)) { continue }
                $presente = @($mons | Where-Object { $_.Id -eq $id }).Count -gt 0
                if (-not $presente -and $script:ligado -and -not $tudoDeVolta) { continue }   # projetor desconectado: devolve depois
                [void][OlgaSessaoFundo]::Gravar($id, $guard[$id])
                $k.DeleteValue($id, $false)
            }
        } finally { $k.Close() }
    } catch { }
}

# devolve o que foi guardado (tambem usado na abertura, se sobrou Ligado=1)
function Restore-Estado {
    [OlgaSessaoJanelas]::Desligar()
    Sync-Fundo $true
    [void](Invoke-SessaoUAC 'normal' $true)
    $su = Get-Reg 'SomUACAnterior' ''
    if ($su -like 'v:*' -and (Test-Path $SOMUAC)) { Set-ItemProperty $SOMUAC -Name '(default)' -Value $su.Substring(2) }
    Remove-ItemProperty $REG -Name 'SomUACAnterior' -ErrorAction SilentlyContinue
    $plano = Get-Reg 'PlanoAnterior' ''
    if ($plano) { & powercfg.exe /setactive $plano 2>&1 | Out-Null }
    $prot = Get-Reg 'ProtecaoAnterior' ''
    if ($prot -ne '') { [OlgaSessao]::DefinirProtecao([int]$prot) }
    $foco = Get-Reg 'FocoAnterior' ''
    if ($foco -ne '' -and [int]$foco -ge 0) { [void][OlgaSessao]::DefinirFoco([int]$foco) }
    $som = Get-Reg 'SomAnterior' ''
    if ($som) { [OlgaSessao]::RestaurarSistema($som) }
    [OlgaSessao]::ManterAcordado($false)
    Set-Reg 'Ligado' 0
    foreach ($n in 'PlanoAnterior', 'ProtecaoAnterior', 'FocoAnterior', 'SomAnterior') { Remove-ItemProperty $REG -Name $n -ErrorAction SilentlyContinue }
}

if ($Restaurar) {
    [OlgaSessaoTrava]::Soltar()
    if ((Get-Reg 'Ligado' '0') -eq '1') { Restore-Estado }
    exit
}

# uma instancia so
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_ModoSessao')
try { $temMutex = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $temMutex = $true }
if (-not $temMutex) { exit }

# sobrou ligado de uma queda/reboot: devolve tudo antes de comecar
if ((Get-Reg 'Ligado' '0') -eq '1') { Restore-Estado } else { Sync-Fundo $true }

$script:ligado = $false
$script:automatico = $false
$script:falhas = @()
$script:hIcone = [IntPtr]::Zero

# trava do mouse: junto com o modo sessao (opcao, ligada por padrao) ou sozinha ("Travar agora")
$script:travaManual = $false
$script:travaAplicada = $false
$script:escondido = $false
$script:ultPos = 0L
$script:paradoDesde = Get-Date
# o TravaMouse antigo guardava a tela escolhida: aproveita
if ((Get-Reg 'TravaTela' $null) -eq $null) {
    $velho = (Get-ItemProperty 'HKCU:\Software\OLGA\TravaMouse' -ErrorAction SilentlyContinue)
    if ($velho -and $velho.Tela) { Set-Reg 'TravaTela' $velho.Tela }
    if ($velho -and $velho.Esconder) { Set-Reg 'TravaEsconder' $velho.Esconder }
}
function Test-TravaAtiva { return ($script:travaManual -or ($script:ligado -and (Get-Reg 'TravarNaSessao' '1') -eq '1')) }
function Get-NomeTelaTrava {
    $t = [OlgaSessaoTrava]::Alvo((Get-Reg 'TravaTela' ''))
    if (-not $t) { return 'sem tela' }
    $i = 0; $n = 0
    foreach ($x in [OlgaSessaoTrava]::Telas()) { $i++; if ($x.Dev -eq $t.Dev) { $n = $i } }
    return "tela $n ($($t.W)x$($t.H))" + $(if ($t.Principal) { ' principal' } else { '' })
}
function Show-Ponteiro { if ($script:escondido) { [OlgaSessaoTrava]::RestaurarPonteiro(); $script:escondido = $false } }

function New-Icone([bool]$ligado, [bool]$trava) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $tri = [System.Drawing.Point[]]@((New-Object System.Drawing.Point 12, 8), (New-Object System.Drawing.Point 25, 16), (New-Object System.Drawing.Point 12, 24))
    if ($ligado) {
        $v = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(215, 30, 40))
        $g.FillEllipse($v, 1, 1, 30, 30)
        $g.FillPolygon([System.Drawing.Brushes]::White, $tri)
        $v.Dispose()
    } else {
        $c = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(140, 140, 140)), 2.5
        $g.DrawEllipse($c, 2, 2, 28, 28)
        $g.DrawPolygon($c, $tri)
        $c.Dispose()
    }
    if ($trava) {
        # cadeadinho laranja no canto: mouse preso
        $lar = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 140, 0))
        $pl = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 140, 0)), 2.5
        $g.FillRectangle([System.Drawing.Brushes]::Black, 17, 15, 15, 17)
        $g.DrawArc($pl, 20, 15, 9, 10, 180, 180)
        $g.FillRectangle($lar, 18, 21, 13, 10)
        $lar.Dispose(); $pl.Dispose()
    }
    $g.Dispose()
    $h = $bmp.GetHicon(); $bmp.Dispose()
    return $h
}

function Update-Icone {
    $trava = Test-TravaAtiva
    $h = New-Icone $script:ligado $trava
    $tray.Icon = [System.Drawing.Icon]::FromHandle($h)
    if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaSessao]::DestroyIcon($script:hIcone) }
    $script:hIcone = $h
    if ($script:ligado) {
        $t = 'Sessao: ligada' + $(if ($script:automatico) { ' (Player)' } else { '' }) + $(if ($trava) { ', mouse preso' } else { '' })
        if ($script:falhas) { $t += ' (sem ' + ($script:falhas -join ', ') + ')' }
    } else { $t = 'Sessao: desligada' + $(if ($trava) { ', mouse preso' } else { ' (clique para ligar)' }) }
    if ($t.Length -gt 63) { $t = $t.Substring(0, 60) + '...' }
    $tray.Text = $t
}

# janelas comuns ficam na tela da trava (nunca no projetor) enquanto a sessao estiver ligada
$PLAYERS = 'dcpomatic2_player', 'PotPlayerMini64', 'PotPlayer64', 'PotPlayerMini', 'PotPlayer'
function Set-JanelasForaProjetor {
    if ($script:ligado -and (Get-Reg 'JanelasForaProjetor' '1') -eq '1') {
        # a escolha crua (vazio = a principal do momento), nao o nome resolvido: ao passar de Duplicar para Estender o
        # Windows renomeia as telas (a DISPLAY1 da principal virou o projetor) e as janelas iam todas para la
        $dev = Get-Reg 'TravaTela' ''
        if ($dev -and -not ([OlgaSessaoTrava]::Telas() | Where-Object { $_.Dev -eq $dev })) { $dev = '' }
        [OlgaSessaoJanelas]::Ligar($dev, [string[]]$PLAYERS)
    } else { [OlgaSessaoJanelas]::Desligar() }
}

# tela estendida: com o modo ligado (opcao ImporEstendida, padrao 1), se o Windows ficar com uma tela so (Duplicar),
# volta para Estender; sem segundo monitor ligado o Windows recusa e tenta de novo a cada 30 s
$script:proxEstender = [datetime]::MinValue
function Invoke-ImporEstendida {
    if (-not $script:ligado -or (Get-Reg 'ImporEstendida' '1') -ne '1' -or (Get-Date) -lt $script:proxEstender) { return $false }
    if ([System.Windows.Forms.Screen]::AllScreens.Count -gt 1) { return $false }
    $r = [OlgaSessaoFundo]::Estender()
    if ($r -eq 0) {
        $script:proxEstender = (Get-Date).AddSeconds(5)
        [OlgaBarCliente]::Aviso($tray, 2500, 'Modo sessao', 'O Windows estava com uma tela so (Duplicar): voltei para Estender.', 'Info')
        return $true
    }
    $script:proxEstender = (Get-Date).AddSeconds(30)
    return $false
}
# assinatura das telas: mudou (Duplicar/Estender, projetor ligado ou desligado) -> refaz janelas e papel de parede
function Get-AssinaturaTelas { return (([System.Windows.Forms.Screen]::AllScreens | ForEach-Object { $_.DeviceName + '=' + $_.Bounds }) -join ';') }
$script:assinaturaTelas = ''

function Enable-Sessao([bool]$auto) {
    if ($script:ligado) { return }
    $script:falhas = @()
    Set-Reg 'PlanoAnterior' (Get-PlanoAtivo)
    Set-Reg 'ProtecaoAnterior' ([OlgaSessao]::ProtecaoAtiva())
    Set-Reg 'FocoAnterior' ([OlgaSessao]::LerFoco())
    Set-Reg 'Ligado' 1
    [OlgaSessao]::ManterAcordado($true)
    [OlgaSessao]::DefinirProtecao(0)
    & powercfg.exe /setactive $ALTO 2>&1 | Out-Null
    if ((Get-PlanoAtivo) -ne $ALTO) { $script:falhas += 'Alto desempenho' }
    # Windows 10: Assistente de foco pelo WNF. Windows 11: o "Nao incomodar" novo nao obedece ao WNF e a API
    # de sessao de foco e restrita (testado 30/11/2026, build 26200) -> usar a regra do proprio Windows
    # "Ativar Nao incomodar automaticamente ao usar um aplicativo em tela inteira" (item do menu abre a pagina)
    if ($WIN10) {
        if (-not [OlgaSessao]::DefinirFoco(2) -or [OlgaSessao]::LerFoco() -ne 2) { $script:falhas += 'Nao perturbe' }
    } else { Set-Reg 'FocoAnterior' '' }
    # sons do sistema (bip do volume, avisos, notificacoes) mudos em todas as saidas
    Set-Reg 'SomAnterior' ([OlgaSessao]::SilenciarSistema(''))
    if (-not [OlgaSessao]::SistemaMudo()) { $script:falhas += 'sons do sistema mudos' }
    # pedido de administrador sem escurecer o projetor (sem a tarefa, instalada pelo instalar.ps1, fica como esta)
    if ((Invoke-SessaoUAC 'sessao' $true) -eq $false) { $script:falhas += 'UAC sem escurecer' }
    # som da janela do UAC (evento WindowsUAC; nao passa pelos "Sons do sistema" mudos): vazio durante a sessao
    # so guarda se ainda nao ha um guardado (ligar de novo sem restaurar regravaria o vazio por cima do original)
    if ((Test-Path $SOMUAC) -and -not (Get-Reg 'SomUACAnterior' '')) {
        $v = (Get-Item $SOMUAC).GetValue('')
        Set-Reg 'SomUACAnterior' ('v:' + $(if ($null -eq $v) { '' } else { $v }))
        Set-ItemProperty $SOMUAC -Name '(default)' -Value ''
    }
    $script:ligado = $true
    $script:automatico = $auto
    if (Invoke-ImporEstendida) { Start-Sleep -Milliseconds 1500 }
    $script:assinaturaTelas = Get-AssinaturaTelas
    Set-JanelasForaProjetor
    Sync-Fundo $false
    Update-Icone
    $msg = $(if ($auto) { 'Ligado sozinho: player em tela cheia ou Playback OLGA aberto.' } else { 'Sem suspensao, sem protecao de tela, sons do sistema mudos, Alto desempenho' + $(if ($WIN10) { ', Nao perturbe.' } else { '.' }) })
    if ($script:falhas) { $msg += ' Nao consegui: ' + ($script:falhas -join ', ') + '.' }
    [OlgaBarCliente]::Aviso($tray, 2500, 'Modo sessao LIGADO', $msg, 'Info')
}

function Disable-Sessao {
    if (-not $script:ligado) { return }
    Restore-Estado
    $script:ligado = $false
    $script:automatico = $false
    $script:falhas = @()
    # desligado (a mao ou sozinho): nao religa com o mesmo player ainda em tela cheia;
    # so volta a ligar sozinho depois que o player sair da tela cheia (ou fechar) e entrar de novo
    $script:vetoAuto = $true
    Update-Icone
    [OlgaBarCliente]::Aviso($tray, 1500, 'Modo sessao', 'Desligado: tudo voltou ao que estava.', 'Info')
}

# ---------- Windows Update (administrador) ----------
function Get-PausaWU {
    $v = (Get-ItemProperty $WU -Name PauseUpdatesExpiryTime -ErrorAction SilentlyContinue).PauseUpdatesExpiryTime
    if (-not $v) { return $null }
    try { $d = [datetime]::Parse($v, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal) } catch { return $null }
    $local = $d.ToLocalTime()
    if ($local -lt (Get-Date)) { return $null }
    return $local
}

function Invoke-WUAdmin([bool]$pausar) {
    $k = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
    if ($pausar) {
        $ini = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $fim = (Get-Date).AddDays(7).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $cmds = @()
        foreach ($p in @(@('PauseUpdatesStartTime', $ini), @('PauseUpdatesExpiryTime', $fim),
                         @('PauseFeatureUpdatesStartTime', $ini), @('PauseFeatureUpdatesEndTime', $fim),
                         @('PauseQualityUpdatesStartTime', $ini), @('PauseQualityUpdatesEndTime', $fim))) {
            $cmds += "reg add `"$k`" /v $($p[0]) /t REG_SZ /d $($p[1]) /f"
        }
    } else {
        $cmds = foreach ($n in 'PauseUpdatesStartTime', 'PauseUpdatesExpiryTime', 'PauseFeatureUpdatesStartTime', 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesStartTime', 'PauseQualityUpdatesEndTime') {
            "reg delete `"$k`" /v $n /f"
        }
    }
    try {
        $p = Start-Process cmd.exe -ArgumentList ('/c ' + ($cmds -join ' & ')) -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
        $ok = $true
    } catch { $ok = $false }
    if (-not $ok) { [OlgaBarCliente]::Aviso($tray, 2500, 'Windows Update', 'O pedido de administrador foi recusado.', 'Warning'); return }
    $d = Get-PausaWU
    if ($pausar) { [OlgaBarCliente]::Aviso($tray, 2500, 'Windows Update', $(if ($d) { 'Pausado ate ' + $d.ToString('dd/MM HH:mm') + '.' } else { 'Nao consegui confirmar a pausa.' }), 'Info') }
    else { [OlgaBarCliente]::Aviso($tray, 2500, 'Windows Update', $(if ($d) { 'Ainda aparece pausado.' } else { 'Retomado.' }), 'Info') }
}

# ---------- bandeja ----------
$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miLigar = $menu.Items.Add('Modo sessao ligado')
$miAuto = $menu.Items.Add('Ligar sozinho com o DCP-o-matic Player ou o PotPlayer em tela cheia')
$miJanelas = $menu.Items.Add('Nenhuma janela abre no projetor (vao para a tela da trava)')
$miJanelas.ToolTipText = 'Com o modo ligado: so players e janelas OLGA ficam na outra tela.'
$miJanelas.add_Click({ Set-Reg 'JanelasForaProjetor' $(if ((Get-Reg 'JanelasForaProjetor' '1') -eq '1') { 0 } else { 1 }); Set-JanelasForaProjetor })
$miFundo = $menu.Items.Add('Fundo preto no projetor (esconde o papel de parede)')
$miFundo.ToolTipText = 'Com o modo ligado: se o player fechar, o projetor mostra preto e nao a imagem da area de trabalho. Em Duplicar fica preto nas duas telas. Desligue para usar uma imagem de fundo que possa aparecer.'
$miFundo.add_Click({ Set-Reg 'FundoPreto' $(if ((Get-Reg 'FundoPreto' '1') -eq '1') { 0 } else { 1 }); Sync-Fundo $false })
$miEstendida = $menu.Items.Add('Impor tela estendida (Duplicar volta para Estender)')
$miEstendida.ToolTipText = 'Com o modo ligado: se o Windows ficar com uma tela so, volta para Estender.'
$miEstendida.add_Click({ Set-Reg 'ImporEstendida' $(if ((Get-Reg 'ImporEstendida' '1') -eq '1') { 0 } else { 1 }); $script:proxEstender = [datetime]::MinValue; [void](Invoke-ImporEstendida) })
if (-not $WIN10) {
    $miDnd = $menu.Items.Add('Nao perturbe automatico em tela cheia (Windows 11)...')
    $miDnd.ToolTipText = 'Configuracoes > Notificacoes > Ativar Nao incomodar automaticamente > Ao usar um aplicativo no modo de tela inteira'
    $miDnd.add_Click({ Start-Process 'ms-settings:notifications' })
}
[void]$menu.Items.Add('-')
$miTrava = New-Object System.Windows.Forms.ToolStripMenuItem 'Trava do mouse'
$miTravaSessao = New-Object System.Windows.Forms.ToolStripMenuItem 'Travar junto com o modo sessao'
$miTravaAgora = New-Object System.Windows.Forms.ToolStripMenuItem 'Travar agora (sem o modo sessao)'
$miTravaTelas = New-Object System.Windows.Forms.ToolStripMenuItem 'Prender na tela:'
[void]$miTravaTelas.DropDownItems.Add('...')
$miEsconder = New-Object System.Windows.Forms.ToolStripMenuItem 'Esconder o ponteiro parado (3 s)'
$miEsconder.ToolTipText = 'Para o modo Duplicar, quando a trava nao adianta. Vale com a trava ativa.'
[void]$miTrava.DropDownItems.Add($miTravaSessao)
[void]$miTrava.DropDownItems.Add($miTravaAgora)
[void]$miTrava.DropDownItems.Add($miTravaTelas)
[void]$miTrava.DropDownItems.Add($miEsconder)
[void]$miTrava.DropDownItems.Add('-')
$miTravaInfo = $miTrava.DropDownItems.Add('Ctrl+Alt+Del solta a trava em emergencia'); $miTravaInfo.Enabled = $false
[void]$menu.Items.Add($miTrava)
$miTravaSessao.add_Click({ Set-Reg 'TravarNaSessao' $(if ((Get-Reg 'TravarNaSessao' '1') -eq '1') { 0 } else { 1 }); Update-Icone })
$miTravaAgora.add_Click({ $script:travaManual = -not $script:travaManual; Update-Icone })
$miEsconder.add_Click({
    $novo = (Get-Reg 'TravaEsconder' '0') -ne '1'
    Set-Reg 'TravaEsconder' $(if ($novo) { 1 } else { 0 })
    if (-not $novo) { Show-Ponteiro } else { $script:paradoDesde = Get-Date }
})
[void]$menu.Items.Add('-')
$miWU = $menu.Items.Add('Pausar Windows Update por 7 dias (administrador)')
$miWURet = $menu.Items.Add('Retomar Windows Update (administrador)')
$miLigar.add_Click({ if ($script:ligado) { Disable-Sessao } else { Enable-Sessao $false } })
$miAuto.add_Click({ Set-Reg 'LigarSozinho' $(if ((Get-Reg 'LigarSozinho' '1') -eq '1') { 0 } else { 1 }) })
$miWU.add_Click({ Invoke-WUAdmin $true })
$miWURet.add_Click({ Invoke-WUAdmin $false })
$menu.add_Opening({
    Show-Ponteiro
    $miLigar.Checked = $script:ligado
    $miAuto.Checked = (Get-Reg 'LigarSozinho' '1') -eq '1'
    $miJanelas.Checked = (Get-Reg 'JanelasForaProjetor' '1') -eq '1'
    $miFundo.Checked = (Get-Reg 'FundoPreto' '1') -eq '1'
    $miEstendida.Checked = (Get-Reg 'ImporEstendida' '1') -eq '1'
    $miTrava.Checked = Test-TravaAtiva
    $miTrava.Text = 'Trava do mouse' + $(if (Test-TravaAtiva) { ' (presa na ' + (Get-NomeTelaTrava) + ')' } else { '' })
    $miTravaSessao.Checked = (Get-Reg 'TravarNaSessao' '1') -eq '1'
    $miTravaAgora.Checked = $script:travaManual
    $miEsconder.Checked = (Get-Reg 'TravaEsconder' '0') -eq '1'
    $miTravaTelas.DropDownItems.Clear()
    $alvo = [OlgaSessaoTrava]::Alvo((Get-Reg 'TravaTela' ''))
    $n = 0
    foreach ($t in [OlgaSessaoTrava]::Telas()) {
        $n++
        $mi = New-Object System.Windows.Forms.ToolStripMenuItem ("Tela $n - $($t.W)x$($t.H)" + $(if ($t.Principal) { ' (principal)' } else { '' }))
        $mi.Tag = $t.Dev
        $mi.Checked = $alvo -and $alvo.Dev -eq $t.Dev
        $mi.add_Click({ param($s, $a) Set-Reg 'TravaTela' $s.Tag; Set-JanelasForaProjetor; Sync-Fundo $false })
        [void]$miTravaTelas.DropDownItems.Add($mi)
    }
    $d = Get-PausaWU
    $miWU.Text = $(if ($d) { 'Windows Update pausado ate ' + $d.ToString('dd/MM HH:mm') + ' (pausar mais 7 dias)' } else { 'Pausar Windows Update por 7 dias (administrador)' })
    $miWURet.Enabled = [bool]$d
})
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { if ($script:ligado) { Disable-Sessao } else { Enable-Sessao $false } }
})
Update-Icone
$tray.Visible = $true

# liga sozinho com um player (DCP-o-matic Player ou PotPlayer) em tela cheia; se ligou sozinho, desliga
# quando o player fecha ou quando nenhum player fica em tela cheia por 5 min (o PotPlayer costuma ficar aberto)
$script:ultimaTelaCheia = Get-Date
$script:vetoAuto = $false
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.add_Tick({
    # saida de audio trocada no meio da sessao: os sons do sistema da nova saida tambem ficam mudos
    if ($script:ligado) {
        [void](Invoke-ImporEstendida)
        $sig = Get-AssinaturaTelas
        if ($sig -ne $script:assinaturaTelas) { $script:assinaturaTelas = $sig; Set-JanelasForaProjetor; Sync-Fundo $false }
        $l0 = Get-Reg 'SomAnterior' ''
        $l1 = [OlgaSessao]::SilenciarSistema($l0)
        if ($l1 -ne $l0) { Set-Reg 'SomAnterior' $l1 }
    }
    if ((Get-Reg 'LigarSozinho' '1') -ne '1') { return }
    $pids = @(Get-Process -Name $PLAYERS -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    $cheia = $pids.Count -and [OlgaSessao]::PlayerTelaCheia([int[]]$pids)
    # Playback OLGA aberto (fora do repouso) e sem sessao propria: conta como player em tela cheia
    $mx = $null; $pb = $false
    if ([System.Threading.Mutex]::TryOpenExisting('Local\OLGA_Playback_Ativo', [ref]$mx)) { $mx.Dispose(); $pb = $true }
    if ($pb -and [System.Threading.Mutex]::TryOpenExisting('Local\OLGA_Playback_SessaoPropria', [ref]$mx)) { $mx.Dispose(); $pb = $false }
    if ($cheia -or $pb) { $script:ultimaTelaCheia = Get-Date } else { $script:vetoAuto = $false }
    if (-not $script:ligado) {
        if (($cheia -or $pb) -and -not $script:vetoAuto) { Enable-Sessao $true }
    } elseif ($script:automatico -and -not $pb -and (-not $pids.Count -or ((Get-Date) - $script:ultimaTelaCheia).TotalMinutes -ge 5)) {
        Disable-Sessao
    }
})
$timer.Start()

# 150 ms: aplica/reaplica a trava do mouse e cuida do "esconder o ponteiro parado"
$timerTrava = New-Object System.Windows.Forms.Timer
$timerTrava.Interval = 150
$timerTrava.add_Tick({
    # clique remoto do Retorno (Ctrl+clique) em andamento: o ponteiro foi ao projetor por um instante, nao prender
    $mxr = $null
    if ([System.Threading.Mutex]::TryOpenExisting('Local\OLGA_CliqueRemoto', [ref]$mxr)) { $mxr.Dispose(); return }
    # janela que escapou do evento (ex.: o navegador se reposiciona depois de aparecer)
    if ([OlgaSessaoJanelas]::Ativo) { [OlgaSessaoJanelas]::Varrer() }
    $ativa = Test-TravaAtiva
    if ($ativa) {
        [OlgaSessaoTrava]::Garantir([OlgaSessaoTrava]::Alvo((Get-Reg 'TravaTela' '')))
        if (-not $script:travaAplicada) { $script:travaAplicada = $true; Update-Icone }
        if ((Get-Reg 'TravaEsconder' '0') -eq '1') {
            $pos = [OlgaSessaoTrava]::Posicao()
            if ($pos -ne $script:ultPos) { $script:ultPos = $pos; $script:paradoDesde = Get-Date; Show-Ponteiro }
            elseif (-not $script:escondido -and ((Get-Date) - $script:paradoDesde).TotalSeconds -ge 3) {
                [OlgaSessaoTrava]::EsconderPonteiro(); $script:escondido = $true
            }
        }
    } elseif ($script:travaAplicada) {
        [OlgaSessaoTrava]::Soltar(); Show-Ponteiro
        $script:travaAplicada = $false; Update-Icone
    }
})
$timerTrava.Start()

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'ModoSessao', 8) } catch { }

[System.Windows.Forms.Application]::Run()

$timer.Stop()
$timerTrava.Stop()
[OlgaSessaoTrava]::Soltar()
[OlgaSessaoTrava]::RestaurarPonteiro()
if ($script:ligado) { Restore-Estado }
$tray.Dispose()
if ($script:hIcone -ne [IntPtr]::Zero) { [void][OlgaSessao]::DestroyIcon($script:hIcone) }
$mutex.ReleaseMutex()
