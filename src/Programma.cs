using System;
using System.Collections.Generic;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows;

[assembly: AssemblyTitle("PlayHush")]
[assembly: AssemblyProduct("PlayHush")]
[assembly: AssemblyDescription("Puts your game first while you play, then puts everything back")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8", FrameworkDisplayName = ".NET Framework 4.8")]

namespace PlayHush
{
    public class Ordine { public string Azione { get; set; } public string Voce { get; set; } public object Valore { get; set; } }

    // Unico punto di contatto tra il motore (PowerShell) e la finestra. Il motore pubblica testi JSON, la finestra manda ordini.
    public class Ponte
    {
        readonly Queue<Ordine> ordini = new Queue<Ordine>();
        volatile string stato = "", config = "", partite = "", controlli = "";
        public string Stato { get { return stato; } set { stato = value; } }
        public string Config { get { return config; } set { config = value; } }
        public string Partite { get { return partite; } set { partite = value; } }
        public string Controlli { get { return controlli; } set { controlli = value; } }
        public event Action<string, string> Avviso;

        public void Notifica(string testo, string tipo) { var a = Avviso; if (a != null) a(testo, tipo); }
        public void Invia(string azione, string voce = null, object valore = null)
        {
            lock (ordini) { ordini.Enqueue(new Ordine { Azione = azione, Voce = voce, Valore = valore }); Monitor.Pulse(ordini); }
        }
        // Mentre si gioca: guarda ogni 2 secondi chi usa il processore e lo dice al motore con un ordine, come fa la finestra
        public Vedetta Osserva(int gioco, double cpuMinima, double coreMinimi, int letture)
        {
            var v = new Vedetta(gioco, Environment.ProcessorCount, cpuMinima, coreMinimi, letture);
            v.Avvia(2000, 1000, a => Invia("disturbo", null, a), t => Invia("vedetta", t)); return v;
        }
        // Il motore aspetta qui il prossimo giro: si sveglia prima solo se arriva un ordine
        public Ordine Attendi(int millisecondi)
        {
            lock (ordini) { if (ordini.Count == 0) Monitor.Wait(ordini, Math.Max(1, millisecondi)); return ordini.Count > 0 ? ordini.Dequeue() : null; }
        }
    }

    public class Opzioni { public string Dati, Prova = "", Foto, Lingua = ""; public bool Nascosto, Demo, Chiaro; public int Passo = 1; }

    public static class Programma
    {
        public const string NomeUnico = "PlayHush";   // una copia sola alla volta

        public static string Risorsa(string nome)
        {
            using (var r = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))) return r.ReadToEnd();
        }

        static Finestra finestra;
        // Cambio di lingua: la finestra si ridisegna da capo, il motore continua a lavorare
        public static void Ridisegna(Ponte ponte, Opzioni o)
        {
            var vecchia = finestra; finestra = new Finestra(ponte, o); finestra.Continua(vecchia); vecchia.Chiudi();
        }
        static string LinguaScelta(string dati)
        {
            try { object l; var c = new System.Web.Script.Serialization.JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(Path.Combine(dati, "config.json"))); return c != null && c.TryGetValue("lingua", out l) ? Convert.ToString(l) : ""; }
            catch (Exception) { return ""; }   // manca o è da correggere: ci pensa il motore a dirlo
        }
        // Chiede alla copia aperta di rimettere tutto a posto e chiudersi. Vero quando non ce n'è più nessuna
        static bool FaiUscire(Mutex unico, string nome = NomeUnico)
        {
            using (var esci = new EventWaitHandle(false, EventResetMode.AutoReset, nome + "Esci"))
                try { if (unico.WaitOne(0)) return true; esci.Set(); return unico.WaitOne(90000); } catch (AbandonedMutexException) { return true; }
        }
        static bool Chiedi(string testo, MessageBoxResult base_) { return MessageBox.Show(Lingua.T(testo), "PlayHush", MessageBoxButton.YesNo, MessageBoxImage.Question, base_) == MessageBoxResult.Yes; }
        static void Dillo(string testo) { MessageBox.Show(Lingua.T(testo), "PlayHush", MessageBoxButton.OK, MessageBoxImage.Information); }

        static int Disinstalla(Opzioni o, bool zitto, bool tutto)
        {
            if (!zitto)
            {
                string nv = File.Exists(Path.Combine(o.Dati, "nvidia-prima.json")) ? "\n\nLe impostazioni NVIDIA applicate da qui restano come sono. Se vuoi quelle di prima, rispondi No e premi «Torna a prima» in Controllo PC." : "";
                if (!Chiedi("Tolgo PlayHush da questo PC?" + nv, MessageBoxResult.No)) return 1;
                tutto = Chiedi("Cancello anche le impostazioni e la cronologia delle partite?", MessageBoxResult.No);
            }
            using (var unico = new Mutex(false, NomeUnico + (Installazione.Base == "" ? "" : "Prova")))
            {
                if (Installazione.Base == "" && !FaiUscire(unico)) { if (!zitto) Dillo("PlayHush è ancora aperto. Chiudilo dall'icona vicino all'orologio e riprova."); return 2; }
                Installazione.Togli(o.Dati, tutto);
            }
            if (!zitto) Dillo("PlayHush è stato tolto."); return 0;
        }
        // Il nome con cui una copia si fa riconoscere dalle altre. Nelle prove ogni cartella ha il suo: la copia vera non si tocca mai
        static string Nome(Opzioni o)
        {
            if (Installazione.Base == "") return o.Prova != "" ? NomeUnico + "Prova" : NomeUnico;
            uint h = 2166136261; foreach (char c in Installazione.Base.ToLowerInvariant()) h = unchecked((h ^ c) * 16777619);
            return NomeUnico + "Base" + h.ToString("x8");
        }
        // Installazione senza domande, per winget e simili. Se PlayHush è aperto gli si chiede di rimettere tutto a posto e chiudersi,
        // e poi riparte nascosto con la versione nuova. In partita non lo si disturba: la versione nuova parte al prossimo avvio.
        static int InstallaZitto(Opzioni o)
        {
            string nome = Nome(o); bool mio = false, eraAperto = false;
            using (var unico = new Mutex(false, nome))
            {
                try
                {
                    try { mio = unico.WaitOne(0); } catch (AbandonedMutexException) { mio = true; }
                    eraAperto = !mio;
                    if (eraAperto && !File.Exists(Path.Combine(o.Dati, "in-gioco.flag"))) mio = FaiUscire(unico, nome);
                    Installazione.Installa(o.Dati);
                }
                catch (IOException) { return 32; }                   // file occupato: come l'errore di Windows per «in uso»
                catch (UnauthorizedAccessException) { return 5; }
                finally { if (mio) unico.ReleaseMutex(); }
            }
            // Nelle prove riparte solo col finto gioco: un motore vero non deve mai nascere da una prova
            if (eraAperto && mio && (Installazione.Base == "" || o.Prova != ""))
                System.Diagnostics.Process.Start(Installazione.Eseguibile, "--nascosto" + Installazione.ArgomentiDati(o.Dati) + (Installazione.Base == "" ? "" : " --base \"" + Installazione.Base + "\" --dati \"" + o.Dati + "\" --prova " + o.Prova));
            return 0;
        }
        // Un file scaricato, aperto quando il programma è già installato: si aggiorna quello, o si apre quello. Vero = questa copia ha finito
        static bool PassaAllInstallato(Opzioni o)
        {
            if (!Installazione.Presente || Installazione.Qui) return false;
            if (Installazione.Installata < Installazione.Mia)
            {
                if (!Chiedi("Aggiorno PlayHush alla versione " + Installazione.Mia.ToString(3) + "?", MessageBoxResult.Yes)) { System.Diagnostics.Process.Start(Installazione.Eseguibile); return true; }
                if (File.Exists(Path.Combine(o.Dati, "in-gioco.flag"))) { Dillo("Stai giocando. Chiudi il gioco, aspetta un minuto e riprova."); return true; }
                using (var unico = new Mutex(false, NomeUnico))
                {
                    if (!FaiUscire(unico)) { Dillo("PlayHush è ancora aperto. Chiudilo dall'icona vicino all'orologio e riprova."); return true; }
                    try { Installazione.Installa(o.Dati); } finally { unico.ReleaseMutex(); }
                }
            }
            System.Diagnostics.Process.Start(Installazione.Eseguibile); return true;
        }

        [STAThread]
        public static int Main(string[] arg)
        {
            var o = new Opzioni(); string dati = null; int dopo = 0; bool installa = false, togli = false, zitto = false, tutto = false;
            for (int i = 0; i < arg.Length; i++)
            {
                string valore = i + 1 < arg.Length ? arg[i + 1] : null;
                switch (arg[i].ToLowerInvariant())
                {
                    case "--dati": if (valore != null) { dati = Path.GetFullPath(valore); i++; } break;
                    case "--permesso-fps": return valore == null ? 87 : Permessi.Dai(valore);
                    case "--base": if (valore != null) { Installazione.Base = Path.GetFullPath(valore); i++; } break;
                    case "--lingua": if (valore != null) { o.Lingua = valore; i++; } break;
                    case "--dopo": if (valore != null) { int.TryParse(valore, out dopo); i++; } break;
                    case "--passo": if (valore != null) { int.TryParse(valore, out o.Passo); i++; } break;
                    case "--installa": installa = true; break;
                    case "--disinstalla": togli = true; break;
                    case "--silenzioso": zitto = true; break;
                    case "--tutto": tutto = true; break;
                    case "--prova": if (valore != null) { o.Prova = valore; i++; } break;
                    case "--foto": if (valore != null) { o.Foto = Path.GetFullPath(valore); o.Demo = true; i++; } break;
                    case "--demo": o.Demo = true; break;
                    case "--chiaro": o.Chiaro = true; break;
                    case "--nascosto": o.Nascosto = true; break;
                }
            }
            o.Dati = dati ?? Installazione.Dati;
            Lingua.Carica(Risorsa("Inglese.txt")); Lingua.Scegli(o.Lingua != "" ? o.Lingua : LinguaScelta(o.Dati));
            if (togli) return Disinstalla(o, zitto, tutto);
            if (installa) return InstallaZitto(o);
            if (dopo > 0) try { using (var p = System.Diagnostics.Process.GetProcessById(dopo)) p.WaitForExit(90000); } catch (ArgumentException) { }   // la copia che ha appena installato questa
            if (dati == null && o.Prova == "" && !o.Demo && PassaAllInstallato(o)) return 0;
            string nome = Nome(o);
            Mutex unico = null; EventWaitHandle mostra = null;
            if (!o.Demo)
            {
                bool mio = false; unico = new Mutex(false, nome);
                try { mio = unico.WaitOne(0); } catch (AbandonedMutexException) { mio = true; }
                mostra = new EventWaitHandle(false, EventResetMode.AutoReset, nome + "Mostra");
                if (!mio) { if (!o.Nascosto) mostra.Set(); return 0; }   // è già aperto: si mostra quella finestra
                Directory.CreateDirectory(o.Dati);
            }
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            var ponte = new Ponte(); Thread motore = null;
            finestra = new Finestra(ponte, o);
            if (!o.Demo)
            {
                motore = new Thread(delegate() { Motore(ponte, o); app.Dispatcher.BeginInvoke(new Action(app.Shutdown)); }) { IsBackground = true, Name = "Motore" };
                motore.Start();
                var attesa = new Thread(delegate() { while (true) { mostra.WaitOne(); app.Dispatcher.BeginInvoke(new Action(() => finestra.Mostra())); } }) { IsBackground = true };
                attesa.Start();
                var esci = new EventWaitHandle(false, EventResetMode.AutoReset, nome + "Esci");
                new Thread(delegate() { esci.WaitOne(); ponte.Invia("esci"); }) { IsBackground = true }.Start();
                // Spegnimento di Windows o uscita dall'account: si salva la partita e basta. Programmi chiusi, Docker e piano energetico restano
                // scritti in in-gioco.flag e tornano a posto al prossimo avvio: riaprirli mentre Windows chiude tutto li farebbe solo morire subito.
                app.SessionEnding += delegate { ponte.Invia("spegnimento"); motore.Join(4000); };
                // Solo per le prove: lo stesso ordine, senza spegnere davvero il PC
                if (!string.IsNullOrEmpty(o.Prova)) { var spegni = new EventWaitHandle(false, EventResetMode.AutoReset, nome + "Spegni"); new Thread(delegate() { spegni.WaitOne(); ponte.Invia("spegnimento"); }) { IsBackground = true }.Start(); }
            }
            app.DispatcherUnhandledException += (s, e) => { Annota(o, "finestra: " + e.Exception.Message); e.Handled = true; };
            finestra.Avvia();
            app.Run();
            finestra.Chiudi();
            if (unico != null) try { unico.ReleaseMutex(); } catch (ApplicationException) { }
            return 0;
        }

        public static void Annota(Opzioni o, string testo)
        {
            if (o.Demo) { Console.Error.WriteLine(testo); return; }
            Registro.Scrivi(Path.Combine(o.Dati, "game-watch.log"), Lingua.T("errore " + testo));
        }

        // Il ciclo del motore finisce solo quando si chiude il programma: gli errori si annotano appena arrivano, non dopo. Lo stesso errore una volta sola.
        public static void Ascolta(PowerShell p, Action<string> annota)
        {
            var visti = new HashSet<string>();
            p.Streams.Error.DataAdded += delegate
            {
                foreach (var e in p.Streams.Error.ReadAll())
                {
                    string testo = "motore: " + Regex.Replace(e.ToString(), @"\s+", " ").Trim() + " (riga " + (e.InvocationInfo == null ? 0 : e.InvocationInfo.ScriptLineNumber) + ")";
                    if (visti.Count < 50 && visti.Add(testo)) annota(testo);
                }
            };
        }

        static void Motore(Ponte ponte, Opzioni o)
        {
            try
            {
                try { Strumenti.Estrai(o.Dati); } catch (Exception e) { Annota(o, "PresentMon non estratto: " + e.Message); }   // senza, mancano solo gli FPS
                using (var r = RunspaceFactory.CreateRunspace(InitialSessionState.CreateDefault()))
                {
                    r.ApartmentState = ApartmentState.MTA; r.Open();
                    r.SessionStateProxy.SetVariable("Ponte", ponte); r.SessionStateProxy.SetVariable("Dati", o.Dati); r.SessionStateProxy.SetVariable("Prova", o.Prova);
                    foreach (var f in new[] { "motore.ps1", "controllo.ps1", "ciclo.ps1" })
                        using (var p = PowerShell.Create()) { p.Runspace = r; p.AddScript(Risorsa(f), false); Ascolta(p, x => Annota(o, x)); p.Invoke(); }
                }
            }
            catch (Exception e)
            {
                Annota(o, "motore: " + e.Message);
                MessageBox.Show(Lingua.T("Il motore si è fermato: " + e.Message + "\n\nRiapri il programma: rimetterà a posto quello che era rimasto cambiato."), "PlayHush", MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }
    }
}
