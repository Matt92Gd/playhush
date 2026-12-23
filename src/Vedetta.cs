using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;

namespace PlayHush
{
    public class Processo { public int Id, Padre; public string Nome = ""; public double Secondi; public long Nascita; }   // Secondi di processore usati da quando è nato

    // «Questi programmi stanno pesando»: Prima è la fotografia da cui rifare il conto, Secondi il tempo passato da allora
    public class Avviso
    {
        public int Gioco; public string[] Nomi; public Hashtable Prima; public double Da;
        public double Secondi { get { return Vedetta.Adesso() - Da; } }
    }

    // Mentre si gioca guarda ogni 2 secondi chi usa il processore e avvisa il motore. Appena qualcuno si fa sospettare le letture diventano ogni secondo:
    // un disturbo cominciato a metà di una lettura altrimenti farebbe aspettare un giro in più. Non decide e non cambia niente:
    // chi frenare, e il ricordo su disco, restano solo al motore.
    // Legge l'elenco dei processi che Windows tiene già pronto: nessun processo viene aperto, neanche quello del gioco.
    public class Vedetta
    {
        [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cosa, IntPtr dati, int lunghi, out int servono);
        static int misura = 1 << 20;

        public static double Adesso() { return Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency; }   // non risente dei cambi di ora

        // ID -> Processo. Posizioni di SYSTEM_PROCESS_INFORMATION a 64 bit
        public static Hashtable Foto()
        {
            for (int giro = 0; ; giro++)
            {
                IntPtr p = Marshal.AllocHGlobal(misura);
                try
                {
                    int servono, e = NtQuerySystemInformation(5, p, misura, out servono);
                    if (e == unchecked((int)0xC0000004) && giro < 5) { misura = Math.Max(misura, servono) + (1 << 17); continue; }   // elenco più lungo dello spazio
                    if (e != 0) throw new InvalidOperationException("0x" + e.ToString("X8"));
                    var f = new Hashtable();
                    for (IntPtr x = p; ; )
                    {
                        int salto = Marshal.ReadInt32(x), lungo = (ushort)Marshal.ReadInt16(x, 0x38); IntPtr testo = Marshal.ReadIntPtr(x, 0x40);
                        string nome = lungo == 0 || testo == IntPtr.Zero ? "" : Marshal.PtrToStringUni(testo, lungo / 2);
                        if (nome.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) nome = nome.Substring(0, nome.Length - 4);
                        int id = (int)Marshal.ReadInt64(x, 0x50);
                        f[id] = new Processo { Id = id, Padre = (int)Marshal.ReadInt64(x, 0x58), Nome = nome, Nascita = Marshal.ReadInt64(x, 0x20), Secondi = (Marshal.ReadInt64(x, 0x28) + Marshal.ReadInt64(x, 0x30)) / 1e7 };
                        if (salto == 0) return f;
                        x = IntPtr.Add(x, salto);
                    }
                }
                finally { Marshal.FreeHGlobal(p); }
            }
        }

        class Lettura { public Hashtable Foto; public double Ora; }
        const double Ripeti = 10;   // lo stesso programma non si segnala più spesso di così
        readonly int gioco, thread, letture, io; readonly double cpuMinima, coreMinimi;
        readonly List<Lettura> storia = new List<Lettura>();
        readonly Dictionary<string, int> conta = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        readonly Dictionary<string, double> detti = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
        readonly ConcurrentDictionary<string, bool> ignorati = new ConcurrentDictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
        readonly ManualResetEvent ferma = new ManualResetEvent(false);

        public Vedetta(int gioco, int thread, double cpuMinima, double coreMinimi, int letture)
        {
            this.gioco = gioco; this.thread = thread; this.cpuMinima = cpuMinima; this.coreMinimi = coreMinimi; this.letture = Math.Max(1, letture);
            using (var p = Process.GetCurrentProcess()) io = p.Id;
        }
        // Lo dice il motore: programmi protetti o già frenati, per cui avvisare è inutile
        public void Ignora(string nome) { ignorati[nome] = true; }
        public void Riguarda(string nome) { bool x; ignorati.TryRemove(nome, out x); }

        public bool Sospetto { get; private set; }   // nell'ultima lettura c'era qualcuno che pesa e non è ancora stato segnalato

        // Una lettura. Restituisce un avviso, o null se non c'è niente da dire. Il consumo si somma per programma, come fa il motore
        public Avviso Guarda(Hashtable foto, double ora)
        {
            var prima = storia.Count == 0 ? null : storia[storia.Count - 1];
            storia.Add(new Lettura { Foto = foto, Ora = ora }); if (storia.Count > letture + 1) storia.RemoveAt(0);
            if (prima == null) return null;
            double secondi = Math.Max(0.5, ora - prima.Ora), totale = 0; var g = (Processo)foto[gioco];
            var somme = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
            foreach (Processo p in foto.Values)
            {
                if (p.Id == 0) continue;
                var q = (Processo)prima.Foto[p.Id]; double core = (p.Secondi - (q != null && q.Nascita == p.Nascita ? q.Secondi : 0)) / secondi;   // chi è appena nato parte da zero
                totale += core;
                if (core <= 0 || p.Id == gioco || p.Padre == gioco || p.Id == io || (g != null && g.Padre == p.Id) || ignorati.ContainsKey(p.Nome)) continue;
                double s; somme.TryGetValue(p.Nome, out s); somme[p.Nome] = s + core;
            }
            bool carico = 100 * totale / thread >= cpuMinima;
            var pesanti = new HashSet<string>(somme.Where(x => carico && x.Value >= coreMinimi).Select(x => x.Key), StringComparer.OrdinalIgnoreCase);
            foreach (var n in conta.Keys.Where(n => !pesanti.Contains(n)).ToList()) conta.Remove(n);
            Sospetto = somme.Any(x => { double d; return x.Value >= coreMinimi && (!detti.TryGetValue(x.Key, out d) || ora - d >= Ripeti); });
            var nomi = new List<string>();
            foreach (var n in pesanti)
            {
                int c; conta.TryGetValue(n, out c); conta[n] = ++c; double detto;
                if (c >= letture && (!detti.TryGetValue(n, out detto) || ora - detto >= Ripeti)) { nomi.Add(n); detti[n] = ora; }
            }
            if (nomi.Count == 0) return null;
            // Chi è nato dopo la prima fotografia ci entra con zero secondi: così il motore può contare anche lui
            var inizio = storia[storia.Count - 1 - letture]; var da = new Hashtable();
            foreach (Processo p in foto.Values)
            {
                var q = (Processo)inizio.Foto[p.Id];
                da[p.Id] = q != null && q.Nascita == p.Nascita ? q : new Processo { Id = p.Id, Padre = p.Padre, Nome = p.Nome, Nascita = p.Nascita };
            }
            return new Avviso { Gioco = gioco, Nomi = nomi.ToArray(), Prima = da, Da = inizio.Ora };
        }

        public void Avvia(int ogni, int sospetto, Action<Avviso> avvisa, Action<string> guasto)
        {
            new Thread(delegate()
            {
                try { do { var a = Guarda(Foto(), Adesso()); if (a != null) avvisa(a); } while (!ferma.WaitOne(Sospetto ? sospetto : ogni)); }
                catch (Exception e) { guasto(e.Message); }   // si ferma solo lei: il motore continua con il suo giro
                finally { ferma.Dispose(); }   // niente handle aperti tra una partita e l'altra
            }) { IsBackground = true, Name = "Vedetta" }.Start();
        }
        public void Ferma() { try { ferma.Set(); } catch (ObjectDisposedException) { } }   // si era già fermata da sola
    }
}
