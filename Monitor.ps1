# Monitor.ps1 - monitor do PC na bandeja (pensado para tocar e converter DCPs)
# Icone = temperatura da CPU (numero, fundo verde/amarelo/vermelho). Sem sensor: uso da CPU em %.
# Clique esquerdo: mostra/esconde a janela com os detalhes. Clique direito: menu.
# Janela: CPU (uso, por nucleo, temperatura, consumo, clock, ventoinha), RAM, placa de video
# (uso, VRAM, temperatura, consumo, decodificacao/codificacao de video), discos (atividade,
# leitura/gravacao, espaco livre, temperatura - inclui HDs USB), rede com os dados do ipconfig
# e os programas que mais usam CPU.
# Sensores: LibreHardwareMonitorLib (pasta MonitorLib), funciona com Intel, AMD e NVIDIA/AMD/Intel GPU.
# Precisa de administrador e do driver PawnIO: o instalar.ps1 cria a tarefa agendada OLGA_Monitor
# (no logon, elevada). Sem administrador o monitor abre igual, so sem as temperaturas.
# Uso/clock da CPU, discos, rede e processos vem do proprio Windows (funcionam sempre).
# Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# avisos pelo BarraCliente ([OlgaBarCliente]::Aviso): respeitam o icone 'so na Barra OLGA'
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1') } catch { }
$lib = Join-Path $PSScriptRoot 'MonitorLib'

# dependencias da biblioteca de sensores: carregar da pasta MonitorLib (qualquer versao)
Add-Type @'
using System;
using System.IO;
using System.Reflection;
public static class OlgaMonResolver {
    static string pasta;
    public static void Registrar(string p) {
        pasta = p;
        AppDomain.CurrentDomain.AssemblyResolve += delegate (object s, ResolveEventArgs e) {
            string f = Path.Combine(pasta, new AssemblyName(e.Name).Name + ".dll");
            return File.Exists(f) ? Assembly.LoadFrom(f) : null;
        };
    }
}
'@
[OlgaMonResolver]::Registrar($lib)

$refs = @('System.Windows.Forms', 'System.Drawing', 'System.Management', 'System.Core', (Join-Path $lib 'LibreHardwareMonitorLib.dll'))
Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Linq;
using System.Management;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using LibreHardwareMonitor.Hardware;

public class MonDisco { public int Indice; public string Letras = ""; public string Modelo = ""; public double Ativo, LerMB, GravarMB; public double Temp = double.NaN; public string Livre = ""; }
public class MonRede { public string Desc = "", Velocidade = "", Mac = "", Ipv4 = "", Gateway = "", Dns = "", Ipv6 = ""; public bool Dhcp; public double RxMbps, TxMbps; }
public class MonProc { public string Nome; public double Cpu; public double MemMB; }

public class MonDados {
    public string CpuNome = "";
    public double CpuUso;
    public double[] Nucleos = new double[0];
    public double CpuTemp = double.NaN, CpuPot = double.NaN, CpuGHz = double.NaN, CpuFan = double.NaN;
    public double RamUsoGB, RamTotGB, RamPct;
    public string GpuNome = "";
    public double GpuUso = double.NaN, GpuTemp = double.NaN, GpuPot = double.NaN, VramUso = double.NaN, VramTot = double.NaN, GpuDecod = double.NaN, GpuCod = double.NaN;
    public List<MonDisco> Discos = new List<MonDisco>();
    public List<MonRede> Redes = new List<MonRede>();
    public List<MonProc> Procs = new List<MonProc>();
    public bool Sensores;
    public string AvisoSensores = "";
}

// coleta tudo numa thread propria (a interface so desenha o ultimo retrato)
public class MonColetor {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    class MEMSTATUS { public uint dwLength = 64; public uint dwMemoryLoad; public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual; }
    [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)] static extern bool GlobalMemoryStatusEx([In, Out] MEMSTATUS m);

    public volatile MonDados Atual = new MonDados();
    public bool Elevado;
    volatile bool parar;
    Thread th;

    Computer pc; bool lhmOk; string lhmErro = "";
    DateTime ultDisco = DateTime.MinValue;
    Dictionary<string, double> tempDisco = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);

    PerformanceCounter cpuTot, cpuPerf;
    List<PerformanceCounter> nucleos = new List<PerformanceCounter>();
    double maxMHz = 0;
    string cpuNomeWmi = "";

    Dictionary<string, PerformanceCounter[]> discos = new Dictionary<string, PerformanceCounter[]>();
    Dictionary<int, string> modelos = new Dictionary<int, string>();
    DateTime ultInst = DateTime.MinValue;

    Dictionary<string, long[]> redeAnt = new Dictionary<string, long[]>();
    DateTime redeT = DateTime.MinValue;

    Dictionary<int, TimeSpan> procAnt = new Dictionary<int, TimeSpan>();
    DateTime procT = DateTime.MinValue;
    List<MonProc> procCache = new List<MonProc>();
    int volta = 0;

    public void Iniciar() {
        Elevado = new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator);
        th = new Thread(Laco); th.IsBackground = true; th.Start();
    }
    public void Parar() { parar = true; try { if (pc != null) pc.Close(); } catch { } }

    void Laco() {
        try { Preparar(); } catch { }
        while (!parar) {
            var t0 = DateTime.Now;
            try { Atual = Coletar(); } catch { }
            int resto = 1000 - (int)(DateTime.Now - t0).TotalMilliseconds;
            Thread.Sleep(Math.Max(200, resto));
        }
    }

    void Preparar() {
        try {
            cpuTot = new PerformanceCounter("Processor Information", "% Processor Utility", "_Total");
            cpuPerf = new PerformanceCounter("Processor Information", "% Processor Performance", "_Total");
            var cat = new PerformanceCounterCategory("Processor Information");
            var inst = cat.GetInstanceNames().Where(i => !i.EndsWith("_Total")).OrderBy(i => {
                var p = i.Split(','); int a = 0, b = 0; int.TryParse(p[0], out a); if (p.Length > 1) int.TryParse(p[1], out b); return a * 1000 + b; }).ToList();
            foreach (var i in inst) nucleos.Add(new PerformanceCounter("Processor Information", "% Processor Utility", i));
            cpuTot.NextValue(); cpuPerf.NextValue(); foreach (var n in nucleos) n.NextValue();
        } catch { }
        try {
            using (var s = new ManagementObjectSearcher("SELECT Name, MaxClockSpeed FROM Win32_Processor"))
                foreach (ManagementObject o in s.Get()) { cpuNomeWmi = ((string)o["Name"] ?? "").Trim(); maxMHz = Convert.ToDouble(o["MaxClockSpeed"]); break; }
        } catch { }
        try {
            pc = new Computer();
            pc.IsCpuEnabled = true; pc.IsGpuEnabled = true; pc.IsMotherboardEnabled = true; pc.IsStorageEnabled = true;
            pc.Open();
            lhmOk = true;
        } catch (Exception ex) { lhmOk = false; lhmErro = ex.Message; }
    }

    static double V(ISensor s) { return s.Value.HasValue ? (double)s.Value.Value : double.NaN; }

    IEnumerable<ISensor> Sensores(IHardware h) {
        foreach (var s in h.Sensors) yield return s;
        foreach (var sub in h.SubHardware) foreach (var s in sub.Sensors) yield return s;
    }

    void LerSensores(MonDados d) {
        if (!lhmOk) { d.AvisoSensores = Elevado ? "Sensores indisponiveis: " + lhmErro : "Sem temperaturas: o monitor nao esta rodando como administrador."; return; }
        bool atualizarDiscos = (DateTime.Now - ultDisco).TotalSeconds >= 10;
        IHardware gpu = null; int gpuPri = 99;
        foreach (IHardware h in pc.Hardware) {
            if (h.HardwareType == HardwareType.Storage) {
                if (!atualizarDiscos) continue;
                try { h.Update(); } catch { continue; }
                double t = double.NaN;
                foreach (var s in h.Sensors) if (s.SensorType == SensorType.Temperature && s.Value.HasValue) { t = V(s); break; }
                if (!double.IsNaN(t)) tempDisco[h.Name.Trim()] = t;
                continue;
            }
            try { h.Update(); foreach (var sub in h.SubHardware) sub.Update(); } catch { continue; }
            if (h.HardwareType == HardwareType.Cpu) {
                d.CpuNome = h.Name;
                int melhor = 99;
                foreach (var s in Sensores(h)) {
                    if (s.SensorType == SensorType.Temperature && s.Value.HasValue) {
                        string n = s.Name; int p = 9;
                        if (n.Contains("Tctl/Tdie")) p = 0;
                        else if (n.Contains("Package")) p = 1;
                        else if (n.Contains("Tctl")) p = 2;
                        else if (n.Contains("Tdie") || n.Contains("CCD")) p = 3;
                        else if (n.Contains("Core Max")) p = 4;
                        else if (n.Contains("Core Average")) p = 5;
                        if (p < melhor) { melhor = p; d.CpuTemp = V(s); }
                    }
                    if (s.SensorType == SensorType.Power && s.Name.Contains("Package") && s.Value.HasValue) d.CpuPot = V(s);
                }
                d.Sensores = true;
            } else if (h.HardwareType == HardwareType.Motherboard) {
                foreach (var s in Sensores(h)) {
                    if (s.SensorType == SensorType.Fan && s.Name.IndexOf("CPU", StringComparison.OrdinalIgnoreCase) >= 0 && s.Value.HasValue && double.IsNaN(d.CpuFan)) d.CpuFan = V(s);
                }
            } else if (h.HardwareType == HardwareType.GpuNvidia || h.HardwareType == HardwareType.GpuAmd || h.HardwareType == HardwareType.GpuIntel) {
                int p = h.HardwareType == HardwareType.GpuIntel ? 2 : 1;   // placa dedicada antes da integrada
                if (p < gpuPri) { gpuPri = p; gpu = h; }
            }
        }
        // sem administrador a biblioteca devolve 0 em vez de "sem leitura"
        if (d.CpuTemp <= 0) d.CpuTemp = double.NaN;
        if (d.CpuPot <= 0) d.CpuPot = double.NaN;
        if (!Elevado) d.AvisoSensores = "Sem temperatura da CPU e dos discos: o monitor nao esta rodando como administrador (tarefa OLGA_Monitor).";
        // temperatura da CPU pela placa-mae, se o processador nao informou
        if (double.IsNaN(d.CpuTemp)) {
            foreach (IHardware h in pc.Hardware) if (h.HardwareType == HardwareType.Motherboard)
                foreach (var s in Sensores(h)) if (s.SensorType == SensorType.Temperature && s.Name.Trim().Equals("CPU", StringComparison.OrdinalIgnoreCase) && s.Value.HasValue && V(s) > 0) d.CpuTemp = V(s);
        }
        if (gpu != null) {
            d.GpuNome = gpu.Name;
            double d3dMax = double.NaN, dec = double.NaN, enc = double.NaN, motor = double.NaN;
            foreach (var s in Sensores(gpu)) {
                string n = s.Name; double v = V(s);
                if (double.IsNaN(v)) continue;
                if (s.SensorType == SensorType.Load) {
                    if (n == "GPU Core") d.GpuUso = v;
                    else if (n.StartsWith("D3D")) {
                        if (n.Contains("Video Decode")) dec = double.IsNaN(dec) ? v : Math.Max(dec, v);
                        else if (n.Contains("Video Encode")) enc = double.IsNaN(enc) ? v : Math.Max(enc, v);
                        if (double.IsNaN(d3dMax) || v > d3dMax) d3dMax = v;
                    } else if (n.Contains("Video Engine")) motor = v;
                } else if (s.SensorType == SensorType.Temperature) {
                    if (n == "GPU Core" || double.IsNaN(d.GpuTemp)) d.GpuTemp = v;
                } else if (s.SensorType == SensorType.Power) {
                    if (n.Contains("Package") || n == "GPU Power" || double.IsNaN(d.GpuPot)) d.GpuPot = v;
                } else if (s.SensorType == SensorType.SmallData) {
                    if (n == "GPU Memory Used" || (n.Contains("Dedicated Memory Used") && double.IsNaN(d.VramUso))) d.VramUso = v;
                    else if (n == "GPU Memory Total" || (n.Contains("Dedicated Memory Total") && double.IsNaN(d.VramTot))) d.VramTot = v;
                }
            }
            if (double.IsNaN(d.GpuUso)) d.GpuUso = d3dMax;
            d.GpuDecod = !double.IsNaN(dec) ? dec : motor;
            d.GpuCod = enc;
        }
        if (atualizarDiscos) ultDisco = DateTime.Now;
    }

    void LerDiscos(MonDados d) {
        if ((DateTime.Now - ultInst).TotalSeconds >= 5) {
            ultInst = DateTime.Now;
            string[] inst;
            try { inst = new PerformanceCounterCategory("PhysicalDisk").GetInstanceNames(); } catch { inst = new string[0]; }
            var novas = inst.Where(i => i != "_Total").ToList();
            bool mudou = novas.Count != discos.Count || novas.Any(i => !discos.ContainsKey(i));
            if (mudou) {
                foreach (var k in discos.Keys.Where(k => !novas.Contains(k)).ToList()) { foreach (var c in discos[k]) c.Dispose(); discos.Remove(k); }
                foreach (var i in novas) if (!discos.ContainsKey(i)) {
                    try {
                        var c = new PerformanceCounter[] {
                            new PerformanceCounter("PhysicalDisk", "% Idle Time", i),
                            new PerformanceCounter("PhysicalDisk", "Disk Read Bytes/sec", i),
                            new PerformanceCounter("PhysicalDisk", "Disk Write Bytes/sec", i) };
                        foreach (var x in c) x.NextValue();
                        discos[i] = c;
                    } catch { }
                }
                try {
                    modelos.Clear();
                    using (var s = new ManagementObjectSearcher("SELECT Index, Model FROM Win32_DiskDrive"))
                        foreach (ManagementObject o in s.Get()) modelos[Convert.ToInt32(o["Index"])] = ((string)o["Model"] ?? "").Trim();
                } catch { }
            }
        }
        foreach (var kv in discos.OrderBy(k => k.Key)) {
            var md = new MonDisco();
            var partes = kv.Key.Split(new[] { ' ' }, 2);
            int.TryParse(partes[0], out md.Indice);
            md.Letras = partes.Length > 1 ? partes[1].Trim() : "";
            try {
                md.Ativo = Math.Max(0, Math.Min(100, 100 - kv.Value[0].NextValue()));
                md.LerMB = kv.Value[1].NextValue() / 1048576.0;
                md.GravarMB = kv.Value[2].NextValue() / 1048576.0;
            } catch { }
            string mod; if (modelos.TryGetValue(md.Indice, out mod)) md.Modelo = mod;
            double t; if (md.Modelo != "" && tempDisco.TryGetValue(md.Modelo, out t)) md.Temp = t;
            var livres = new List<string>();
            foreach (var l in md.Letras.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries)) {
                try { var di = new DriveInfo(l); if (di.IsReady) livres.Add(l + " " + Tam(di.AvailableFreeSpace) + " livres de " + Tam(di.TotalSize)); } catch { }
            }
            md.Livre = string.Join("  |  ", livres);
            d.Discos.Add(md);
        }
    }

    public static string Tam(long b) {
        double g = b / 1073741824.0;
        return g >= 1000 ? (g / 1024).ToString("0.0") + " TB" : g.ToString(g >= 100 ? "0" : "0.0") + " GB";
    }

    void LerRede(MonDados d) {
        var agora = DateTime.Now;
        double dt = (agora - redeT).TotalSeconds; redeT = agora;
        NetworkInterface[] nis;
        try { nis = NetworkInterface.GetAllNetworkInterfaces(); } catch { return; }
        foreach (var ni in nis) {
            if (ni.OperationalStatus != OperationalStatus.Up) continue;
            if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback || ni.NetworkInterfaceType == NetworkInterfaceType.Tunnel) continue;
            var r = new MonRede();
            r.Desc = ni.Description;
            long sp = ni.Speed;
            r.Velocidade = sp <= 0 ? "" : sp >= 1000000000 ? (sp / 1e9).ToString("0.#") + " Gb/s" : (sp / 1e6).ToString("0") + " Mb/s";
            var mac = ni.GetPhysicalAddress().GetAddressBytes();
            r.Mac = string.Join("-", mac.Select(b => b.ToString("X2")));
            try {
                var ip = ni.GetIPProperties();
                r.Ipv4 = string.Join(", ", ip.UnicastAddresses.Where(u => u.Address.AddressFamily == AddressFamily.InterNetwork).Select(u => u.Address + "/" + u.PrefixLength));
                r.Ipv6 = string.Join(", ", ip.UnicastAddresses.Where(u => u.Address.AddressFamily == AddressFamily.InterNetworkV6 && !u.Address.IsIPv6LinkLocal).Select(u => u.Address.ToString()).Take(1));
                r.Gateway = string.Join(", ", ip.GatewayAddresses.Where(g => g.Address.AddressFamily == AddressFamily.InterNetwork).Select(g => g.Address.ToString()));
                r.Dns = string.Join(", ", ip.DnsAddresses.Where(a => a.AddressFamily == AddressFamily.InterNetwork).Select(a => a.ToString()));
                try { var v4 = ip.GetIPv4Properties(); r.Dhcp = v4 != null && v4.IsDhcpEnabled; } catch { }
                if (r.Ipv4 == "") continue;   // adaptador sem IPv4 (virtual, desconectado de fato)
                var st = ni.GetIPStatistics();
                long[] ant;
                if (redeAnt.TryGetValue(ni.Id, out ant) && dt > 0.2) {
                    r.RxMbps = Math.Max(0, (st.BytesReceived - ant[0]) * 8 / dt / 1e6);
                    r.TxMbps = Math.Max(0, (st.BytesSent - ant[1]) * 8 / dt / 1e6);
                }
                redeAnt[ni.Id] = new long[] { st.BytesReceived, st.BytesSent };
            } catch { continue; }
            d.Redes.Add(r);
        }
    }

    void LerProcessos(MonDados d) {
        var agora = DateTime.Now;
        double ms = (agora - procT).TotalMilliseconds;
        if (ms < 1900) { d.Procs = procCache; return; }
        procT = agora;
        var atual = new Dictionary<int, TimeSpan>();
        var porNome = new Dictionary<string, MonProc>(StringComparer.OrdinalIgnoreCase);
        int cores = Environment.ProcessorCount;
        foreach (var p in Process.GetProcesses()) {
            try {
                if (p.Id == 0) continue;
                var t = p.TotalProcessorTime; atual[p.Id] = t;
                TimeSpan a; double cpu = 0;
                if (procAnt.TryGetValue(p.Id, out a) && ms > 0) cpu = (t - a).TotalMilliseconds / (ms * cores) * 100;
                MonProc mp;
                if (!porNome.TryGetValue(p.ProcessName, out mp)) { mp = new MonProc(); mp.Nome = p.ProcessName; porNome[p.ProcessName] = mp; }
                mp.Cpu += cpu; mp.MemMB += p.WorkingSet64 / 1048576.0;
            } catch { }
            finally { p.Dispose(); }
        }
        procAnt = atual;
        procCache = porNome.Values.OrderByDescending(x => x.Cpu).ThenByDescending(x => x.MemMB).Take(6).ToList();
        d.Procs = procCache;
    }

    MonDados Coletar() {
        var d = new MonDados();
        volta++;
        try {
            d.CpuUso = Math.Min(100, cpuTot.NextValue());
            d.Nucleos = nucleos.Select(n => (double)Math.Min(100, n.NextValue())).ToArray();
            if (maxMHz > 0) d.CpuGHz = cpuPerf.NextValue() / 100.0 * maxMHz / 1000.0;
        } catch { }
        d.CpuNome = cpuNomeWmi;
        var m = new MEMSTATUS();
        if (GlobalMemoryStatusEx(m)) {
            d.RamTotGB = m.ullTotalPhys / 1073741824.0;
            d.RamUsoGB = (m.ullTotalPhys - m.ullAvailPhys) / 1073741824.0;
            d.RamPct = d.RamTotGB > 0 ? d.RamUsoGB / d.RamTotGB * 100 : 0;
        }
        try { LerSensores(d); } catch (Exception ex) { d.AvisoSensores = "Erro nos sensores: " + ex.Message; }
        if (d.CpuNome == "") d.CpuNome = cpuNomeWmi;
        try { LerDiscos(d); } catch { }
        try { LerRede(d); } catch { }
        try { LerProcessos(d); } catch { }
        return d;
    }

    public string TextoIpconfig() {
        var d = Atual; var sb = new StringBuilder();
        sb.AppendLine(Environment.MachineName);
        foreach (var r in d.Redes) {
            sb.AppendLine();
            sb.AppendLine(r.Desc + (r.Velocidade != "" ? " (" + r.Velocidade + ")" : ""));
            sb.AppendLine("  IPv4 ........: " + r.Ipv4);
            if (r.Ipv6 != "") sb.AppendLine("  IPv6 ........: " + r.Ipv6);
            sb.AppendLine("  Gateway .....: " + r.Gateway);
            sb.AppendLine("  DNS .........: " + r.Dns);
            sb.AppendLine("  MAC .........: " + r.Mac);
            sb.AppendLine("  DHCP ........: " + (r.Dhcp ? "sim" : "nao"));
        }
        return sb.ToString();
    }
}

// teste de velocidade da internet (servidor publico do Cloudflare, o mesmo de speed.cloudflare.com)
public class MonVelocidade {
    const string BAIXAR = "https://speed.cloudflare.com/__down?bytes=";
    const string ENVIAR = "https://speed.cloudflare.com/__up";
    const string UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) monitor";
    const string REG = @"Software\OLGA\Monitor\Velocidade";
    const int CONEXOES = 6, SEGUNDOS = 8;

    public volatile bool Testando;
    public volatile string Fase = "";
    public double Down = double.NaN, Up = double.NaN, Ping = double.NaN, AoVivo = double.NaN;
    public DateTime Quando = DateTime.MinValue;
    public string Erro = "", Adiado = "";
    public bool Auto = true;
    public MonColetor Col;
    volatile bool parar;
    int ocupado = 0;
    List<HttpWebRequestHolder> abertos = new List<HttpWebRequestHolder>();
    class HttpWebRequestHolder { public System.Net.HttpWebRequest R; }

    // so mede quando pedido (botao "Medir agora" na janela ou menu); sem medicao automatica
    public void Iniciar() { Carregar(); }
    public void Parar() { parar = true; }

    public void TestarAgora() {
        if (Testando) return;
        var th = new Thread(delegate () { Executar(); });
        th.IsBackground = true; th.Start();
    }
    public void DefinirAuto(bool sim) { Auto = sim; Salvar(); }

    void Carregar() {
        try {
            var k = Registry.CurrentUser.OpenSubKey(REG);
            if (k == null) return;
            Down = double.Parse((string)k.GetValue("Down", "NaN"), System.Globalization.CultureInfo.InvariantCulture);
            Up = double.Parse((string)k.GetValue("Up", "NaN"), System.Globalization.CultureInfo.InvariantCulture);
            Ping = double.Parse((string)k.GetValue("Ping", "NaN"), System.Globalization.CultureInfo.InvariantCulture);
            Quando = new DateTime(long.Parse((string)k.GetValue("Quando", "0")));
            Auto = (string)k.GetValue("Auto", "1") == "1";
            k.Close();
        } catch { }
    }
    void Salvar() {
        try {
            var k = Registry.CurrentUser.CreateSubKey(REG);
            var ci = System.Globalization.CultureInfo.InvariantCulture;
            k.SetValue("Down", Down.ToString(ci)); k.SetValue("Up", Up.ToString(ci)); k.SetValue("Ping", Ping.ToString(ci));
            k.SetValue("Quando", Quando.Ticks.ToString()); k.SetValue("Auto", Auto ? "1" : "0");
            k.Close();
        } catch { }
    }

    void Executar() {
        if (Interlocked.Exchange(ref ocupado, 1) == 1) return;
        Testando = true; Erro = ""; AoVivo = double.NaN;
        try {
            System.Net.ServicePointManager.SecurityProtocol |= System.Net.SecurityProtocolType.Tls12;
            System.Net.ServicePointManager.DefaultConnectionLimit = Math.Max(System.Net.ServicePointManager.DefaultConnectionLimit, 32);
            System.Net.ServicePointManager.Expect100Continue = false;
            Fase = "ping"; double p = MedirPing();
            Fase = "download"; double d = Medir(false);
            Fase = "upload"; double u = Medir(true);
            Ping = p; Down = d; Up = u; Quando = DateTime.Now;
            Salvar();
        } catch (Exception ex) { Erro = ex.Message; }
        finally { Testando = false; Fase = ""; AoVivo = double.NaN; Interlocked.Exchange(ref ocupado, 0); }
    }

    double MedirPing() {
        var tempos = new List<double>();
        for (int i = 0; i < 9; i++) {
            var r = (System.Net.HttpWebRequest)System.Net.WebRequest.Create(BAIXAR + "0");
            r.UserAgent = UA; r.Timeout = 5000; r.KeepAlive = true;
            var sw = Stopwatch.StartNew();
            using (var resp = r.GetResponse()) { }
            if (i > 0) tempos.Add(sw.Elapsed.TotalMilliseconds);   // a 1a inclui a abertura da conexao
        }
        tempos.Sort();
        return tempos[tempos.Count / 2];
    }

    // download ou upload com varias conexoes; ignora o primeiro 1,5 s (aceleracao da conexao)
    double Medir(bool enviar) {
        long total = 0;
        bool fim = false;
        // pedacos de 5 MB: acima de ~10 MB o Cloudflare passa a responder 429 (limite) depois de alguns testes;
        // se limitar mesmo assim, o pedaco cai pela metade
        int pedaco = 5000000, limitados = 0;
        var threads = new List<Thread>();
        var buf = new byte[65536];
        new Random().NextBytes(buf);
        for (int c = 0; c < CONEXOES; c++) {
            var th = new Thread(delegate () {
                var lido = new byte[65536];
                while (!Volatile.Read(ref fim)) {
                    var h = new HttpWebRequestHolder();
                    try {
                        System.Net.HttpWebRequest r;
                        if (!enviar) r = (System.Net.HttpWebRequest)System.Net.WebRequest.Create(BAIXAR + Volatile.Read(ref pedaco));
                        else {
                            r = (System.Net.HttpWebRequest)System.Net.WebRequest.Create(ENVIAR);
                            r.Method = "POST"; r.ContentType = "application/octet-stream";
                            r.ContentLength = 20000000; r.AllowWriteStreamBuffering = false;
                        }
                        r.UserAgent = UA; r.Timeout = 15000; r.ReadWriteTimeout = 15000;
                        h.R = r; lock (abertos) abertos.Add(h);
                        if (!enviar) {
                            using (var resp = r.GetResponse()) using (var s = resp.GetResponseStream()) {
                                int n;
                                while (!Volatile.Read(ref fim) && (n = s.Read(lido, 0, lido.Length)) > 0) Interlocked.Add(ref total, n);
                            }
                        } else {
                            long falta = r.ContentLength;
                            using (var s = r.GetRequestStream()) {
                                while (!Volatile.Read(ref fim) && falta > 0) {
                                    int n = (int)Math.Min(buf.Length, falta);
                                    s.Write(buf, 0, n); falta -= n; Interlocked.Add(ref total, n);
                                }
                            }
                            if (!Volatile.Read(ref fim)) using (var resp = r.GetResponse()) { }
                        }
                    } catch (System.Net.WebException ex) {
                        var hr = ex.Response as System.Net.HttpWebResponse;
                        if (hr != null && ((int)hr.StatusCode == 429 || (int)hr.StatusCode == 403)) {
                            Interlocked.Increment(ref limitados);
                            int atual = Volatile.Read(ref pedaco);
                            if (atual > 500000) Interlocked.CompareExchange(ref pedaco, atual / 2, atual);
                        }
                        if (hr != null) hr.Close();
                        if (!Volatile.Read(ref fim)) Thread.Sleep(200);
                    } catch { if (!Volatile.Read(ref fim)) Thread.Sleep(200); }
                    finally { lock (abertos) abertos.Remove(h); }
                }
            });
            th.IsBackground = true; th.Start(); threads.Add(th);
        }
        var sw = Stopwatch.StartNew();
        long marcoB = -1; double marcoT = 0;
        while (sw.Elapsed.TotalSeconds < SEGUNDOS && !parar) {
            Thread.Sleep(200);
            double t = sw.Elapsed.TotalSeconds; long b = Interlocked.Read(ref total);
            if (marcoB < 0 && t >= 1.5) { marcoB = b; marcoT = t; }
            AoVivo = marcoB >= 0 && t > marcoT + 0.3 ? (b - marcoB) * 8 / (t - marcoT) / 1e6 : b * 8 / t / 1e6;
        }
        double tf = sw.Elapsed.TotalSeconds; long bf = Interlocked.Read(ref total);
        Volatile.Write(ref fim, true);
        lock (abertos) foreach (var h in abertos) try { if (h.R != null) h.R.Abort(); } catch { }
        foreach (var th in threads) th.Join(3000);
        AoVivo = double.NaN;
        if (marcoB < 0 || tf <= marcoT) throw new Exception("teste interrompido");
        if (bf - marcoB <= 0)
            throw new Exception(limitados > 0 ? "o servidor limitou os testes, tente mais tarde" : (enviar ? "upload" : "download") + " sem resposta");
        return (bf - marcoB) * 8 / (tf - marcoT) / 1e6;
    }
}

public class OlgaMonForm : Form {
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    const string REG = @"Software\OLGA\Monitor";
    const int LARG = 440;

    public MonColetor Col = new MonColetor();
    public MonVelocidade Vel = new MonVelocidade();
    NotifyIcon tray;
    System.Windows.Forms.Timer tmr;
    IntPtr hIcone = IntPtr.Zero;
    string chaveIcone = null;
    bool saindo = false;

    Font fTxt = new Font("Segoe UI", 9f), fTit = new Font("Segoe UI", 9f, FontStyle.Bold), fPeq = new Font("Segoe UI", 8f);
    Color cFundo = Color.FromArgb(18, 18, 18), cTxt = Color.FromArgb(210, 210, 210), cDim = Color.FromArgb(135, 135, 135),
          cTit = Color.FromArgb(255, 150, 30), cTrilho = Color.FromArgb(42, 42, 42),
          cVerde = Color.FromArgb(40, 190, 80), cAmarelo = Color.FromArgb(235, 180, 30), cVermelho = Color.FromArgb(230, 50, 50);

    public OlgaMonForm(NotifyIcon t) {
        tray = t;
        Text = "Monitor (OLGA)";
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        BackColor = cFundo;
        ClientSize = new Size(LARG, 600);
        Carregar();
        Col.Iniciar();
        Vel.Col = Col;
        Vel.Iniciar();
        tmr = new System.Windows.Forms.Timer();
        tmr.Interval = 1000;
        int passo = 0;
        tmr.Tick += delegate {
            // durante o teste de velocidade o ponteiro anda a cada 0,25 s
            tmr.Interval = Vel.Testando && Visible ? 250 : 1000;
            if (Visible) Invalidate();
            if (!Vel.Testando || ++passo % 4 == 0) AtualizarBandeja();
        };
        tmr.Start();
    }

    protected override CreateParams CreateParams {
        get { CreateParams cp = base.CreateParams; cp.ExStyle |= 0x80 | 0x08000000; return cp; }
    }
    protected override bool ShowWithoutActivation { get { return true; } }

    void Carregar() {
        int x = int.MinValue, y = 0; bool topo = true;
        try {
            var k = Registry.CurrentUser.OpenSubKey(REG);
            if (k != null) {
                x = int.Parse((string)k.GetValue("X", int.MinValue.ToString()));
                y = int.Parse((string)k.GetValue("Y", "0"));
                topo = (string)k.GetValue("Topo", "1") == "1";
                k.Close();
            }
        } catch { x = int.MinValue; }
        TopMost = topo;
        var r = new Rectangle(x, y, Width, 200);
        bool naTela = false;
        if (x != int.MinValue) foreach (Screen s in Screen.AllScreens) if (s.WorkingArea.IntersectsWith(r)) naTela = true;
        if (!naTela) { var wa = Screen.PrimaryScreen.WorkingArea; x = wa.Right - Width - 12; y = wa.Top + 12; }
        Location = new Point(x, y);
    }

    public void Salvar() {
        try {
            var k = Registry.CurrentUser.CreateSubKey(REG);
            k.SetValue("X", Left.ToString()); k.SetValue("Y", Top.ToString());
            k.SetValue("Topo", TopMost ? "1" : "0");
            k.SetValue("Visivel", Visible ? "1" : "0");
            k.Close();
        } catch { }
    }
    public bool EstavaVisivel() {
        try { var k = Registry.CurrentUser.OpenSubKey(REG); if (k == null) return false; bool v = (string)k.GetValue("Visivel", "0") == "1"; k.Close(); return v; } catch { return false; }
    }
    public void Alternar() {
        if (Visible) Hide(); else { Invalidate(); Show(); if (TopMost) { TopMost = false; TopMost = true; } }
        Salvar();
    }
    public void SempreNaFrente(bool sim) { TopMost = sim; Salvar(); }
    public string TextoIpconfig() { return Col.TextoIpconfig(); }
    public void Encerrar() {
        saindo = true; tmr.Stop(); Salvar(); Col.Parar(); Vel.Parar();
        if (hIcone != IntPtr.Zero) { DestroyIcon(hIcone); hIcone = IntPtr.Zero; }
    }
    protected override void OnFormClosing(FormClosingEventArgs e) {
        if (!saindo && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); Salvar(); return; }
        base.OnFormClosing(e);
    }
    Rectangle btnMedir = Rectangle.Empty, btnRecolher = Rectangle.Empty;
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e);
        if (e.Button != MouseButtons.Left) return;
        if (btnRecolher.Contains(e.Location)) { Alternar(); return; }
        if (btnMedir.Contains(e.Location)) { if (!Vel.Testando) { Vel.TestarAgora(); Invalidate(); } return; }
        ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); Salvar();
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        Cursor = btnRecolher.Contains(e.Location) || (btnMedir.Contains(e.Location) && !Vel.Testando) ? Cursors.Hand : Cursors.Default;
    }

    // ---------- desenho ----------
    Color CorPct(double p) { return p >= 85 ? cVermelho : p >= 60 ? cAmarelo : cVerde; }
    Color CorTemp(double t, double alerta, double critico) { return double.IsNaN(t) ? cDim : t >= critico ? cVermelho : t >= alerta ? cAmarelo : cVerde; }
    static string N(double v, string f) { return double.IsNaN(v) ? "-" : v.ToString(f); }
    static string Mb(double v) { return v >= 100 ? v.ToString("0") : v >= 10 ? v.ToString("0.0") : v.ToString("0.00"); }

    void Txt(Graphics g, string s, Font f, Color c, int x, int y, int w, bool dir) {
        TextRenderer.DrawText(g, s, f, new Rectangle(x, y, w, f.Height + 2), c,
            TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine | (dir ? TextFormatFlags.Right : TextFormatFlags.Left));
    }
    void Titulo(Graphics g, ref int y, string t, string dir) {
        y += 6;
        Txt(g, t, fTit, cTit, 10, y, 150, false);
        if (dir != null) Txt(g, dir, fPeq, cDim, 120, y + 1, LARG - 130, true);
        y += fTit.Height + 2;
        using (var p = new Pen(Color.FromArgb(55, 55, 55))) g.DrawLine(p, 10, y, LARG - 10, y);
        y += 4;
    }
    void Barra(Graphics g, ref int y, string rot, double pct, string valor, Color cor) {
        Txt(g, rot, fTxt, cTxt, 10, y, 70, false);
        int x0 = 82, w = LARG - 82 - 80, h = 10, yy = y + (fTxt.Height - h) / 2 + 1;
        using (var b = new SolidBrush(cTrilho)) g.FillRectangle(b, x0, yy, w, h);
        if (!double.IsNaN(pct) && pct > 0) using (var b = new SolidBrush(cor)) g.FillRectangle(b, x0, yy, (int)(w * Math.Min(100, pct) / 100), h);
        Txt(g, valor, fTxt, cTxt, LARG - 78, y, 68, true);
        y += fTxt.Height + 3;
    }
    void Linha(Graphics g, ref int y, string s, Color c) {
        Txt(g, s, fPeq, c, 22, y, LARG - 32, false);
        y += fPeq.Height + 1;
    }

    protected override void OnPaint(PaintEventArgs e) {
        var g = e.Graphics;
        g.Clear(cFundo);
        var d = Col.Atual;
        int y = 4;

        // faixa de cima: nome do PC + botao de recolher
        Txt(g, "Monitor  |  " + Environment.MachineName, fPeq, cDim, 10, y + 2, LARG - 50, false);
        btnRecolher = new Rectangle(LARG - 30, y, 22, 18);
        using (var b = new SolidBrush(Color.FromArgb(45, 45, 45))) g.FillRectangle(b, btnRecolher);
        using (var p = new Pen(cTxt, 2)) g.DrawLine(p, btnRecolher.X + 6, btnRecolher.Y + 12, btnRecolher.Right - 6, btnRecolher.Y + 12);
        y += 20;

        // CPU
        Titulo(g, ref y, "CPU", d.CpuNome);
        Barra(g, ref y, "Uso", d.CpuUso, N(d.CpuUso, "0") + "%", CorPct(d.CpuUso));
        if (d.Nucleos.Length > 0) {
            int x0 = 82, w = LARG - 82 - 80, n = d.Nucleos.Length, gap = n > 24 ? 1 : 2;
            int bw = Math.Max(1, (w - gap * (n - 1)) / n), h = 18;
            for (int i = 0; i < n; i++) {
                int x = x0 + i * (bw + gap);
                using (var b = new SolidBrush(cTrilho)) g.FillRectangle(b, x, y, bw, h);
                int hh = (int)Math.Round(h * Math.Min(100, d.Nucleos[i]) / 100);
                if (hh > 0) using (var b = new SolidBrush(CorPct(d.Nucleos[i]))) g.FillRectangle(b, x, y + h - hh, bw, hh);
            }
            Txt(g, "por nucleo", fPeq, cDim, 10, y + 2, 70, false);
            y += h + 4;
        }
        var partes = new List<string>();
        if (!double.IsNaN(d.CpuGHz)) partes.Add(d.CpuGHz.ToString("0.00") + " GHz");
        if (!double.IsNaN(d.CpuPot)) partes.Add(d.CpuPot.ToString("0") + " W");
        if (!double.IsNaN(d.CpuFan)) partes.Add("ventoinha " + d.CpuFan.ToString("0") + " rpm");
        Txt(g, "Temperatura", fTxt, cTxt, 10, y, 80, false);
        Txt(g, double.IsNaN(d.CpuTemp) ? "-" : d.CpuTemp.ToString("0") + " \u00b0C", fTit, CorTemp(d.CpuTemp, 75, 88), 92, y, 60, false);
        Txt(g, string.Join("  |  ", partes), fPeq, cDim, 150, y + 1, LARG - 160, true);
        y += fTxt.Height + 3;

        // RAM
        Titulo(g, ref y, "Memoria RAM", d.RamUsoGB.ToString("0.0") + " de " + d.RamTotGB.ToString("0.0") + " GB");
        Barra(g, ref y, "Uso", d.RamPct, d.RamPct.ToString("0") + "%", CorPct(d.RamPct));

        // GPU
        if (d.GpuNome != "") {
            Titulo(g, ref y, "Placa de video", d.GpuNome);
            Barra(g, ref y, "Uso", d.GpuUso, N(d.GpuUso, "0") + "%", CorPct(d.GpuUso));
            if (!double.IsNaN(d.VramUso) && !double.IsNaN(d.VramTot) && d.VramTot > 0) {
                double p = d.VramUso / d.VramTot * 100;
                Barra(g, ref y, "VRAM", p, (d.VramUso / 1024).ToString("0.0") + "/" + (d.VramTot / 1024).ToString("0") + " GB", CorPct(p));
            }
            var gp = new List<string>();
            if (!double.IsNaN(d.GpuPot)) gp.Add(d.GpuPot.ToString("0") + " W");
            if (!double.IsNaN(d.GpuDecod)) gp.Add("decodif. video " + d.GpuDecod.ToString("0") + "%");
            if (!double.IsNaN(d.GpuCod)) gp.Add("codif. video " + d.GpuCod.ToString("0") + "%");
            Txt(g, "Temperatura", fTxt, cTxt, 10, y, 80, false);
            Txt(g, double.IsNaN(d.GpuTemp) ? "-" : d.GpuTemp.ToString("0") + " \u00b0C", fTit, CorTemp(d.GpuTemp, 75, 85), 92, y, 60, false);
            Txt(g, string.Join("  |  ", gp), fPeq, cDim, 150, y + 1, LARG - 160, true);
            y += fTxt.Height + 3;
        }

        // discos
        Titulo(g, ref y, "Discos", null);
        foreach (var k in d.Discos) {
            string nome = (k.Letras != "" ? k.Letras + "  " : "") + (k.Modelo != "" ? k.Modelo : "Disco " + k.Indice);
            Txt(g, nome, fTxt, cTxt, 10, y, LARG - 90, false);
            if (!double.IsNaN(k.Temp)) Txt(g, k.Temp.ToString("0") + " \u00b0C", fTxt, CorTemp(k.Temp, 55, 65), LARG - 78, y, 68, true);
            y += fTxt.Height + 1;
            Barra(g, ref y, "  ativo", k.Ativo, k.Ativo.ToString("0") + "%", CorPct(k.Ativo));
            Linha(g, ref y, "ler " + Mb(k.LerMB) + " MB/s   |   gravar " + Mb(k.GravarMB) + " MB/s", cDim);
            if (k.Livre != "") Linha(g, ref y, k.Livre, cDim);
            y += 3;
        }

        // rede / ipconfig
        Titulo(g, ref y, "Rede (ipconfig)", null);
        Velocimetro(g, ref y);
        foreach (var r in d.Redes) {
            Txt(g, r.Desc, fTxt, cTxt, 10, y, LARG - 100, false);
            Txt(g, r.Velocidade, fPeq, cDim, LARG - 90, y + 1, 80, true);
            y += fTxt.Height + 1;
            Linha(g, ref y, "\u2193 " + Mb(r.RxMbps) + " Mb/s     \u2191 " + Mb(r.TxMbps) + " Mb/s", cTxt);
            Linha(g, ref y, "IPv4 " + r.Ipv4 + "     gateway " + (r.Gateway == "" ? "-" : r.Gateway), cDim);
            Linha(g, ref y, "DNS " + (r.Dns == "" ? "-" : r.Dns), cDim);
            if (r.Ipv6 != "") Linha(g, ref y, "IPv6 " + r.Ipv6, cDim);
            Linha(g, ref y, "MAC " + r.Mac + "     DHCP " + (r.Dhcp ? "sim" : "nao"), cDim);
            y += 3;
        }

        // processos
        Titulo(g, ref y, "Programas (CPU)", null);
        foreach (var p in d.Procs) {
            Txt(g, p.Nome, fTxt, cTxt, 10, y, LARG - 170, false);
            Txt(g, p.Cpu.ToString("0.0") + "%", fTxt, CorPct(p.Cpu), LARG - 160, y, 60, true);
            Txt(g, (p.MemMB >= 1024 ? (p.MemMB / 1024).ToString("0.0") + " GB" : p.MemMB.ToString("0") + " MB"), fPeq, cDim, LARG - 90, y + 1, 80, true);
            y += fTxt.Height + 1;
        }

        if (d.AvisoSensores != "") { y += 6; Txt(g, d.AvisoSensores, fPeq, cAmarelo, 10, y, LARG - 20, false); y += fPeq.Height; }
        y += 8;
        using (var p = new Pen(Color.FromArgb(60, 60, 60))) g.DrawRectangle(p, 0, 0, ClientSize.Width - 1, ClientSize.Height - 1);
        if (ClientSize.Height != y) ClientSize = new Size(LARG, y);
    }

    // ---------- velocimetro da internet ----------
    static readonly double[] MARCAS = { 0, 10, 50, 100, 250, 500, 1000 };
    static double Fracao(double v) {
        if (double.IsNaN(v) || v <= 0) return 0;
        for (int i = 0; i < MARCAS.Length - 1; i++)
            if (v < MARCAS[i + 1]) return (i + (v - MARCAS[i]) / (MARCAS[i + 1] - MARCAS[i])) / (MARCAS.Length - 1);
        return 1;
    }
    void Velocimetro(Graphics g, ref int y) {
        var v = Vel;
        bool aoVivo = v.Testando && (v.Fase == "download" || v.Fase == "upload") && !double.IsNaN(v.AoVivo);
        double valor = aoVivo ? v.AoVivo : v.Down;
        Color cDown = Color.FromArgb(0, 175, 230), cUp = Color.FromArgb(190, 110, 255);
        Color cor = aoVivo && v.Fase == "upload" ? cUp : cDown;
        int raio = 62, cx = 16 + raio, cy = y + raio + 6, esp = 9;
        const float INI = 150f, VARRE = 240f;
        var sm = g.SmoothingMode; g.SmoothingMode = SmoothingMode.AntiAlias;
        var ret = new Rectangle(cx - raio, cy - raio, raio * 2, raio * 2);
        using (var p = new Pen(cTrilho, esp)) g.DrawArc(p, ret, INI, VARRE);
        float f = (float)Fracao(valor);
        if (f > 0) using (var p = new Pen(cor, esp)) g.DrawArc(p, ret, INI, VARRE * f);
        // marcas
        for (int i = 0; i < MARCAS.Length; i++) {
            double a = (INI + VARRE * i / (MARCAS.Length - 1)) * Math.PI / 180;
            int rt = raio - esp - 9;
            string s = MARCAS[i] >= 1000 ? "1G" : MARCAS[i].ToString("0");
            var sz = TextRenderer.MeasureText(s, fPeq);
            TextRenderer.DrawText(g, s, fPeq, new Point((int)(cx + rt * Math.Cos(a) - sz.Width / 2), (int)(cy + rt * Math.Sin(a) - sz.Height / 2)), cDim);
        }
        // ponteiro
        double ang = (INI + VARRE * f) * Math.PI / 180;
        using (var p = new Pen(Color.White, 2.5f)) { p.EndCap = LineCap.Round; g.DrawLine(p, cx, cy, (float)(cx + (raio - 4) * Math.Cos(ang)), (float)(cy + (raio - 4) * Math.Sin(ang))); }
        using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, cx - 4, cy - 4, 8, 8);
        g.SmoothingMode = sm;
        string grande = double.IsNaN(valor) ? "-" : valor.ToString(valor >= 100 ? "0" : "0.0");
        using (var fg = new Font("Segoe UI", 13f, FontStyle.Bold)) {
            var sz = TextRenderer.MeasureText(grande, fg);
            TextRenderer.DrawText(g, grande, fg, new Point(cx - sz.Width / 2, cy + 14), cTxt);
        }
        Txt(g, "Mb/s", fPeq, cDim, cx - 30, cy + 38, 60, false);
        // textos a direita
        int x = cx + raio + 22, w = LARG - x - 10, yy = y + 6;
        Txt(g, "Download", fPeq, cDim, x, yy, w, false);
        Txt(g, N(v.Down, v.Down >= 100 ? "0" : "0.0") + " Mb/s", fTit, cDown, x + 70, yy - 1, w - 70, false); yy += fTit.Height + 2;
        Txt(g, "Upload", fPeq, cDim, x, yy, w, false);
        Txt(g, N(v.Up, v.Up >= 100 ? "0" : "0.0") + " Mb/s", fTit, cUp, x + 70, yy - 1, w - 70, false); yy += fTit.Height + 2;
        Txt(g, "Ping", fPeq, cDim, x, yy, w, false);
        Txt(g, N(v.Ping, "0") + " ms", fTit, cTxt, x + 70, yy - 1, w - 70, false); yy += fTit.Height + 6;
        string estado;
        if (v.Testando) estado = "testando " + v.Fase + "...";
        else if (v.Erro != "") estado = "falhou: " + v.Erro;
        else if (v.Quando == DateTime.MinValue) estado = "primeiro teste em instantes";
        else {
            int min = (int)(DateTime.Now - v.Quando).TotalMinutes;
            estado = "medido as " + v.Quando.ToString("HH:mm") + (min >= 1 ? " (ha " + (min >= 60 ? (min / 60) + " h" : min + " min") + ")" : "");
        }
        Txt(g, estado, fPeq, v.Erro != "" && !v.Testando ? cAmarelo : cDim, x, yy, w, false); yy += fPeq.Height + 5;
        // botao "Medir agora"
        btnMedir = new Rectangle(x, yy, 104, 22);
        var sm2 = g.SmoothingMode; g.SmoothingMode = SmoothingMode.AntiAlias;
        using (var gp = Arred(btnMedir, 5))
        using (var b = new SolidBrush(v.Testando ? Color.FromArgb(45, 45, 45) : Color.FromArgb(0, 120, 170))) g.FillPath(b, gp);
        g.SmoothingMode = sm2;
        TextRenderer.DrawText(g, v.Testando ? "medindo..." : "Medir agora", fTxt, btnMedir, v.Testando ? cDim : Color.White,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
        y = cy + raio - 4;
    }

    // ---------- icone: temperatura da CPU ----------
    void AtualizarBandeja() {
        var d = Col.Atual;
        bool temTemp = !double.IsNaN(d.CpuTemp);
        int valor = (int)Math.Round(temTemp ? d.CpuTemp : Math.Min(99, d.CpuUso));
        Color fundo = !temTemp ? Color.FromArgb(70, 70, 70) : d.CpuTemp >= 88 ? Color.FromArgb(200, 30, 30) : d.CpuTemp >= 75 ? Color.FromArgb(205, 135, 0) : Color.FromArgb(30, 135, 60);

        string dica = "CPU " + (temTemp ? d.CpuTemp.ToString("0") + "\u00b0C " : "") + d.CpuUso.ToString("0") + "%";
        if (d.GpuNome != "") dica += " | GPU " + (double.IsNaN(d.GpuTemp) ? "" : d.GpuTemp.ToString("0") + "\u00b0C ") + N(d.GpuUso, "0") + "%";
        dica += " | RAM " + d.RamPct.ToString("0") + "%";
        if (dica.Length > 63) dica = dica.Substring(0, 63);
        try { if (tray.Text != dica) tray.Text = dica; } catch { }

        int s = Math.Max(16, System.Windows.Forms.SystemInformation.SmallIconSize.Width);
        string chave = valor + "|" + fundo.ToArgb() + "|" + s + "|" + temTemp;
        if (chave == chaveIcone) return;
        chaveIcone = chave;
        using (var bmp = DesenharIcone(s, valor, fundo, temTemp)) {
            IntPtr h = bmp.GetHicon();
            tray.Icon = Icon.FromHandle(h);
            if (hIcone != IntPtr.Zero) DestroyIcon(hIcone);
            hIcone = h;
        }
    }
    // fonte estreita para caber "46" + bolinha em 16 px (Bahnschrift vem no Windows 10/11)
    static FontFamily familiaIcone;
    static FontFamily FamiliaIcone() {
        if (familiaIcone != null) return familiaIcone;
        var nomes = new InstalledFontCollection().Families.Select(x => x.Name).ToList();
        foreach (var n in new[] { "Bahnschrift SemiBold Condensed", "Bahnschrift SemiBold SemiConden", "Bahnschrift SemiBold", "Segoe UI" })
            if (nomes.Contains(n)) { familiaIcone = new FontFamily(n); return familiaIcone; }
        familiaIcone = FontFamily.GenericSansSerif; return familiaIcone;
    }

    // numero desenhado pelo contorno real dos pixels (sem a folga imprecisa da fonte),
    // com 1 px livre entre os numeros e a bolinha de grau
    public static Bitmap DesenharIcone(int s, int valor, Color fundo, bool temTemp) {
        var bmp = new Bitmap(s, s);
        using (var g = Graphics.FromImage(bmp)) {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Color.Transparent);
            using (var b = new SolidBrush(fundo)) using (var gp = Arred(new Rectangle(0, 0, s - 1, s - 1), Math.Max(2, s / 5))) g.FillPath(b, gp);
            float bol = temTemp ? (s >= 22 ? 5f : s >= 18 ? 4f : 3f) : 0f;   // diametro da bolinha
            float esp = s >= 22 ? 1.5f : 1f;                                    // espessura do traco
            float mg = s >= 20 ? 1.5f : 0.75f;                                  // margem lateral
            float bolX = s - mg - bol - esp / 2;                                // bolinha encostada a direita
            float x0 = mg, x1 = temTemp ? bolX - esp / 2 - 1f : s - mg;         // faixa dos numeros
            float altMax = s * 0.70f;
            using (var path = new GraphicsPath()) {
                path.AddString(valor.ToString(), FamiliaIcone(), (int)FontStyle.Regular, s, new PointF(0, 0), StringFormat.GenericTypographic);
                var bd = path.GetBounds();
                float esc = Math.Min((x1 - x0) / bd.Width, altMax / bd.Height);
                float w = bd.Width * esc, h = bd.Height * esc;
                float dx = x0 + ((x1 - x0) - w) / 2, dy = (s - h) / 2 + (temTemp ? 0.5f : 0);
                using (var m = new Matrix()) {
                    m.Translate(dx, dy);
                    m.Scale(esc, esc);
                    m.Translate(-bd.X, -bd.Y);
                    path.Transform(m);
                }
                g.FillPath(Brushes.White, path);
                if (temTemp) using (var p = new Pen(Color.White, esp)) g.DrawEllipse(p, bolX, dy - 0.5f, bol, bol);
            }
        }
        return bmp;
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
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_Monitor')
try { $temMutex = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $temMutex = $true }
if (-not $temMutex) { exit }

[System.Windows.Forms.Application]::EnableVisualStyles()
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Information   # trocado pela temperatura no primeiro segundo
$tray.Text = 'Monitor'
$mon = New-Object OlgaMonForm($tray)

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miMostrar = $menu.Items.Add('Mostrar detalhes')
$miTopo = $menu.Items.Add('Sempre na frente')
$miIp = $menu.Items.Add('Copiar dados de rede (ipconfig)')
$miVel = $menu.Items.Add('Testar velocidade da internet agora')
$miTask = $menu.Items.Add('Abrir Gerenciador de Tarefas')
$miVel.add_Click({ $mon.Vel.TestarAgora(); if (-not $mon.Visible) { $mon.Alternar() } })
$miMostrar.add_Click({ $mon.Alternar() })
$miTopo.add_Click({ $mon.SempreNaFrente(-not $mon.TopMost) })
$miIp.add_Click({ [System.Windows.Forms.Clipboard]::SetText($mon.TextoIpconfig()); [OlgaBarCliente]::Aviso($tray, 1500, 'Monitor', 'Dados de rede copiados.', 'Info') })
$miTask.add_Click({ Start-Process taskmgr.exe })
$menu.add_Opening({ $miMostrar.Checked = $mon.Visible; $miTopo.Checked = $mon.TopMost; $miVel.Enabled = -not $mon.Vel.Testando })
$tray.ContextMenuStrip = $menu
$mon.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $mon.Alternar() }
})

$tray.Visible = $true
if ($mon.EstavaVisivel()) { $mon.Alternar() }

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'Monitor', 90) } catch { }

[System.Windows.Forms.Application]::Run()

$mon.Encerrar()
$tray.Visible = $false
$tray.Dispose()
$mutex.ReleaseMutex()
