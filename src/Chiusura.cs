using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace PlayHush
{
    // Chiudere un programma con le buone: prima come con la X, poi come fa Windows quando si spegne. Qui non esiste la chiusura forzata.
    public static class Chiusura
    {
        delegate bool PerFinestra(IntPtr finestra, IntPtr dato);
        [DllImport("user32.dll")] static extern bool EnumWindows(PerFinestra f, IntPtr dato);
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr finestra, out uint pid);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr finestra);
        [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr finestra, uint quale);
        [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr finestra);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr finestra, StringBuilder nome, int misura);
        [DllImport("user32.dll")] static extern bool PostMessage(IntPtr finestra, uint messaggio, IntPtr w, IntPtr l);
        [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr finestra, int voce, out int valore, int misura);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint diritti, bool eredita, int pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr h, out long avvio, out long fine, out long nucleo, out long utente);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetApplicationUserModelId(IntPtr h, ref int lunghezza, StringBuilder nome);
        [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Processo { public int Id; public long Avvio; }
        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint sessione, int zero, StringBuilder chiave);
        [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint sessione);
        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint sessione, uint nFile, string[] file, uint nProcessi, Processo[] processi, uint nServizi, string[] servizi);
        [DllImport("rstrtmgr.dll")] static extern int RmShutdown(uint sessione, uint modo, IntPtr avanzamento);

        static bool Vera(IntPtr f)
        {
            int nascosta; if (!IsWindowVisible(f) || GetWindow(f, 4) != IntPtr.Zero || GetWindowTextLength(f) == 0) return false;
            return DwmGetWindowAttribute(f, 14, out nascosta, 4) != 0 || nascosta == 0;
        }
        // La finestra di un terminale risulta del comando che ci gira dentro: chiuderla lo ucciderebbe a metà lavoro
        static bool Terminale(IntPtr f) { var t = new StringBuilder(64); GetClassName(f, t, 64); return t.ToString() == "ConsoleWindowClass" || t.ToString() == "PseudoConsoleWindow"; }
        static List<IntPtr> Di(int pid)
        {
            var r = new List<IntPtr>(); EnumWindows((f, d) => { uint p; GetWindowThreadProcessId(f, out p); if (p == pid && !Terminale(f)) r.Add(f); return true; }, IntPtr.Zero); return r;
        }
        // 0 = nessuna finestra, 1 = solo nascoste (vicino all'orologio), 2 = almeno una sullo schermo
        public static int Finestre(int pid) { var l = Di(pid); return l.Count == 0 ? 0 : l.Exists(Vera) ? 2 : 1; }
        public static void ConLaX(int pid) { foreach (var f in Di(pid)) if (Vera(f)) PostMessage(f, 0x0112, new IntPtr(0xF060), IntPtr.Zero); }   // proprio il clic sulla X

        // Chiede di uscire come alla chiusura di Windows (Restart Manager). Modo 0: chi rifiuta resta aperto. Torna 0 se è uscito.
        public static int ComeAlloSpegnimento(int pid)
        {
            var p = new Processo { Id = pid }; long a, b, c; var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return -1;
            try { if (!GetProcessTimes(h, out p.Avvio, out a, out b, out c)) return -1; } finally { CloseHandle(h); }
            uint s; int e = RmStartSession(out s, 0, new StringBuilder(64)); if (e != 0) return e;
            try { e = RmRegisterResources(s, 0, null, 1, new[] { p }, 0, null); return e != 0 ? e : RmShutdown(s, 0, IntPtr.Zero); } finally { RmEndSession(s); }
        }
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr finestra, int modo);
        [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h, int classe, IntPtr[] dati, int misura, out int letti);
        static readonly HashSet<int> famiglia = new HashSet<int>(); static readonly List<string> nascoste = new List<string>(); static readonly HashSet<IntPtr> viste = new HashSet<IntPtr>(); static readonly Dictionary<IntPtr, DateTime> nostre = new Dictionary<IntPtr, DateTime>(); static DateTime finoA; static bool attiva;
        static int Padre(int pid)
        {
            var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return 0;
            try { int n; var d = new IntPtr[6]; return NtQueryInformationProcess(h, 0, d, 6 * IntPtr.Size, out n) == 0 ? (int)d[5].ToInt64() : 0; } finally { CloseHandle(h); }
        }
        static bool DiFamiglia(int pid) { for (int i = 0; i < 8 && pid > 4; i++) { if (famiglia.Contains(pid)) return true; pid = Padre(pid); } return false; }

        static string Nome(int pid) { try { using (var p = System.Diagnostics.Process.GetProcessById(pid)) return p.ProcessName; } catch { return "sconosciuta"; } }
        static bool TerminaleWindows(IntPtr f) { var t = new StringBuilder(64); GetClassName(f, t, 64); return t.ToString() == "CASCADIA_HOSTING_WINDOW_CLASS"; }
        // Un programma che esce può lanciare comandi brevissimi: Windows apre per ognuno una finestra nera, che toglie il primo piano al gioco.
        // Per qualche secondo ogni nuovo Terminale si nasconde appena nasce: cercare prima chi l'ha aperto non funziona, quel comando è già finito.
        // Di solito sparisce da solo. Se dopo 15 secondi c'è ancora lo ha aperto qualcuno apposta: gli si ridà, ridotto a icona.
        // Le finestre nere classiche dicono invece di chi sono: si nascondono solo quelle nate da chi stiamo chiudendo.
        delegate void Avviso(IntPtr gancio, uint evento, IntPtr f, int oggetto, int figlio, uint filo, uint ora);
        [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint da, uint a, IntPtr modulo, Avviso chi, uint pid, uint filo, uint modi);
        [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr gancio);
        [DllImport("user32.dll")] static extern bool IsWindow(IntPtr f);
        [StructLayout(LayoutKind.Sequential)] struct Messaggio { public IntPtr F; public uint M; public IntPtr W, L; public uint Ora; public int X, Y; public uint Altro; }
        [DllImport("user32.dll")] static extern bool PeekMessage(out Messaggio m, IntPtr f, uint da, uint a, uint togli);
        [DllImport("user32.dll")] static extern uint MsgWaitForMultipleObjects(uint n, IntPtr h, bool tutti, uint attesa, uint quali);
        static void Guarda(IntPtr f)
        {
            bool nuovo = TerminaleWindows(f); if (!(nuovo || Terminale(f)) || !IsWindowVisible(f)) return;
            lock (famiglia)
            {
                if (nostre.ContainsKey(f)) { ShowWindow(f, 0); return; }   // Terminale Windows si rimostra da solo quando ha finito di prepararsi
                if (viste.Contains(f)) return; viste.Add(f);
                if (nuovo) { ShowWindow(f, 0); nostre[f] = DateTime.UtcNow; nascoste.Add("Terminale Windows"); return; }
                uint p; GetWindowThreadProcessId(f, out p); if (!DiFamiglia((int)p)) return;
                ShowWindow(f, 0); nostre[f] = DateTime.MaxValue; nascoste.Add(Nome((int)p));
            }
        }
        static void Restituisci(bool tutte)
        {
            lock (famiglia) foreach (var f in new List<IntPtr>(nostre.Keys))
                if (!IsWindow(f)) nostre.Remove(f);
                else if (nostre[f] != DateTime.MaxValue && (tutte || (DateTime.UtcNow - nostre[f]).TotalSeconds > 15)) { nostre.Remove(f); ShowWindow(f, 7); nascoste.Add("?Terminale Windows"); }
        }
        public static void Sorveglia(int[] pid, int secondi)
        {
            lock (famiglia)
            {
                foreach (var p in pid) famiglia.Add(p); var fine = DateTime.UtcNow.AddSeconds(secondi); if (fine > finoA) finoA = fine; if (attiva) return; attiva = true;
                viste.Clear(); nostre.Clear(); EnumWindows((f, d) => { if (IsWindowVisible(f) && (Terminale(f) || TerminaleWindows(f))) viste.Add(f); return true; }, IntPtr.Zero);   // quelle già aperte non si toccano
            }
            var t = new Thread(() =>
            {
                Avviso chi = (g, e, f, o, i, n, q) => { if (o == 0 && f != IntPtr.Zero) Guarda(f); };
                var gancio = SetWinEventHook(0x8002, 0x8002, IntPtr.Zero, chi, 0, 0, 2);   // una finestra è appena comparsa
                try
                {
                    while (true)
                    {
                        lock (famiglia) { if (DateTime.UtcNow > finoA) { Restituisci(true); attiva = false; famiglia.Clear(); return; } }
                        Messaggio m; while (PeekMessage(out m, IntPtr.Zero, 0, 0, 1)) { }
                        EnumWindows((f, d) => { Guarda(f); return true; }, IntPtr.Zero); Restituisci(false);
                        MsgWaitForMultipleObjects(0, IntPtr.Zero, false, 10, 0x4FF);
                    }
                }
                finally { if (gancio != IntPtr.Zero) UnhookWinEvent(gancio); GC.KeepAlive(chi); }
            }) { IsBackground = true }; t.Start();
        }
        public static string[] Nascoste() { lock (famiglia) { var r = nascoste.ToArray(); nascoste.Clear(); return r; } }

        // Nome con cui si riapre un programma del Microsoft Store. Vuoto per gli altri.
        public static string NomeStore(int pid)
        {
            var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return "";
            try { int n = 512; var t = new StringBuilder(n); return GetApplicationUserModelId(h, ref n, t) == 0 ? t.ToString() : ""; } finally { CloseHandle(h); }
        }
    }
}
