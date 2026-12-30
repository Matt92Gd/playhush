using System;
using System.Runtime.InteropServices;
using System.Text;

namespace PlayHush
{
    public class StatoScheda
    {
        public string Nome = "", Codice = "", Bus = "";   // Codice come lo scrive nvidia-smi: 0x278310DE
        public double Watt, Limite, LimiteFabbrica, Gradi, UsataGB, TotaleGB, Uso, Clock;
        public bool Completa;   // falso se manca un valore che serve al motore, per esempio la potenza sui portatili
    }

    // La scheda NVIDIA letta dalla libreria del driver, senza avviare programmi. La usano sia la finestra sia il motore, così i numeri coincidono.
    public static class Schede
    {
        [StructLayout(LayoutKind.Sequential)] struct Percento { public uint Gpu, Mem; }
        [StructLayout(LayoutKind.Sequential)] struct Memoria1 { public ulong Totale, Libera, Usata; }
        [StructLayout(LayoutKind.Sequential)] struct Memoria2 { public uint Versione; public ulong Totale, Riservata, Libera, Usata; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)] struct Pci
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 16)] public string BusVecchio; public uint Dominio, Bus, Posto, Codice, Marca;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string BusId;
        }
        const string Dll = "nvml.dll"; const CallingConvention C = CallingConvention.Cdecl;
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlInit_v2();
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlShutdown();
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetCount_v2(out uint n);
        [DllImport(Dll, CallingConvention = C, EntryPoint = "nvmlDeviceGetHandleByIndex_v2")] static extern int Apri(uint i, out IntPtr h);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetDisplayActive(IntPtr h, out int si);
        [DllImport(Dll, CallingConvention = C, CharSet = CharSet.Ansi)] static extern int nvmlDeviceGetName(IntPtr h, StringBuilder n, uint l);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetPciInfo_v3(IntPtr h, out Pci p);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetUtilizationRates(IntPtr h, out Percento u);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetMemoryInfo(IntPtr h, out Memoria1 m);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetMemoryInfo_v2(IntPtr h, ref Memoria2 m);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetTemperature(IntPtr h, int tipo, out uint t);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetPowerUsage(IntPtr h, out uint mw);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetPowerManagementLimit(IntPtr h, out uint mw);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetPowerManagementDefaultLimit(IntPtr h, out uint mw);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetEnforcedPowerLimit(IntPtr h, out uint mw);
        [DllImport(Dll, CallingConvention = C)] static extern int nvmlDeviceGetClockInfo(IntPtr h, int tipo, out uint mhz);

        // ---------- Parti che si possono provare senza una scheda ----------

        // Quella che gestisce lo schermo; a pari merito quella con più memoria, poi la prima. -1 = nessuna
        public static int Scegli(bool[] schermo, double[] memoria)
        {
            int m = -1;
            for (int i = 0; i < memoria.Length; i++)
                if (m < 0 || (schermo[i] && !schermo[m]) || (schermo[i] == schermo[m] && memoria[i] > memoria[m])) m = i;
            return m;
        }
        public delegate int LettoreMemoria(IntPtr h, out ulong totale, out ulong usata);
        // La v2 tiene a parte la memoria riservata al driver, come nvidia-smi. I driver vecchi hanno solo la v1.
        public static bool Memoria(IntPtr h, LettoreMemoria v2, LettoreMemoria v1, ref bool senzaV2, out ulong totale, out ulong usata)
        {
            if (!senzaV2) try { if (v2(h, out totale, out usata) == 0) return true; } catch (EntryPointNotFoundException) { senzaV2 = true; }
            return v1(h, out totale, out usata) == 0;
        }

        // ---------- Lettura vera ----------

        static int V2(IntPtr h, out ulong totale, out ulong usata)
        {
            var m = new Memoria2 { Versione = (uint)(Marshal.SizeOf(typeof(Memoria2)) | (2 << 24)) }; int e = nvmlDeviceGetMemoryInfo_v2(h, ref m); totale = m.Totale; usata = m.Usata; return e;
        }
        static int V1(IntPtr h, out ulong totale, out ulong usata) { Memoria1 m; int e = nvmlDeviceGetMemoryInfo(h, out m); totale = m.Totale; usata = m.Usata; return e; }

        static readonly object uno = new object();   // finestra e motore leggono da due thread diversi
        static IntPtr scheda; static string nome = "", codice = "", bus = ""; static bool senzaV2, aperta; static DateTime riprova;

        static void Cerca()
        {
            uint n; if (nvmlInit_v2() != 0) return; aperta = true;
            if (nvmlDeviceGetCount_v2(out n) != 0 || n == 0) return;
            var h = new IntPtr[n]; var schermo = new bool[n]; var memoria = new double[n];
            for (uint i = 0; i < n; i++)
            {
                int si; ulong tot, usata; if (Apri(i, out h[i]) != 0) { h[i] = IntPtr.Zero; memoria[i] = -1; continue; }
                schermo[i] = nvmlDeviceGetDisplayActive(h[i], out si) == 0 && si == 1;
                memoria[i] = Memoria(h[i], V2, V1, ref senzaV2, out tot, out usata) ? tot : 0;
            }
            IntPtr s = h[Scegli(schermo, memoria)]; if (s == IntPtr.Zero) return;
            var t = new StringBuilder(96); nome = nvmlDeviceGetName(s, t, 96) == 0 ? t.ToString() : ""; codice = bus = "";
            try { Pci p; if (nvmlDeviceGetPciInfo_v3(s, out p) == 0) { codice = "0x" + p.Codice.ToString("X8"); bus = p.BusId; } } catch (EntryPointNotFoundException) { }
            scheda = s;
        }

        // null = niente scheda NVIDIA, o il driver non risponde. In quel caso si riprova da capo, ma non più di una volta ogni 30 secondi
        public static StatoScheda Leggi()
        {
            lock (uno)
                try
                {
                    if (scheda == IntPtr.Zero) { if (DateTime.UtcNow < riprova) return null; riprova = DateTime.UtcNow.AddSeconds(30); if (aperta) { aperta = false; nvmlShutdown(); } Cerca(); }
                    if (scheda == IntPtr.Zero) return null;
                    ulong tot, usata; if (!Memoria(scheda, V2, V1, ref senzaV2, out tot, out usata)) { scheda = IntPtr.Zero; return null; }   // driver aggiornato o ripartito
                    var s = new StatoScheda { Nome = nome, Codice = codice, Bus = bus, TotaleGB = tot / 1073741824.0, UsataGB = usata / 1073741824.0 };
                    Percento u; uint t, w, lim, fab, clk;
                    bool a = nvmlDeviceGetUtilizationRates(scheda, out u) == 0, b = nvmlDeviceGetTemperature(scheda, 0, out t) == 0, c = nvmlDeviceGetPowerUsage(scheda, out w) == 0,
                        d = nvmlDeviceGetPowerManagementLimit(scheda, out lim) == 0, e = nvmlDeviceGetPowerManagementDefaultLimit(scheda, out fab) == 0;
                    if (a) s.Uso = u.Gpu; if (b) s.Gradi = t; if (c) s.Watt = w / 1000.0; if (e) s.LimiteFabbrica = fab / 1000.0;
                    if (d || nvmlDeviceGetEnforcedPowerLimit(scheda, out lim) == 0) s.Limite = lim / 1000.0;
                    if (nvmlDeviceGetClockInfo(scheda, 0, out clk) == 0) s.Clock = clk;
                    s.Completa = a && b && c && d && e; return s;
                }
                catch (DllNotFoundException) { riprova = DateTime.MaxValue; return null; }   // nessun driver NVIDIA
                catch (Exception) { scheda = IntPtr.Zero; return null; }
        }
    }

    // Pianificazione GPU con accelerazione hardware (HAGS), chiesta al driver. Nel registro la voce può mancare anche quando è accesa.
    public static class Hags
    {
        [StructLayout(LayoutKind.Sequential)] struct Voce { public uint Id, LuidBasso; public int LuidAlto; public uint Uscite; public int Presente; }
        [StructLayout(LayoutKind.Sequential)] struct Elenco { public uint Quante; public IntPtr Voci; }
        [StructLayout(LayoutKind.Sequential)] struct Domanda { public uint Id; public int Tipo; public IntPtr Dati; public uint Misura; }
        [DllImport("gdi32.dll")] static extern int D3DKMTEnumAdapters2(ref Elenco e);
        [DllImport("gdi32.dll")] static extern int D3DKMTQueryAdapterInfo(ref Domanda d);
        [DllImport("gdi32.dll")] static extern int D3DKMTCloseAdapter(ref uint id);

        // Bit 0 = la scheda la supporta, bit 1 = è accesa. Se non la supporta non c'è niente da dire
        public static int Stato(int valore) { return (valore & 1) == 0 ? -1 : (valore >> 1) & 1; }

        // 1 = accesa, 0 = spenta, -1 = non supportata o non si sa. «nome» è la scheda che interessa
        public static int Leggi(string nome)
        {
            if (string.IsNullOrEmpty(nome)) return -1;
            var e = new Elenco(); IntPtr dati = IntPtr.Zero; int passo = Marshal.SizeOf(typeof(Voce)), trovata = -1;
            try
            {
                if (D3DKMTEnumAdapters2(ref e) != 0 || e.Quante == 0) return -1;
                e.Voci = Marshal.AllocHGlobal(passo * (int)e.Quante); dati = Marshal.AllocHGlobal(4096);
                if (D3DKMTEnumAdapters2(ref e) != 0) return -1;
                for (int i = 0; i < e.Quante; i++)
                {
                    uint id = ((Voce)Marshal.PtrToStructure(IntPtr.Add(e.Voci, i * passo), typeof(Voce))).Id;
                    Marshal.Copy(new byte[4096], 0, dati, 4096); var d = new Domanda { Id = id, Tipo = 8, Dati = dati, Misura = 2080 };   // KMTQAITYPE_ADAPTERREGISTRYINFO: comincia con il nome
                    if (trovata < 0 && D3DKMTQueryAdapterInfo(ref d) == 0 && (Marshal.PtrToStringUni(dati) ?? "").IndexOf(nome, StringComparison.OrdinalIgnoreCase) >= 0)
                    {
                        Marshal.WriteInt32(dati, 0); d = new Domanda { Id = id, Tipo = 70, Dati = dati, Misura = 4 };   // KMTQAITYPE_WDDM_2_7_CAPS
                        if (D3DKMTQueryAdapterInfo(ref d) == 0) trovata = Stato(Marshal.ReadInt32(dati));
                    }
                    D3DKMTCloseAdapter(ref id);
                }
                return trovata;
            }
            catch (EntryPointNotFoundException) { return -1; }   // Windows vecchio
            finally { if (e.Voci != IntPtr.Zero) Marshal.FreeHGlobal(e.Voci); if (dati != IntPtr.Zero) Marshal.FreeHGlobal(dati); }
        }
    }
}
