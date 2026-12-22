using System;
using System.Collections.Generic;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Threading;
using System.Windows;

[assembly: AssemblyTitle("Modalità Gioco")]
[assembly: AssemblyProduct("Modalità Gioco")]
[assembly: AssemblyDescription("Dà la precedenza al gioco su tutto il resto del PC, poi rimette ogni cosa com'era")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8", FrameworkDisplayName = ".NET Framework 4.8")]

namespace ModalitaGioco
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
        // Il motore aspetta qui il prossimo giro: si sveglia prima solo se arriva un ordine
        public Ordine Attendi(int millisecondi)
        {
            lock (ordini) { if (ordini.Count == 0) Monitor.Wait(ordini, Math.Max(1, millisecondi)); return ordini.Count > 0 ? ordini.Dequeue() : null; }
        }
    }

    public class Opzioni { public string Dati, Prova = "", Foto; public bool Nascosto, Demo, Chiaro; }

    public static class Programma
    {
        public const string NomeUnico = "ModalitaGiocoAI";   // lo stesso della versione 4: le due non girano mai insieme

        public static string Risorsa(string nome)
        {
            using (var r = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))) return r.ReadToEnd();
        }

        [STAThread]
        public static int Main(string[] arg)
        {
            var o = new Opzioni { Dati = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ModalitaGiocoAI") };
            for (int i = 0; i < arg.Length; i++)
            {
                string valore = i + 1 < arg.Length ? arg[i + 1] : null;
                switch (arg[i].ToLowerInvariant())
                {
                    case "--dati": if (valore != null) { o.Dati = Path.GetFullPath(valore); i++; } break;
                    case "--prova": if (valore != null) { o.Prova = valore; i++; } break;
                    case "--foto": if (valore != null) { o.Foto = Path.GetFullPath(valore); o.Demo = true; i++; } break;
                    case "--demo": o.Demo = true; break;
                    case "--chiaro": o.Chiaro = true; break;
                    case "--nascosto": o.Nascosto = true; break;
                }
            }
            string nome = o.Prova != "" ? NomeUnico + "Prova" : NomeUnico;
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
            var finestra = new Finestra(ponte, o);
            if (!o.Demo)
            {
                motore = new Thread(delegate() { Motore(ponte, o); app.Dispatcher.BeginInvoke(new Action(app.Shutdown)); }) { IsBackground = true, Name = "Motore" };
                motore.Start();
                var attesa = new Thread(delegate() { while (true) { mostra.WaitOne(); app.Dispatcher.BeginInvoke(new Action(finestra.Mostra)); } }) { IsBackground = true };
                attesa.Start();
                // Spegnimento di Windows: il motore ha qualche secondo per rimettere a posto; se non basta, finisce al prossimo avvio
                app.SessionEnding += delegate { ponte.Invia("esci"); motore.Join(4000); };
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
            try { File.AppendAllText(Path.Combine(o.Dati, "game-watch.log"), DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " errore " + testo + "\r\n"); } catch (IOException) { }
        }

        static void Motore(Ponte ponte, Opzioni o)
        {
            try
            {
                using (var r = RunspaceFactory.CreateRunspace(InitialSessionState.CreateDefault()))
                {
                    r.ApartmentState = ApartmentState.MTA; r.Open();
                    r.SessionStateProxy.SetVariable("Ponte", ponte); r.SessionStateProxy.SetVariable("Dati", o.Dati); r.SessionStateProxy.SetVariable("Prova", o.Prova);
                    foreach (var f in new[] { "motore.ps1", "ciclo.ps1" })
                        using (var p = PowerShell.Create()) { p.Runspace = r; p.AddScript(Risorsa(f), false); p.Invoke(); }
                }
            }
            catch (Exception e)
            {
                Annota(o, "motore: " + e.Message);
                MessageBox.Show("Il motore si è fermato: " + e.Message + "\n\nRiapri il programma: rimetterà a posto quello che era rimasto cambiato.", "Modalità Gioco", MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }
    }
}
