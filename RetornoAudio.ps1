# RetornoAudio.ps1 - retorno de audio: ouve no fone/caixa do PC o que esta saindo pela saida padrao (HDMI)
# Para cabine sem retorno do processador (ex.: CP650): copia o som que o PC manda para o HDMI
# (captura de retorno do WASAPI, a mesma que gravadores usam) e toca em outra saida escolhida no menu
# (fone do notebook, caixinha USB...). Nada e instalado e as saidas do Windows nao mudam.
# 5.1/7.1 vira estereo (Mix) ou da para ouvir so um canal (C, L, R, Ls, Rs, LFE...) ou grupos.
# Atencao: e o som que SAI DO PC, nao o da sala (fader, EQ, amplificador e caixas do cinema ficam de fora).
# Se o player abrir o som em modo exclusivo, o Windows nao deixa copiar (o menu avisa).
# Clique esquerdo: liga/desliga. Clique direito: menu (o que ouvir, volume, saida do retorno).
# Icone: fone cinza = desligado, laranja = ligado (barrinha verde = nivel), vermelho = problema.
# Configuracao em HKCU\Software\OLGA\RetornoAudio. Arquivo em ASCII puro.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32;

[StructLayout(LayoutKind.Sequential)]
public struct RaPROPERTYKEY { public Guid fmtid; public int pid; }
[StructLayout(LayoutKind.Sequential)]
public struct RaPROPVARIANT { public short vt; public short r1, r2, r3; public IntPtr p; public int p2; }

[Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaPropertyStore {
    int GetCount(out int c);
    int GetAt(int i, out RaPROPERTYKEY k);
    int GetValue(ref RaPROPERTYKEY k, out RaPROPVARIANT v);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaDevice {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int access, out IRaPropertyStore ps);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetState(out int st);
}
[Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaColecao {
    int GetCount(out uint n);
    int Item(uint i, out IRaDevice d);
}
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaEnum {
    int EnumAudioEndpoints(int flow, int mask, out IRaColecao col);
    int GetDefaultAudioEndpoint(int flow, int role, out IRaDevice d);
    int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IRaDevice d);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
class RaEnumCo { }

[Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaCliente {
    int Initialize(int share, uint flags, long dur, long period, IntPtr fmt, IntPtr sessao);
    int GetBufferSize(out uint n);
    int GetStreamLatency(out long l);
    int GetCurrentPadding(out uint p);
    int IsFormatSupported(int share, IntPtr fmt, out IntPtr perto);
    int GetMixFormat(out IntPtr fmt);
    int GetDevicePeriod(out long d, out long m);
    int Start();
    int Stop();
    int Reset();
    int SetEventHandle(IntPtr h);
    int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaCaptura {
    int GetBuffer(out IntPtr data, out uint frames, out uint flags, out ulong pos, out ulong qpc);
    int ReleaseBuffer(uint n);
    int GetNextPacketSize(out uint n);
}
[Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaRender {
    int GetBuffer(uint n, out IntPtr data);
    int ReleaseBuffer(uint n, uint flags);
}

[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IRaVolume {
    int RegisterControlChangeNotify(); int UnregisterControlChangeNotify(); int GetChannelCount(out uint n);
    int SetMasterVolumeLevel(float db, ref Guid ctx);
    int SetMasterVolumeLevelScalar(float v, ref Guid ctx);
    int GetMasterVolumeLevel(out float db);
    int GetMasterVolumeLevelScalar(out float v);
    int SetChannelVolumeLevel(); int SetChannelVolumeLevelScalar(); int GetChannelVolumeLevel(); int GetChannelVolumeLevelScalar();
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool mudo, ref Guid ctx);
    int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mudo);
}

// lista de saidas (thread da interface)
public static class RaDisp {
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref RaPROPVARIANT v);
    internal static string NomeDo(IRaDevice d) {
        try {
            IRaPropertyStore ps; d.OpenPropertyStore(0, out ps);
            RaPROPERTYKEY k = new RaPROPERTYKEY();
            k.fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"); k.pid = 14;
            RaPROPVARIANT v; ps.GetValue(ref k, out v);
            string s = Marshal.PtrToStringUni(v.p);
            PropVariantClear(ref v);
            return s ?? "";
        } catch { return ""; }
    }
    // "id|nome" das saidas ativas
    public static string[] Listar() {
        List<string> r = new List<string>();
        try {
            IRaEnum en = (IRaEnum)(new RaEnumCo());
            IRaColecao col;
            if (en.EnumAudioEndpoints(0, 1, out col) != 0 || col == null) return r.ToArray();
            uint n; col.GetCount(out n);
            for (uint i = 0; i < n; i++) {
                IRaDevice d; if (col.Item(i, out d) != 0 || d == null) continue;
                string id; d.GetId(out id);
                r.Add(id + "|" + NomeDo(d));
            }
        } catch { }
        return r.ToArray();
    }
    public static string Padrao() {
        try {
            IRaEnum en = (IRaEnum)(new RaEnumCo());
            IRaDevice d; string id;
            if (en.GetDefaultAudioEndpoint(0, 0, out d) == 0 && d != null) { d.GetId(out id); return id; }
        } catch { }
        return "";
    }
}

public class RaMotor {
    [DllImport("ole32.dll")] static extern void CoTaskMemFree(IntPtr p);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    // canais (bits do dwChannelMask)
    const int FL = 0x1, FR = 0x2, FC = 0x4, LFE = 0x8, BL = 0x10, BR = 0x20, FLC = 0x40, FRC = 0x80, BC = 0x100, SL = 0x200, SR = 0x400;
    const string REG = @"Software\OLGA\RetornoAudio";

    // ---- publico (interface) ----
    public volatile bool Ligado;
    public volatile bool Parar;
    public volatile string Destino = "";    // id da saida do retorno escolhida no menu
    public volatile bool PreferirFone = true; // havendo uma saida de fone (fone/headphone/headset/2nd output), usa ela
    public volatile string Modo = "mix";    // mix | frente | surround | c<bit>
    public volatile float Volume = 0.7f;
    public volatile string Status = "desligado";
    public volatile bool Erro;
    public string OrigemNome = "", DestinoNome = "";
    public volatile string AjusteVolume = "";   // aviso: o retorno mexeu no volume/mudo da saida dele
    public int[] CanaisBits = new int[0];
    public string[] CanaisNomes = new string[0];
    public volatile float Nivel;           // pico da saida (0..1)
    NotifyIcon tray;
    System.Windows.Forms.Timer tmr;
    IntPtr hIcone = IntPtr.Zero;
    string chaveIcone = null;

    // ---- audio (thread propria) ----
    IRaCliente capC, rndC; IRaCaptura cap; IRaRender rnd;
    string srcId = "", dstAberto = "", destinoVisto = null;
    int nCh, taxa, bits; bool flutuante; int alinh;
    uint rndFrames;
    float[] gL = new float[0], gR = new float[0];
    string modoAplicado = null;
    float[] anel; int anelIni, anelQtd;    // estereo intercalado, em quadros
    bool preBuffer = true;
    DateTime ultimoPadrao = DateTime.MinValue;
    float picoJanela;

    public RaMotor(NotifyIcon t) {
        tray = t;
        Carregar();
        tmr = new System.Windows.Forms.Timer();
        tmr.Interval = 120;
        tmr.Tick += delegate { AtualizarIcone(); };
        tmr.Start();
        Thread th = new Thread(Rodar);
        th.IsBackground = true;
        th.SetApartmentState(ApartmentState.MTA);
        th.Start();
    }

    // ---------- configuracao ----------
    void Carregar() {
        try {
            RegistryKey k = Registry.CurrentUser.OpenSubKey(REG);
            if (k != null) {
                Destino = (string)k.GetValue("Destino", "");
                Modo = (string)k.GetValue("Modo", "mix");
                float v; if (float.TryParse((string)k.GetValue("Volume", "70"), out v)) Volume = Math.Max(0, Math.Min(100, v)) / 100f;
                Ligado = (string)k.GetValue("Ligado", "0") == "1";
                PreferirFone = (string)k.GetValue("PreferirFone", "1") == "1";
                k.Close();
            }
        } catch { }
    }
    public void Salvar() {
        try {
            RegistryKey k = Registry.CurrentUser.CreateSubKey(REG);
            k.SetValue("Destino", Destino ?? "");
            k.SetValue("Modo", Modo ?? "mix");
            k.SetValue("Volume", ((int)Math.Round(Volume * 100)).ToString());
            k.SetValue("Ligado", Ligado ? "1" : "0");
            k.SetValue("PreferirFone", PreferirFone ? "1" : "0");
            k.Close();
        } catch { }
    }
    public void Alternar() { Ligado = !Ligado; Salvar(); AtualizarIcone(); }
    public void DefinirModo(string m) { Modo = m; Salvar(); }
    public void DefinirVolume(int pct) { Volume = pct / 100f; Salvar(); }
    public void DefinirDestino(string id) { Destino = id; Salvar(); }
    public void DefinirPreferirFone(bool sim) { PreferirFone = sim; Salvar(); }

    // fone: o Realtek com "frente e tras em fluxos separados" cria a "Realtek HD Audio 2nd output" (entrada frontal)
    static bool EhFone(string nomeMinusculo) {
        return nomeMinusculo.Contains("fone") || nomeMinusculo.Contains("headphone") || nomeMinusculo.Contains("headset") || nomeMinusculo.Contains("2nd output");
    }
    // saida que o retorno deve usar agora: o fone, se houver e a opcao estiver ligada; senao a escolhida no menu
    string AlvoAgora(string padrao) {
        if (PreferirFone) {
            foreach (string s in RaDisp.Listar()) {
                int i = s.IndexOf('|'); string id = s.Substring(0, i);
                if (id != padrao && EhFone(s.Substring(i + 1).ToLower())) return id;
            }
        }
        return Destino ?? "";
    }
    public void Encerrar() { Parar = true; tmr.Stop(); Salvar(); if (hIcone != IntPtr.Zero) DestroyIcon(hIcone); }

    // escolhe sozinho uma saida para o retorno: fone/alto-falante do PC, nunca HDMI/monitor
    public void EscolherDestinoSeVazio() {
        if (!string.IsNullOrEmpty(Destino)) return;
        string padrao = RaDisp.Padrao();
        string melhor = "", reserva = "";
        foreach (string s in RaDisp.Listar()) {
            int i = s.IndexOf('|'); string id = s.Substring(0, i), nome = s.Substring(i + 1).ToLower();
            if (id == padrao) continue;
            if (nome.Contains("hdmi") || nome.Contains("display") || nome.Contains("nvidia") || nome.Contains("amd high") || nome.Contains("intel(r) display")) continue;
            if (EhFone(nome)) { melhor = id; break; }
            if (reserva == "") reserva = id;
        }
        string esc = melhor != "" ? melhor : reserva;
        if (esc != "") { Destino = esc; Salvar(); }
    }

    // ---------- motor ----------
    void SetStatus(string s, bool erro) { Status = s; Erro = erro; }

    void Fechar() {
        try { if (capC != null) capC.Stop(); } catch { }
        try { if (rndC != null) rndC.Stop(); } catch { }
        foreach (object o in new object[] { cap, rnd, capC, rndC })
            try { if (o != null) Marshal.ReleaseComObject(o); } catch { }
        cap = null; rnd = null; capC = null; rndC = null;
        srcId = ""; dstAberto = "";
        anelQtd = 0; anelIni = 0; preBuffer = true; Nivel = 0;
    }

    static int Hr(int hr) { return hr; }

    bool Abrir() {
        IRaEnum en = (IRaEnum)(new RaEnumCo());
        IRaDevice src, dst;
        if (en.GetDefaultAudioEndpoint(0, 0, out src) != 0 || src == null) { SetStatus("sem saida de audio padrao", true); return false; }
        string sid; src.GetId(out sid);
        OrigemNome = RaDisp.NomeDo(src);
        string alvo = AlvoAgora(sid);
        destinoVisto = Destino;
        if (string.IsNullOrEmpty(alvo)) { SetStatus("escolha a saida do retorno no menu", true); return false; }
        if (alvo == sid) { SetStatus("a saida do retorno e a mesma que vai para a sala: escolha outra", true); return false; }
        int st = 0;
        if (en.GetDevice(alvo, out dst) != 0 || dst == null || dst.GetState(out st) != 0 || st != 1) { SetStatus("a saida do retorno nao esta disponivel", true); return false; }
        DestinoNome = RaDisp.NomeDo(dst);
        AjusteVolume = AcordarSaida(dst);

        // captura de retorno da saida padrao, no formato do proprio Windows
        object o;
        Guid gCli = typeof(IRaCliente).GUID;
        if (src.Activate(ref gCli, 23, IntPtr.Zero, out o) != 0) { SetStatus("nao abriu a saida padrao", true); return false; }
        capC = (IRaCliente)o;
        IntPtr fmt;
        if (capC.GetMixFormat(out fmt) != 0) { Fechar(); SetStatus("formato da saida padrao ilegivel", true); return false; }
        int hr = capC.Initialize(0, 0x00020000, 1000000, 0, fmt, IntPtr.Zero);   // LOOPBACK, 100 ms
        LerFormato(fmt);
        CoTaskMemFree(fmt);
        if (hr != 0) {
            Fechar();
            if ((uint)hr == 0x8889000A) SetStatus("o player usa o som em modo exclusivo: nao da para copiar", true);
            else SetStatus("captura recusada (0x" + hr.ToString("X8") + ")", true);
            return false;
        }
        Guid gCap = typeof(IRaCaptura).GUID;
        if (capC.GetService(ref gCap, out o) != 0) { Fechar(); SetStatus("captura sem servico", true); return false; }
        cap = (IRaCaptura)o;

        // saida do retorno: estereo float na taxa da origem (o Windows converte se precisar)
        if (dst.Activate(ref gCli, 23, IntPtr.Zero, out o) != 0) { Fechar(); SetStatus("nao abriu a saida do retorno", true); return false; }
        rndC = (IRaCliente)o;
        IntPtr wf = Marshal.AllocCoTaskMem(18);
        try {
            Marshal.WriteInt16(wf, 0, 3);              // WAVE_FORMAT_IEEE_FLOAT
            Marshal.WriteInt16(wf, 2, 2);
            Marshal.WriteInt32(wf, 4, taxa);
            Marshal.WriteInt32(wf, 8, taxa * 8);
            Marshal.WriteInt16(wf, 12, 8);
            Marshal.WriteInt16(wf, 14, 32);
            Marshal.WriteInt16(wf, 16, 0);
            hr = rndC.Initialize(0, 0x80000000 | 0x08000000, 1000000, 0, wf, IntPtr.Zero);   // AUTOCONVERTPCM + SRC_DEFAULT_QUALITY
        } finally { Marshal.FreeCoTaskMem(wf); }
        if (hr != 0) {
            Fechar();
            if ((uint)hr == 0x8889000A) SetStatus("a saida do retorno esta em uso exclusivo", true);
            else SetStatus("saida do retorno recusou o formato (0x" + hr.ToString("X8") + ")", true);
            return false;
        }
        rndC.GetBufferSize(out rndFrames);
        Guid gRnd = typeof(IRaRender).GUID;
        if (rndC.GetService(ref gRnd, out o) != 0) { Fechar(); SetStatus("saida do retorno sem servico", true); return false; }
        rnd = (IRaRender)o;

        anel = new float[taxa * 2];   // 1 s estereo
        anelIni = 0; anelQtd = 0; preBuffer = true;
        modoAplicado = null;
        if (capC.Start() != 0 || rndC.Start() != 0) { Fechar(); SetStatus("nao iniciou", true); return false; }
        srcId = sid; dstAberto = alvo;
        SetStatus("ligado", false);
        return true;
    }

    // a saida do retorno nao e a padrao, entao ninguem mexe no volume dela: se estiver muda ou quase zero
    // (ex.: 0% esquecido), o retorno "funciona" sem som. Ao ligar, tira o mudo e sobe para 50%.
    static string AcordarSaida(IRaDevice d) {
        try {
            object o; Guid g = typeof(IRaVolume).GUID;
            if (d.Activate(ref g, 23, IntPtr.Zero, out o) != 0) return "";
            IRaVolume v = (IRaVolume)o;
            Guid ctx = Guid.Empty;
            float s; bool m;
            v.GetMasterVolumeLevelScalar(out s); v.GetMute(out m);
            string r = "";
            if (m) { v.SetMute(false, ref ctx); r = "tirei o mudo do Windows nesta saida"; }
            if (s < 0.05f) { v.SetMasterVolumeLevelScalar(0.5f, ref ctx); r = (r == "" ? "" : r + "; ") + "volume do Windows nesta saida estava em " + Math.Round(s * 100) + "%, subi para 50%"; }
            Marshal.ReleaseComObject(v);
            return r;
        } catch { return ""; }
    }

    void LerFormato(IntPtr f) {
        int tag = (ushort)Marshal.ReadInt16(f, 0);
        nCh = Marshal.ReadInt16(f, 2);
        taxa = Marshal.ReadInt32(f, 4);
        alinh = Marshal.ReadInt16(f, 12);
        bits = Marshal.ReadInt16(f, 14);
        int mascara = 0;
        flutuante = tag == 3;
        if (tag == 0xFFFE) {
            mascara = Marshal.ReadInt32(f, 20);
            byte[] g = new byte[16]; Marshal.Copy(f + 24, g, 0, 16);
            flutuante = new Guid(g) == new Guid("00000003-0000-0010-8000-00aa00389b71");
        }
        if (mascara == 0) mascara = nCh == 1 ? FC : nCh == 2 ? 0x3 : nCh == 4 ? 0x33 : nCh == 6 ? 0x3F : nCh == 8 ? 0x63F : 0;
        // um bit por canal, na ordem crescente
        int[] b = new int[nCh];
        int bit = 1, i = 0;
        while (i < nCh && bit != 0) { if ((mascara & bit) != 0) b[i++] = bit; bit <<= 1; }
        bool temLado = (mascara & (SL | SR)) != 0;
        string[] nm = new string[nCh];
        for (int c = 0; c < nCh; c++) nm[c] = NomeBit(b[c], temLado, c);
        CanaisBits = b; CanaisNomes = nm;
    }

    static string NomeBit(int b, bool temLado, int c) {
        switch (b) {
            case FL: return "L"; case FR: return "R"; case FC: return "C"; case LFE: return "LFE";
            case SL: return "Ls"; case SR: return "Rs";
            case BL: return temLado ? "Lrs" : "Ls"; case BR: return temLado ? "Rrs" : "Rs";
            case FLC: return "Lc"; case FRC: return "Rc"; case BC: return "Cs";
        }
        return "Canal " + (c + 1);
    }

    void MontarMatriz() {
        string m = Modo ?? "mix";
        gL = new float[nCh]; gR = new float[nCh];
        const float K = 0.7071f;
        for (int c = 0; c < nCh; c++) {
            int b = CanaisBits[c];
            bool esq = b == FL || b == FLC || b == BL || b == SL, dir = b == FR || b == FRC || b == BR || b == SR;
            bool surr = b == BL || b == BR || b == SL || b == SR || b == BC;
            if (m == "mix") {
                if (b == FL || b == FR) { gL[c] = esq ? 1 : 0; gR[c] = dir ? 1 : 0; }
                else if (b == FC) { gL[c] = K; gR[c] = K; }
                else if (b == LFE) { gL[c] = 0.5f; gR[c] = 0.5f; }
                else if (b == BC) { gL[c] = 0.5f; gR[c] = 0.5f; }
                else if (esq) { gL[c] = K; }
                else if (dir) { gR[c] = K; }
                else if (b == 0) { gL[c] = 0.5f; gR[c] = 0.5f; }
            } else if (m == "frente") {
                if (b == FL) gL[c] = 1; else if (b == FR) gR[c] = 1;
            } else if (m == "surround") {
                if (surr && esq) gL[c] = 1; else if (surr && dir) gR[c] = 1; else if (b == BC) { gL[c] = K; gR[c] = K; }
            } else if (m.StartsWith("c")) {
                int alvo; if (int.TryParse(m.Substring(1), out alvo) && b == alvo) { gL[c] = 1; gR[c] = 1; }
            }
        }
        modoAplicado = m;
    }

    void Rodar() {
        while (!Parar) {
            try {
                if (!Ligado) {
                    if (capC != null) Fechar();
                    SetStatus("desligado", false);
                    Thread.Sleep(150); continue;
                }
                if (capC == null) {
                    if (!Abrir()) { Thread.Sleep(1500); continue; }
                }
                // saida padrao trocou (AlternarAudio), fone apareceu/sumiu ou destino trocado no menu: reabre
                if ((DateTime.Now - ultimoPadrao).TotalMilliseconds > 1000) {
                    ultimoPadrao = DateTime.Now;
                    string pd = RaDisp.Padrao();
                    // fone plugado/desplugado (saida aparece/some) tambem reabre
                    if (pd != srcId || AlvoAgora(pd) != dstAberto) { Fechar(); continue; }
                }
                if (Destino != destinoVisto) { Fechar(); continue; }
                if (modoAplicado != Modo) MontarMatriz();
                if (!Ciclo()) { Fechar(); SetStatus("reconectando", true); Thread.Sleep(800); continue; }
                Thread.Sleep(4);
            } catch (Exception ex) {
                Fechar();
                SetStatus("falha: " + ex.Message, true);
                Thread.Sleep(1000);
            }
        }
        Fechar();
    }

    float[] tmpF = new float[0]; short[] tmpS = new short[0]; int[] tmpI = new int[0]; byte[] tmpB = new byte[0];

    bool Ciclo() {
        uint n;
        if (cap.GetNextPacketSize(out n) < 0) return false;
        while (n > 0) {
            IntPtr data; uint frames, flags; ulong a, b;
            if (cap.GetBuffer(out data, out frames, out flags, out a, out b) < 0) return false;
            Acrescentar(data, (int)frames, (flags & 2) != 0);
            cap.ReleaseBuffer(frames);
            if (cap.GetNextPacketSize(out n) < 0) return false;
        }

        uint pad;
        if (rndC.GetCurrentPadding(out pad) < 0) return false;
        int livre = (int)rndFrames - (int)pad;
        // relogios diferentes (HDMI x fone): se a fila cresce, corta para nao acumular atraso
        if (anelQtd > taxa * 12 / 100) { int tirar = anelQtd - taxa * 4 / 100; anelIni = (anelIni + tirar) % (anel.Length / 2); anelQtd -= tirar; }
        if (preBuffer) { if (anelQtd >= taxa * 3 / 100) preBuffer = false; else return true; }
        int k = Math.Min(livre, anelQtd);
        if (k > 0) {
            IntPtr p;
            if (rnd.GetBuffer((uint)k, out p) < 0) return false;
            int cap1 = anel.Length / 2;
            int prim = Math.Min(k, cap1 - anelIni);
            Marshal.Copy(anel, anelIni * 2, p, prim * 2);
            if (k > prim) Marshal.Copy(anel, 0, p + prim * 8, (k - prim) * 2);
            rnd.ReleaseBuffer((uint)k, 0);
            anelIni = (anelIni + k) % cap1; anelQtd -= k;
        }
        if (anelQtd == 0 && pad == 0) preBuffer = true;   // faltou som: junta um pouco antes de voltar
        return true;
    }

    void Acrescentar(IntPtr data, int frames, bool silencio) {
        if (frames <= 0) return;
        int amostras = frames * nCh;
        float[] s;
        if (silencio || data == IntPtr.Zero) {
            if (tmpF.Length < amostras) tmpF = new float[amostras];
            Array.Clear(tmpF, 0, amostras);
            s = tmpF;
        } else if (flutuante && bits == 32) {
            if (tmpF.Length < amostras) tmpF = new float[amostras];
            Marshal.Copy(data, tmpF, 0, amostras); s = tmpF;
        } else if (bits == 16) {
            if (tmpS.Length < amostras) tmpS = new short[amostras];
            if (tmpF.Length < amostras) tmpF = new float[amostras];
            Marshal.Copy(data, tmpS, 0, amostras);
            for (int i = 0; i < amostras; i++) tmpF[i] = tmpS[i] / 32768f;
            s = tmpF;
        } else if (bits == 32) {
            if (tmpI.Length < amostras) tmpI = new int[amostras];
            if (tmpF.Length < amostras) tmpF = new float[amostras];
            Marshal.Copy(data, tmpI, 0, amostras);
            for (int i = 0; i < amostras; i++) tmpF[i] = tmpI[i] / 2147483648f;
            s = tmpF;
        } else if (bits == 24) {
            int nb = frames * alinh;
            if (tmpB.Length < nb) tmpB = new byte[nb];
            if (tmpF.Length < amostras) tmpF = new float[amostras];
            Marshal.Copy(data, tmpB, 0, nb);
            for (int i = 0; i < amostras; i++) { int o = i * 3; tmpF[i] = ((tmpB[o] << 8 | tmpB[o + 1] << 16 | tmpB[o + 2] << 24) >> 8) / 8388608f; }
            s = tmpF;
        } else return;

        int cap1 = anel.Length / 2;
        float vol = Volume, pk = picoJanela;
        for (int f = 0; f < frames; f++) {
            float l = 0, r = 0; int bs = f * nCh;
            for (int c = 0; c < nCh; c++) { float x = s[bs + c]; l += x * gL[c]; r += x * gR[c]; }
            l *= vol; r *= vol;
            if (l > 1) l = 1; else if (l < -1) l = -1;
            if (r > 1) r = 1; else if (r < -1) r = -1;
            float al = l < 0 ? -l : l, ar = r < 0 ? -r : r;
            if (al > pk) pk = al; if (ar > pk) pk = ar;
            if (anelQtd >= cap1) { anelIni = (anelIni + 1) % cap1; anelQtd--; }   // cheio: perde o mais velho
            int pos = (anelIni + anelQtd) % cap1;
            anel[pos * 2] = l; anel[pos * 2 + 1] = r;
            anelQtd++;
        }
        picoJanela = pk;
    }

    // ---------- icone ----------
    public string Dica() {
        string t;
        if (!Ligado) t = "Retorno de audio: desligado";
        else if (Erro) t = "Retorno de audio: " + Status;
        else t = "Retorno: " + OrigemNome + " > " + DestinoNome;
        if (t.Length > 63) t = t.Substring(0, 60) + "...";
        return t;
    }

    void AtualizarIcone() {
        float pk = picoJanela; picoJanela = 0;
        Nivel = Math.Max(pk, Nivel * 0.6f);
        int s = SystemInformation.SmallIconSize.Width; if (s < 16) s = 16;
        int nivelPx = 0;
        if (Ligado && !Erro && Nivel > 0.0001f) {
            double db = 20 * Math.Log10(Nivel); double f = (db + 48) / 48; if (f < 0) f = 0; if (f > 1) f = 1;
            nivelPx = (int)Math.Round(f * (s - 4));
        }
        string chave = (Ligado ? "1" : "0") + (Erro ? "e" : "") + nivelPx + "/" + s;
        try { tray.Text = Dica(); } catch { }
        if (chave == chaveIcone) return;
        chaveIcone = chave;
        Color cor = !Ligado ? Color.FromArgb(150, 150, 150) : Erro ? Color.FromArgb(235, 45, 45) : Color.FromArgb(255, 140, 0);
        using (Bitmap bmp = new Bitmap(s, s)) {
            using (Graphics g = Graphics.FromImage(bmp)) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);
                float w = s - 4;   // area do fone (deixa 3 px a direita para o nivel)
                using (Pen p = new Pen(cor, Math.Max(2f, s / 9f)))
                    g.DrawArc(p, 1.5f, 2f, w - 2f, w - 1f, 180, 180);
                float cw = Math.Max(3f, s / 4.5f), ch = s * 0.42f, y = s - ch - 1;
                using (SolidBrush b = new SolidBrush(cor)) {
                    g.FillRectangle(b, 1f, y, cw, ch);
                    g.FillRectangle(b, w - cw, y, cw, ch);
                }
                if (nivelPx > 0) {
                    g.SmoothingMode = SmoothingMode.None;
                    using (SolidBrush b = new SolidBrush(Color.FromArgb(40, 200, 80))) g.FillRectangle(b, s - 3, s - 2 - nivelPx, 3, nivelPx);
                }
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
$mutex = New-Object System.Threading.Mutex($false, 'Local\OLGA_RetornoAudio')
if (-not $mutex.WaitOne(0)) { exit }

[System.Windows.Forms.Application]::EnableVisualStyles()
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Information   # trocado pelo fone no primeiro tick
$tray.Text = 'Retorno de audio'
$ra = New-Object RaMotor($tray)
$ra.EscolherDestinoSeVazio()

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miLigar = $menu.Items.Add('Ligar retorno de audio')
$miStatus = $menu.Items.Add('')
$miStatus.Enabled = $false
[void]$menu.Items.Add('-')
$miOuvir = New-Object System.Windows.Forms.ToolStripMenuItem('Ouvir')
$miVolume = New-Object System.Windows.Forms.ToolStripMenuItem('Volume do retorno')
$miSaida = New-Object System.Windows.Forms.ToolStripMenuItem('Saida do retorno')
$miFone = New-Object System.Windows.Forms.ToolStripMenuItem('Usar o fone sempre que houver um (entrada frontal etc.)')
[void]$menu.Items.Add($miOuvir)
[void]$menu.Items.Add($miVolume)
[void]$menu.Items.Add($miSaida)
[void]$menu.Items.Add($miFone)
[void]$menu.Items.Add('-')
$miSom = $menu.Items.Add('Configuracoes de som do Windows...')
$miSair = $menu.Items.Add('Sair')

# placeholders: sem item a seta do submenu nao aparece
[void]$miOuvir.DropDownItems.Add('-')
[void]$miSaida.DropDownItems.Add('-')
foreach ($v in 100, 70, 50, 35, 20, 10) {
    $it = New-Object System.Windows.Forms.ToolStripMenuItem("$v %")
    $it.Tag = $v
    $it.add_Click({ param($s, $e) $ra.DefinirVolume([int]$s.Tag) })
    [void]$miVolume.DropDownItems.Add($it)
}

function Add-ItemOuvir($texto, $modo) {
    $it = New-Object System.Windows.Forms.ToolStripMenuItem($texto)
    $it.Tag = $modo
    $it.Checked = ($ra.Modo -eq $modo)
    $it.add_Click({ param($s, $e) $ra.DefinirModo([string]$s.Tag) })
    [void]$miOuvir.DropDownItems.Add($it)
}

$menu.add_Opening({
    $miLigar.Checked = $ra.Ligado
    $miFone.Checked = $ra.PreferirFone
    $st = if (-not $ra.Ligado) { 'Desligado' } elseif ($ra.Erro) { "Problema: $($ra.Status)" } else { "$($ra.OrigemNome)  >  $($ra.DestinoNome)" }
    if ($st.Length -gt 80) { $st = $st.Substring(0, 77) + '...' }
    if ($ra.Ligado -and $ra.AjusteVolume) { $st += "`n($($ra.AjusteVolume))" }
    $miStatus.Text = $st

    # o que ouvir: grupos + cada canal da saida (nomes pelo formato real)
    $miOuvir.DropDownItems.Clear()
    Add-ItemOuvir 'Mix (todos os canais em estereo)' 'mix'
    Add-ItemOuvir 'Frente (L + R)' 'frente'
    Add-ItemOuvir 'Surrounds (esquerdos + direitos)' 'surround'
    $bits = $ra.CanaisBits; $nomes = $ra.CanaisNomes
    if ($bits.Count -gt 0) {
        [void]$miOuvir.DropDownItems.Add('-')
        for ($i = 0; $i -lt $bits.Count; $i++) { Add-ItemOuvir "So $($nomes[$i])" ("c$($bits[$i])") }
    } else {
        $x = $miOuvir.DropDownItems.Add('(canais aparecem com o retorno ligado)'); $x.Enabled = $false
    }

    $pct = [int][Math]::Round($ra.Volume * 100)
    foreach ($it in $miVolume.DropDownItems) { $it.Checked = ([int]$it.Tag -eq $pct) }

    # saidas: a padrao (que vai para a sala) nao pode ser o retorno
    $miSaida.DropDownItems.Clear()
    $padrao = [RaDisp]::Padrao()
    foreach ($s in [RaDisp]::Listar()) {
        $i = $s.IndexOf('|'); $id = $s.Substring(0, $i); $nome = $s.Substring($i + 1)
        $it = New-Object System.Windows.Forms.ToolStripMenuItem($(if ($id -eq $padrao) { "$nome  (saida padrao = sala)" } else { $nome }))
        $it.Tag = $id
        $it.Checked = ($id -eq $ra.Destino)
        $it.Enabled = ($id -ne $padrao)
        $it.add_Click({ param($snd, $e) $ra.DefinirDestino([string]$snd.Tag) })
        [void]$miSaida.DropDownItems.Add($it)
    }
})

$miLigar.add_Click({ $ra.Alternar() })
$miFone.add_Click({ $ra.DefinirPreferirFone(-not $ra.PreferirFone) })
$miSom.add_Click({ Start-Process 'ms-settings:sound' })
$miSair.add_Click({ $tray.Visible = $false; [System.Windows.Forms.Application]::Exit() })
$tray.ContextMenuStrip = $menu
$tray.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { $ra.Alternar() }
})

$tray.Visible = $true

# Barra OLGA (opcional): manda este icone para a barra do topo enquanto ela estiver aberta
try { . (Join-Path $PSScriptRoot 'BarraCliente.ps1'); [OlgaBarCliente]::Ligar($tray, 'RetornoAudio', 32) } catch { }

[System.Windows.Forms.Application]::Run()

$ra.Encerrar()
$tray.Visible = $false
$tray.Dispose()
$mutex.ReleaseMutex()
