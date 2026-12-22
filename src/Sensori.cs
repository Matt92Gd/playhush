using System;
using System.Collections.Generic;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;

namespace ModalitaGioco
{
    public class Lettura
    {
        public bool Scheda; public string Nome = "";
        public double Gpu, Gradi, Watt, Limite, VideoUsata, VideoTotale, Clock, Cpu, RamUsata, RamTotale;
    }

    // Letture leggere per la finestra: libreria NVIDIA e funzioni di Windows, senza avviare programmi.
    public class Sensori
    {
        [StructLayout(LayoutKind.Sequential)] struct Uso { public uint Gpu, Mem; }
        [StructLayout(LayoutKind.Sequential)] struct Memoria { public ulong Totale, Libera, Usata; }
        [StructLayout(LayoutKind.Sequential)] class Ram { public uint Lunghezza = 64, Carico; public ulong Totale, Libera, A, B, C, D, E; }
        const CallingConvention C = CallingConvention.Cdecl;
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlInit_v2();
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetHandleByIndex_v2(uint i, out IntPtr h);
        [DllImport("nvml.dll", CallingConvention = C, CharSet = CharSet.Ansi)] static extern int nvmlDeviceGetName(IntPtr h, StringBuilder n, uint l);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetUtilizationRates(IntPtr h, out Uso u);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetMemoryInfo(IntPtr h, out Memoria m);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetTemperature(IntPtr h, int tipo, out uint t);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetPowerUsage(IntPtr h, out uint mw);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetEnforcedPowerLimit(IntPtr h, out uint mw);
        [DllImport("nvml.dll", CallingConvention = C)] static extern int nvmlDeviceGetClockInfo(IntPtr h, int tipo, out uint mhz);
        [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
        [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx([In, Out] Ram r);

        IntPtr scheda; string nome = ""; long idle0, tot0;

        public Sensori()
        {
            try
            {
                if (nvmlInit_v2() == 0 && nvmlDeviceGetHandleByIndex_v2(0, out scheda) == 0)
                {
                    var n = new StringBuilder(96); nvmlDeviceGetName(scheda, n, 96); nome = n.ToString().Replace("NVIDIA ", "");
                }
            }
            catch (Exception) { scheda = IntPtr.Zero; }   // niente driver NVIDIA
        }

        public Lettura Leggi()
        {
            var l = new Lettura();
            if (scheda != IntPtr.Zero)
            {
                Uso u; Memoria m; uint t, w, lim, clk;
                l.Scheda = nvmlDeviceGetMemoryInfo(scheda, out m) == 0; l.Nome = nome;
                l.VideoUsata = m.Usata / 1073741824.0; l.VideoTotale = m.Totale / 1073741824.0;
                if (nvmlDeviceGetUtilizationRates(scheda, out u) == 0) l.Gpu = u.Gpu;
                if (nvmlDeviceGetTemperature(scheda, 0, out t) == 0) l.Gradi = t;
                if (nvmlDeviceGetPowerUsage(scheda, out w) == 0) l.Watt = w / 1000.0;
                if (nvmlDeviceGetEnforcedPowerLimit(scheda, out lim) == 0) l.Limite = lim / 1000.0;
                if (nvmlDeviceGetClockInfo(scheda, 0, out clk) == 0) l.Clock = clk;
            }
            long idle, kernel, user;
            if (GetSystemTimes(out idle, out kernel, out user))
            {
                long tot = kernel + user;
                if (tot0 != 0 && tot > tot0) l.Cpu = Math.Max(0, Math.Min(100, 100.0 * (1 - (double)(idle - idle0) / (tot - tot0))));
                idle0 = idle; tot0 = tot;
            }
            var r = new Ram(); if (GlobalMemoryStatusEx(r)) { l.RamTotale = r.Totale / 1073741824.0; l.RamUsata = (r.Totale - r.Libera) / 1073741824.0; }
            return l;
        }
    }

    public class UsoProgramma { public string Nome, Percorso; public double Cpu, RamMB; public int Processi; }

    // Elenco dei programmi dell'utente, letto da WMI: nessun processo viene aperto, nemmeno il gioco.
    public class Processi
    {
        Dictionary<string, double> prima = new Dictionary<string, double>(); DateTime ora0;

        public List<UsoProgramma> Leggi()
        {
            int sessione = System.Diagnostics.Process.GetCurrentProcess().SessionId;
            var tempi = new Dictionary<string, double>(); var gruppi = new Dictionary<string, UsoProgramma>(StringComparer.OrdinalIgnoreCase);
            var ora = DateTime.UtcNow; double sec = Math.Max(0.5, (ora - ora0).TotalSeconds);
            using (var q = new ManagementObjectSearcher("SELECT ProcessId,SessionId,Name,ExecutablePath,KernelModeTime,UserModeTime,WorkingSetSize FROM Win32_Process WHERE SessionId=" + sessione))
            using (var tutti = q.Get())
                foreach (ManagementObject p in tutti)
                    using (p)
                    {
                        string nome = Convert.ToString(p["Name"]), file = Convert.ToString(p["ExecutablePath"]);
                        if (nome.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) nome = nome.Substring(0, nome.Length - 4);
                        double t = (Convert.ToDouble(p["KernelModeTime"]) + Convert.ToDouble(p["UserModeTime"])) / 1e7;
                        string chiave = p["ProcessId"] + "|" + nome; tempi[chiave] = t;
                        UsoProgramma g; if (!gruppi.TryGetValue(nome, out g)) gruppi[nome] = g = new UsoProgramma { Nome = nome };
                        if (string.IsNullOrEmpty(g.Percorso)) g.Percorso = file;
                        g.Processi++; g.RamMB += Convert.ToDouble(p["WorkingSetSize"]) / 1048576;
                        double t0; if (prima.TryGetValue(chiave, out t0)) g.Cpu += Math.Max(0, 100 * (t - t0) / sec / Environment.ProcessorCount);
                    }
            prima = tempi; ora0 = ora;
            return new List<UsoProgramma>(gruppi.Values);
        }
    }
}
