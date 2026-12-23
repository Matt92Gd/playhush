using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using WF = System.Windows.Forms;

namespace PlayHush
{
    // Valori mostrati nella finestra: nel file XAML si leggono con {Binding [nome]}
    public class Valori : INotifyPropertyChanged
    {
        readonly Dictionary<string, object> v = new Dictionary<string, object>(); bool cambiato;
        public event PropertyChangedEventHandler PropertyChanged;
        public object this[string k]
        {
            get { object o; return v.TryGetValue(k, out o) ? o : null; }
            set { object o; if (v.TryGetValue(k, out o) && Equals(o, value)) return; v[k] = value; cambiato = true; }
        }
        public void Mostra() { if (!cambiato) return; cambiato = false; var p = PropertyChanged; if (p != null) p(this, new PropertyChangedEventArgs("Item[]")); }
    }

    public class Osservabile : INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler PropertyChanged;
        protected void Metti<T>(ref T campo, T valore, string nome) { if (Equals(campo, valore)) return; campo = valore; var p = PropertyChanged; if (p != null) p(this, new PropertyChangedEventArgs(nome)); }
    }
    public class Tessera : Osservabile
    {
        string valore = "–", unita = "", sotto = ""; double[] punti = new double[0]; readonly List<double> storia = new List<double>();
        public string Nome { get; set; }
        public string Valore { get { return valore; } set { Metti(ref valore, value, "Valore"); } }
        public string Unita { get { return unita; } set { Metti(ref unita, value, "Unita"); } }
        public string Sotto { get { return sotto; } set { Metti(ref sotto, value, "Sotto"); } }
        public double[] Punti { get { return punti; } set { Metti(ref punti, value, "Punti"); } }
        public void Aggiungi(double percento) { storia.Add(percento); if (storia.Count > 60) storia.RemoveAt(0); Punti = storia.ToArray(); }
    }
    public class RigaEsito { public string Nome { get; set; } public string Testo { get; set; } public string Esito { get; set; } public string Apri { get; set; } public bool HaApri { get { return !string.IsNullOrEmpty(Apri); } } }
    public class RigaProgramma : Osservabile
    {
        string cpu = "", ram = "", fisso = ""; int scelta; bool bloccato;
        public string Chiave, Percorso; public double CpuN, RamN;
        public string Descrizione { get; set; } public string Dettaglio { get; set; } public ImageSource Icona { get; set; }
        public string Cpu { get { return cpu; } set { Metti(ref cpu, value, "Cpu"); } }
        public string Ram { get { return ram; } set { Metti(ref ram, value, "Ram"); } }
        public string Fisso { get { return fisso; } set { Metti(ref fisso, value, "Fisso"); } }
        public bool Bloccato { get { return bloccato; } set { Metti(ref bloccato, value, "Bloccato"); } }
        public int Scelta { get { return scelta; } set { Metti(ref scelta, value, "Scelta"); } }
    }

    // Piccolo grafico dell'ultimo minuto: valori da 0 a 100
    public class Grafico : FrameworkElement
    {
        public static readonly DependencyProperty PuntiProperty = DependencyProperty.Register("Punti", typeof(double[]), typeof(Grafico), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
        public static readonly DependencyProperty ColoreProperty = DependencyProperty.Register("Colore", typeof(Brush), typeof(Grafico), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
        public double[] Punti { get { return (double[])GetValue(PuntiProperty); } set { SetValue(PuntiProperty, value); } }
        public Brush Colore { get { return (Brush)GetValue(ColoreProperty); } set { SetValue(ColoreProperty, value); } }
        protected override void OnRender(DrawingContext d)
        {
            var p = Punti; if (p == null || p.Length < 2 || Colore == null) return;
            double w = ActualWidth, h = ActualHeight, passo = w / 59, x0 = w - passo * (p.Length - 1);
            Func<int, Point> dove = i => new Point(x0 + i * passo, h - 2 - Math.Max(0, Math.Min(100, p[i])) / 100 * (h - 5));
            var linea = new StreamGeometry(); using (var c = linea.Open()) { c.BeginFigure(dove(0), false, false); for (int i = 1; i < p.Length; i++) c.LineTo(dove(i), true, true); }
            var area = new StreamGeometry(); using (var c = area.Open()) { c.BeginFigure(new Point(x0, h), true, true); for (int i = 0; i < p.Length; i++) c.LineTo(dove(i), false, false); c.LineTo(new Point(w, h), false, false); }
            d.PushClip(new RectangleGeometry(new Rect(0, 0, w, h), 9, 9));
            d.PushOpacity(.14); d.DrawGeometry(Colore, null, area); d.Pop();
            d.DrawGeometry(null, new Pen(Colore, 1.6) { LineJoin = PenLineJoin.Round }, linea); d.Pop();
        }
    }

    public class Finestra
    {
        static readonly CultureInfo It = CultureInfo.GetCultureInfo("it-IT");
        static readonly string[] Pagine = { "Panoramica", "Partite", "Programmi", "ControlloPC", "Impostazioni", "Registro" };
        readonly Ponte ponte; readonly Opzioni opz; readonly Window w; readonly Valori v = new Valori();
        readonly JavaScriptSerializer js = new JavaScriptSerializer { MaxJsonLength = 50000000 };
        readonly DispatcherTimer orologio = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        readonly ObservableCollection<Tessera> tessere = new ObservableCollection<Tessera>(new[] { new Tessera { Nome = "Scheda video" }, new Tessera { Nome = "Memoria video" }, new Tessera { Nome = "Processore" }, new Tessera { Nome = "RAM" } });
        readonly ObservableCollection<RigaProgramma> programmi = new ObservableCollection<RigaProgramma>();
        readonly Dictionary<string, KeyValuePair<string, ImageSource>> aspetto = new Dictionary<string, KeyValuePair<string, ImageSource>>(StringComparer.OrdinalIgnoreCase);
        Sensori sensori; readonly Processi processi = new Processi(); int leggendo; DateTime ultimiProgrammi;
        string statoVisto, configVista, partiteViste, controlliVisti, pagina = "Panoramica", interventiVisti, partitaScelta, partitaMostrata, notaSalvata = "";
        List<Dictionary<string, object>> cronologia = new List<Dictionary<string, object>>();
        Dictionary<string, object> stato = new Dictionary<string, object>(), config = new Dictionary<string, object>(); List<Regex> protetti = new List<Regex>();
        bool riempio, uscita, avvisatoNascosta, scuro; DateTime registroVisto;
        WF.NotifyIcon vassoio; WF.ToolStripMenuItem voceStato, vocePausa; string iconaVista;
        readonly Dictionary<string, System.Drawing.Icon> icone = new Dictionary<string, System.Drawing.Icon>();

        T Trova<T>(string nome) where T : class { return w.FindName(nome) as T; }

        public Finestra(Ponte p, Opzioni o)
        {
            ponte = p; opz = o;
            w = (Window)XamlReader.Parse(Programma.Risorsa("Finestra.xaml")); w.DataContext = v;
            Tema();
            w.Icon = Immagine(64, Icona.Pronta); Trova<Image>("Logo").Source = w.Icon;
            Trova<ItemsControl>("Tessere").ItemsSource = tessere; Trova<ItemsControl>("ElencoProgrammi").ItemsSource = programmi;
            var ver = Assembly.GetExecutingAssembly().GetName().Version; v["versione"] = "Versione " + ver.ToString(3);
            v["testoControlla"] = "Controlla"; v["vediNvidia"] = Visibility.Collapsed; v["puoControllare"] = true; v["esitoControlli"] = "Premi Controlla per iniziare"; v["fps"] = "–"; v["low1"] = "–";
            w.AddHandler(ButtonBase.ClickEvent, new RoutedEventHandler(Premuto));
            w.AddHandler(ToggleButton.CheckedEvent, new RoutedEventHandler(Selezionato)); w.AddHandler(ToggleButton.UncheckedEvent, new RoutedEventHandler(Selezionato));
            w.AddHandler(Selector.SelectionChangedEvent, new SelectionChangedEventHandler(Scelto));
            var cerca = Trova<TextBox>("Cerca"); cerca.TextChanged += delegate { Trova<TextBlock>("CercaVuoto").Visibility = Vedi(cerca.Text == ""); Filtra(); };
            var nota = Trova<TextBox>("NotaPartita"); nota.TextChanged += delegate { Trova<TextBlock>("NotaVuota").Visibility = Vedi(nota.Text == ""); };
            nota.KeyDown += (s, e) => { if (e.Key == System.Windows.Input.Key.Enter) SalvaNota(); };
            w.StateChanged += delegate { Trova<Grid>("Radice").Margin = new Thickness(w.WindowState == WindowState.Maximized ? 7 : 0); };
            w.SourceInitialized += delegate { ColoreBarra(); };
            w.Closing += (s, e) =>
            {
                if (uscita) return;
                e.Cancel = true; w.Hide(); Alleggerisci();
                if (!avvisatoNascosta) { avvisatoNascosta = true; Avvisa("Resto qui, vicino all'orologio, e parto da solo quando giochi. Per chiudermi: tasto destro, Esci.", "Info"); }
            };
            w.IsVisibleChanged += delegate { if (w.IsVisible) { Tema(); ColoreBarra(); Aggiorna(); } };
            orologio.Tick += delegate { Aggiorna(); if (++battiti == 40 && !w.IsVisible) Alleggerisci(); };
            ponte.Avviso += (testo, tipo) => w.Dispatcher.BeginInvoke(new Action(() => Avvisa(testo, tipo)));
        }

        // ---------- Avvio, area vicino all'orologio, chiusura ----------

        public void Avvia()
        {
            if (opz.Demo) { Esempio.Riempi(ponte); if (opz.Foto != null) { w.Dispatcher.BeginInvoke(new Action(Fotografa), DispatcherPriority.ApplicationIdle); return; } }
            else CreaVassoio();
            orologio.Start(); Aggiorna();
            if (!opz.Nascosto) Mostra();
        }
        public void Mostra() { w.Show(); if (w.WindowState == WindowState.Minimized) w.WindowState = WindowState.Normal; w.Activate(); }
        public void Chiudi() { orologio.Stop(); uscita = true; if (vassoio != null) { vassoio.Visible = false; vassoio.Dispose(); } }

        // A finestra chiusa restituisce a Windows la RAM usata per disegnarla e per l'avvio
        [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool SetProcessWorkingSetSize(IntPtr p, IntPtr min, IntPtr max);
        int battiti;
        void Alleggerisci() { programmi.Clear(); lock (aspetto) aspetto.Clear(); GC.Collect(); GC.WaitForPendingFinalizers(); GC.Collect(); using (var p = Process.GetCurrentProcess()) SetProcessWorkingSetSize(p.Handle, new IntPtr(-1), new IntPtr(-1)); }

        void CreaVassoio()
        {
            int lato = Math.Max(16, WF.SystemInformation.SmallIconSize.Width);
            foreach (var c in new[] { new { n = "pronto", c = Icona.Pronta }, new { n = "gioco", c = Icona.InGioco }, new { n = "fermo", c = Icona.Ferma } })
                icone[c.n] = new System.Drawing.Icon(new MemoryStream(Icona.Ico(c.c, lato)));
            var m = new WF.ContextMenuStrip();
            voceStato = new WF.ToolStripMenuItem("Avvio in corso") { Enabled = false }; m.Items.Add(voceStato); m.Items.Add(new WF.ToolStripSeparator());
            m.Items.Add("Apri", null, delegate { Mostra(); });
            vocePausa = new WF.ToolStripMenuItem("Pausa", null, delegate { ponte.Invia("pausa", null, Testo(stato, "fase") != "pausa"); }); m.Items.Add(vocePausa);
            m.Items.Add("Esci", null, delegate { voceStato.Text = "Rimetto tutto a posto…"; ponte.Invia("esci"); });
            vassoio = new WF.NotifyIcon { Icon = icone["pronto"], Text = "PlayHush", ContextMenuStrip = m, Visible = true };
            vassoio.MouseClick += (s, e) => { if (e.Button == WF.MouseButtons.Left) Mostra(); };
            vassoio.BalloonTipClicked += delegate { Mostra(); };
        }
        void Avvisa(string testo, string tipo) { if (vassoio != null) vassoio.ShowBalloonTip(8000, "PlayHush", testo, tipo == "Warning" ? WF.ToolTipIcon.Warning : WF.ToolTipIcon.Info); }

        // ---------- Aspetto ----------

        void Tema()
        {
            object chiaro = Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 0);
            scuro = opz.Demo ? !opz.Chiaro : !(chiaro is int && (int)chiaro == 1);
            var c = scuro
                ? new[] { "Fondo", "#0E1013", "Piano", "#171A1F", "Rialzo", "#23272E", "Bordo", "#2A2F37", "Testo", "#F1F3F6", "Tenue", "#9BA4B1", "Accento", "#2FC58F", "SuAccento", "#06251A", "Avviso", "#F5A64A", "Gioco", "#FF8A4C" }
                : new[] { "Fondo", "#F3F4F6", "Piano", "#FFFFFF", "Rialzo", "#E9ECF0", "Bordo", "#DDE1E7", "Testo", "#14171C", "Tenue", "#5A6370", "Accento", "#0B7F5A", "SuAccento", "#FFFFFF", "Avviso", "#B45309", "Gioco", "#C2410C" };
            for (int i = 0; i < c.Length; i += 2) { var b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(c[i + 1])); b.Freeze(); w.Resources[c[i]] = b; }
            statoVisto = null;
        }
        [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int l);
        void ColoreBarra() { var h = new WindowInteropHelper(w).Handle; if (h == IntPtr.Zero) return; int s = scuro ? 1 : 0; DwmSetWindowAttribute(h, 20, ref s, 4); }
        Brush Pennello(string nome) { return (Brush)w.Resources[nome]; }
        Brush Velo(string nome) { var c = ((SolidColorBrush)Pennello(nome)).Color; var p = ((SolidColorBrush)Pennello("Piano")).Color; var b = new SolidColorBrush(Color.FromRgb(Mischia(c.R, p.R), Mischia(c.G, p.G), Mischia(c.B, p.B))); b.Freeze(); return b; }
        static byte Mischia(byte a, byte b) { return (byte)(a * .12 + b * .88); }
        static Visibility Vedi(bool si) { return si ? Visibility.Visible : Visibility.Collapsed; }
        static ImageSource Immagine(int lato, System.Drawing.Color c)
        {
            using (var b = Icona.Disegna(lato, c)) using (var m = new MemoryStream())
            { b.Save(m, System.Drawing.Imaging.ImageFormat.Png); m.Position = 0; var i = new BitmapImage(); i.BeginInit(); i.CacheOption = BitmapCacheOption.OnLoad; i.StreamSource = m; i.EndInit(); i.Freeze(); return i; }
        }

        // ---------- Lettura dei dati del motore ----------

        static object Voce(IDictionary<string, object> d, string percorso)
        {
            object o = d; foreach (var p in percorso.Split('.')) { var x = o as IDictionary<string, object>; if (x == null || !x.TryGetValue(p, out o)) return null; }
            return o;
        }
        static string Testo(IDictionary<string, object> d, string k) { return Convert.ToString(Voce(d, k), It) ?? ""; }
        static bool Acceso(IDictionary<string, object> d, string k) { return Equals(Voce(d, k), true); }
        static List<string> Elenco(IDictionary<string, object> d, string k) { var o = Voce(d, k); if (o is string) return new List<string> { (string)o }; var e = o as IEnumerable; return e == null ? new List<string>() : e.Cast<object>().Select(x => Convert.ToString(x)).ToList(); }
        static List<Dictionary<string, object>> Righe(object o) { var e = o as IEnumerable; return e == null ? new List<Dictionary<string, object>>() : e.OfType<Dictionary<string, object>>().ToList(); }

        void Aggiorna()
        {
            bool nuovo = false;
            if (ponte.Config != configVista && ponte.Config != "") { configVista = ponte.Config; config = js.Deserialize<Dictionary<string, object>>(configVista); LeggiConfig(); nuovo = true; }
            if (ponte.Stato != statoVisto && ponte.Stato != "") { statoVisto = ponte.Stato; stato = js.Deserialize<Dictionary<string, object>>(statoVisto); nuovo = true; }
            if (ponte.Partite != partiteViste && ponte.Partite != "") { partiteViste = ponte.Partite; LeggiPartite(); nuovo = true; }
            if (ponte.Controlli != controlliVisti && ponte.Controlli != "") { controlliVisti = ponte.Controlli; LeggiControlli(); }
            AggiornaVassoio();
            if (!w.IsVisible) { v.Mostra(); return; }   // nascosta: nessuna lettura dei sensori, nessun peso sul gioco
            Panoramica(nuovo);
            if (pagina == "Panoramica") Misure();
            if (pagina == "Programmi" && (DateTime.UtcNow - ultimiProgrammi).TotalSeconds >= 3) LeggiProgrammi();
            if (pagina == "Registro") LeggiRegistro();
            v.Mostra();
        }

        string Riassunto()
        {
            switch (Testo(stato, "fase"))
            {
                case "gioco": return "In gioco: " + Testo(stato, "titolo");
                case "pausa": return "In pausa";
                case "attesa": return "Gioco chiuso, tra poco rimetto tutto a posto";
                case "errore": return "Impostazioni da correggere";
                case "pronto": return "Pronto";
                default: return "Avvio in corso";
            }
        }
        void AggiornaVassoio()
        {
            if (vassoio == null) return;
            string f = Testo(stato, "fase"), i = f == "gioco" ? "gioco" : f == "pausa" || f == "errore" ? "fermo" : "pronto", t = Riassunto();
            if (i != iconaVista) { iconaVista = i; vassoio.Icon = icone[i]; }
            voceStato.Text = t; vocePausa.Checked = f == "pausa"; t = "PlayHush - " + t; vassoio.Text = t.Length > 63 ? t.Substring(0, 63) : t;
        }

        void Panoramica(bool nuovo)
        {
            string f = Testo(stato, "fase"); bool gioca = f == "gioco", osserva = Testo(stato, "modoPartita") == "osserva";
            string colore = gioca ? "Gioco" : f == "pausa" || f == "" ? "Tenue" : f == "errore" ? "Avviso" : "Accento";
            v["coloreStato"] = Pennello(colore); v["sfondoStato"] = colore == "Tenue" ? Pennello("Piano") : (nuovo || v["sfondoStato"] == null ? Velo(colore) : v["sfondoStato"]);
            v["etichetta"] = gioca ? (osserva ? "Osservo senza intervenire" : "Precedenza al gioco attiva") : f == "pausa" ? "In pausa" : f == "attesa" ? "Partita finita" : f == "errore" ? "Serve una correzione" : f == "" ? "Avvio in corso" : "Attivo in background";
            v["titolo"] = gioca ? Testo(stato, "titolo") : f == "pausa" ? "Non sto intervenendo" : f == "attesa" ? "Rimetto tutto com'era" : f == "errore" ? "Impostazioni non valide" : f == "" ? "Un momento…" : "Pronto a giocare";
            DateTime inizio; string sotto = "Avvia un gioco: lo riconosco da solo e gli lascio il PC.";
            if (gioca && DateTime.TryParse(Testo(stato, "inizio"), CultureInfo.InvariantCulture, DateTimeStyles.None, out inizio)) { var t = DateTime.Now - inizio; sotto = t.TotalMinutes < 1 ? "Partita iniziata adesso" : "In gioco da " + (t.TotalHours >= 1 ? (int)t.TotalHours + " h " + t.Minutes + " min" : (int)t.TotalMinutes + " min"); }
            else if (f == "pausa") sotto = "I giochi non vengono riconosciuti finché non riprendi.";
            else if (f == "attesa") sotto = "Aspetto un momento, nel caso riapri il gioco.";
            else if (f == "errore") sotto = Testo(stato, "guasto");
            v["sotto"] = sotto;
            v["vediNonGioco"] = Vedi(gioca); v["vediGuasto"] = Vedi(f == "errore"); v["vediPausa"] = Vedi(f != "errore" && f != ""); v["testoPausa"] = f == "pausa" ? "Riprendi" : "Pausa";
            v["modo"] = NomeModo(Testo(stato, "modo"));
            if (gioca)
            {
                string fps = Numero(Testo(stato, "fps"), 0); v["fps"] = fps == "" ? "–" : fps; string low = Numero(Testo(stato, "low1"), 0); v["low1"] = low == "" ? "–" : low;
                v["notaFps"] = !Acceso(stato, "presentMon") ? "PresentMon non trovato: gli FPS non si possono misurare." : fps == "" ? "La prima misura arriva dopo un paio di minuti." : "Ultimo campione di un minuto. Si ripete ogni cinque.";
            }
            if (nuovo) Interventi(gioca, osserva);
        }
        static string NomeModo(string m) { return m == "osserva" ? "Osserva: misura e basta" : m == "alterna" ? "Alterna: una partita sì e una no" : "Attiva: interviene a ogni partita"; }

        void Interventi(bool gioca, bool osserva)
        {
            if (config.Count == 0) return;
            v["titoloInterventi"] = gioca ? (osserva ? "In questa partita non cambio niente" : "Cosa ho fatto per questa partita") : "Cosa faccio quando avvii un gioco";
            var chiudi = Elenco(config, "cfg.chiudiProgrammi"); var docker = Elenco(config, "cfg.contenitoriDocker"); int profilo; int.TryParse(Testo(config, "cfg.potenza.profiloAfterburner"), out profilo);
            var r = new List<RigaEsito>();
            Action<string, string, bool, string, string> metti = (chiave, nome, acceso, prima, niente) =>
            {
                string testo = acceso ? prima : "Spento", esito = acceso ? "ok" : "spento";
                if (gioca && acceso && !osserva) { string t = Testo(stato, "fatto." + chiave + ".Testo"); testo = t != "" ? t : niente; esito = t != "" ? Testo(stato, "fatto." + chiave + ".Esito") : "info"; }
                else if (gioca && osserva) esito = "spento";
                r.Add(new RigaEsito { Nome = nome, Testo = testo, Esito = esito });
            };
            metti("priorita", "Precedenza al gioco", Acceso(config, "cfg.sfondo.attivo"), "I programmi in background passano dopo il gioco", "Nessun programma da spostare");
            metti("processore", "Freno a chi esagera", Acceso(config, "cfg.bilanciamento.attivo"), "Chi usa troppo processore scende all'ultimo posto" + (Acceso(config, "cfg.bilanciamento.limitaCore") ? " e resta su pochi core" : ""), "Sto misurando il processore");
            metti("video", "Memoria video", true, "I modelli AI lasciano la scheda video, se occupano spazio che serve al gioco", "Nessun modello AI da togliere");
            metti("ram", "RAM", Elenco(config, "cfg.alleggerisciRam").Count + Elenco(config, "cfg.alleggerisciComandi").Count > 0, "Libero la RAM che i programmi scelti tengono ferma", "Niente da liberare");
            metti("potenza", "Potenza della scheda video", Acceso(config, "cfg.potenza.controlla"), profilo > 0 ? "Verifico che il profilo " + profilo + " di Afterburner sia davvero applicato" : "Verifico che non sia limitata per sbaglio", "Controllo in corso");
            if (gioca && Testo(stato, "fatto.schermo.Testo") != "") metti("schermo", "Schermo", true, "", "");
            if (gioca && Testo(stato, "fatto.disco.Testo") != "") metti("disco", "Disco del gioco", true, "", "");
            if (chiudi.Count > 0 || Acceso(config, "cfg.chiudiAltri")) metti("programmi", "Programmi da chiudere", true, Acceso(config, "cfg.chiudiAltri") ? "Chiudo quelli con una finestra aperta, poi li riapro" : string.Join(", ", chiudi), "Niente da chiudere");
            if (docker.Count > 0) metti("docker", "Contenitori Docker", true, "Fermo e poi riaccendo: " + string.Join(", ", docker), "Nessuno era acceso");
            string firma = js.Serialize(r); if (firma == interventiVisti) return; interventiVisti = firma; Trova<ItemsControl>("Interventi").ItemsSource = r;
        }

        void Misure()
        {
            Lettura l; if (opz.Demo) l = Esempio.Misura(); else { if (sensori == null) sensori = new Sensori(); l = sensori.Leggi(); }
            if (l.Scheda)
            {
                tessere[0].Nome = "Scheda video"; tessere[0].Valore = l.Gpu.ToString("0"); tessere[0].Unita = "%"; tessere[0].Sotto = string.Format(It, "{0:0} °C · {1:0} di {2:0} W", l.Gradi, l.Watt, l.Limite); tessere[0].Aggiungi(l.Gpu);
                tessere[1].Valore = l.VideoUsata.ToString("0.0", It); tessere[1].Unita = "GB"; tessere[1].Sotto = string.Format(It, "su {0:0} GB · {1:0} MHz", l.VideoTotale, l.Clock); tessere[1].Aggiungi(100 * l.VideoUsata / Math.Max(1, l.VideoTotale));
            }
            else { tessere[0].Sotto = "Serve una scheda NVIDIA"; tessere[1].Sotto = "Serve una scheda NVIDIA"; }
            tessere[2].Valore = l.Cpu.ToString("0"); tessere[2].Unita = "%"; tessere[2].Sotto = Environment.ProcessorCount + " thread"; tessere[2].Aggiungi(l.Cpu);
            tessere[3].Valore = l.RamUsata.ToString("0.0", It); tessere[3].Unita = "GB"; tessere[3].Sotto = string.Format(It, "{0:0.0} GB liberi su {1:0}", l.RamTotale - l.RamUsata, l.RamTotale); tessere[3].Aggiungi(100 * l.RamUsata / Math.Max(1, l.RamTotale));
        }

        static string Numero(string t, int decimali)
        {
            double n; if (string.IsNullOrEmpty(t) || !double.TryParse(t.Replace(',', '.'), NumberStyles.Float, CultureInfo.InvariantCulture, out n)) return "";
            return n.ToString(decimali == 0 ? "0" : "0.#", It);
        }
        // Scheda in cima: la partita scelta, altrimenti l'ultima. Una nota scritta e non ancora salvata non si perde se nel frattempo finisce una partita.
        void MostraPartita()
        {
            if (cronologia.Count == 0) return;
            var nota = Trova<TextBox>("NotaPartita"); bool inSospeso = partitaMostrata != null && nota.Text.Trim() != notaSalvata;
            string voluta = partitaScelta ?? (inSospeso ? partitaMostrata : null);
            var r = cronologia.FirstOrDefault(x => Testo(x, "Tag") == voluta) ?? cronologia[0]; string tag = Testo(r, "Tag");
            v["partitaTitolo"] = Testo(r, "Titolo"); v["partitaQuando"] = Testo(r, "Quando") + " · " + Testo(r, "Minuti") + (Testo(r, "Minuti") == "1" ? " minuto · " : " minuti · ") + (Testo(r, "Modo") == "osserva" ? "senza interventi" : "con interventi");
            v["partitaFreno"] = Testo(r, "FrenoNome"); v["partitaConsiglio"] = Testo(r, "FrenoTesto"); v["vediFreno"] = Vedi(Testo(r, "FrenoNome") != "");
            v["partitaDettaglio"] = Testo(r, "Dettaglio"); v["partitaPrimaDopo"] = Testo(r, "PrimaDopo"); v["vediPrimaDopo"] = Vedi(Testo(r, "PrimaDopo") != "");
            if (tag != partitaMostrata || !inSospeso) { notaSalvata = Testo(r, "Nota").Trim(); nota.Text = notaSalvata; }
            partitaMostrata = tag; v.Mostra();
        }
        void SalvaNota()
        {
            if (opz.Demo || partitaMostrata == null) return;
            var nota = Trova<TextBox>("NotaPartita"); notaSalvata = nota.Text.Trim(); partitaScelta = partitaMostrata;
            ponte.Invia("nota", partitaMostrata.Substring("partita:".Length), notaSalvata);
        }
        void LeggiPartite()
        {
            var d = js.Deserialize<Dictionary<string, object>>(partiteViste); var tutte = Righe(Voce(d, "righe")); tutte.Reverse();
            foreach (var r in tutte)
            {
                DateTime q; r["Quando"] = DateTime.TryParse(Testo(r, "Inizio"), CultureInfo.InvariantCulture, DateTimeStyles.None, out q) ? q.ToString("d MMM, HH:mm", It) : Testo(r, "Inizio");
                r["Interventi"] = Testo(r, "Modo") == "osserva" ? "Senza" : "Con"; if (Testo(r, "Titolo") == "") r["Titolo"] = Testo(r, "Gioco");
                foreach (var k in new[] { "Minuti", "FpsMedi", "Fps1Low" }) { string n = Numero(Testo(r, k), 0); r[k] = n == "" ? "–" : n; }
                string s = Numero(Testo(r, "ScattiAlMinuto"), 1); r["ScattiAlMinuto"] = s == "" ? "–" : s;
                string f = Testo(r, "Freno"); if (Testo(r, "FrenoNome") == "Forse il processore") f = "processore"; r["FrenoBreve"] = f == "" ? "–" : f == "misto" ? "Nessuno" : f.StartsWith("limite ") ? "Limite " + f.Split(' ')[1] : char.ToUpper(f[0]) + f.Substring(1) + (Testo(r, "FrenoNome").StartsWith("Forse") ? "?" : "");
                r["Tag"] = "partita:" + Testo(r, "Inizio") + "|" + Testo(r, "Gioco"); r["NomeRiga"] = Testo(r, "Titolo") + ", " + Testo(r, "Quando");
            }
            var conf = Righe(Voce(d, "confronto"));
            foreach (var r in conf)
            {
                string diff = Numero(Testo(r, "Differenza"), 1); r["Diff"] = diff == "" ? "" : (diff.StartsWith("-") ? "" : "+") + diff + " %";
                foreach (var k in new[] { "Con", "Senza" }) { string n = Numero(Testo(r, k), 0); r[k] = n == "" ? "–" : n + " FPS"; }
                string e = Testo(r, "Esito"); if (e != "") r["Esito"] = char.ToUpper(e[0]) + e.Substring(1);
            }
            cronologia = tutte; MostraPartita(); Trova<ItemsControl>("Cronologia").ItemsSource = tutte; Trova<ItemsControl>("Confronto").ItemsSource = conf;
            v["vediVuotoPartite"] = Vedi(tutte.Count == 0); v["vediPartite"] = Vedi(tutte.Count > 0); v["vediVuotoConfronto"] = Vedi(conf.Count == 0);
            v["vuotoConfronto"] = "Il confronto usa l'1% di fotogrammi più lenti, quello che senti come scatti. Servono almeno 3 partite con gli interventi e 3 senza, per ogni gioco.";
            if (Testo(stato, "fase") != "gioco")
            {
                var u = tutte.FirstOrDefault(x => Testo(x, "FpsMedi") != "–");
                v["fps"] = u == null ? "–" : Testo(u, "FpsMedi"); v["low1"] = u == null ? "–" : Testo(u, "Fps1Low"); v["notaFps"] = u == null ? "Compaiono qui dopo la prima partita." : "Ultima partita: " + Testo(u, "Titolo") + ", " + Testo(u, "Quando");
            }
        }
        void LeggiControlli()
        {
            object o = js.DeserializeObject(controlliVisti); var r = new List<RigaEsito>();
            var elenco = o is object[] ? (object[])o : new[] { o };
            foreach (var x in elenco.OfType<Dictionary<string, object>>().Where(x => Testo(x, "Obiettivo") == "")) r.Add(new RigaEsito { Nome = Testo(x, "Nome"), Testo = Testo(x, "Testo"), Esito = Testo(x, "Esito"), Apri = Testo(x, "Apri") });
            r = r.OrderBy(x => x.Esito == "attenzione" ? 0 : x.Esito == "info" ? 1 : 2).ToList(); int n = r.Count(x => x.Esito == "attenzione");
            Trova<ItemsControl>("ElencoControlli").ItemsSource = r; v["puoControllare"] = true; v["testoControlla"] = "Ricontrolla"; v["esitoControlli"] = n == 0 ? "Tutto a posto" : n == 1 ? "Una cosa da sistemare" : n + " cose da sistemare";
            string scelto = Testo(config, "cfg.obiettivo"); var nv = elenco.OfType<Dictionary<string, object>>().Where(x => Testo(x, "Obiettivo") != "" && Testo(x, "Obiettivo") == scelto).Select(x => new RigaEsito { Nome = Testo(x, "Nome"), Testo = Testo(x, "Testo"), Esito = Testo(x, "Esito") }).ToList();
            Trova<ItemsControl>("ElencoNvidia").ItemsSource = nv; v["vediNvidia"] = Vedi(nv.Count > 0);
        }
        void LeggiRegistro()
        {
            var f = Path.Combine(opz.Dati ?? "", "game-watch.log"); var t = Trova<TextBox>("TestoRegistro");
            if (opz.Demo) { if (t.Text == "") t.Text = Esempio.Registro; return; }
            if (!File.Exists(f) || File.GetLastWriteTimeUtc(f) == registroVisto) return;
            try
            {
                using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) using (var r = new StreamReader(s, Encoding.UTF8))
                { var righe = r.ReadToEnd().Split('\n'); t.Text = string.Join("\n", righe.Skip(Math.Max(0, righe.Length - 400))); }
                registroVisto = File.GetLastWriteTimeUtc(f); t.ScrollToEnd();
            }
            catch (IOException) { }
        }

        // ---------- Programmi ----------

        void LeggiConfig()
        {
            protetti = Elenco(config, "protetti").Select(p => new Regex("^" + Regex.Escape(p).Replace("\\*", ".*") + "$", RegexOptions.IgnoreCase)).ToList();
            riempio = true;
            try
            {
                foreach (var c in Discendenti(Trova<StackPanel>("PannelloImpostazioni")).Concat(Discendenti(Trova<StackPanel>("Obiettivi"))))
                {
                    string tag = c.Tag as string; if (tag == null || !tag.StartsWith("cfg:")) continue; tag = tag.Substring(4);
                    if (c is CheckBox) ((CheckBox)c).IsChecked = Acceso(config, "cfg." + tag);
                    if (c is RadioButton) { var p = tag.Split('='); ((RadioButton)c).IsChecked = Testo(config, "cfg." + p[0]) == p[1]; }
                }
                var profilo = Trova<ComboBox>("Profilo"); profilo.Items.Clear(); profilo.Items.Add(new ComboBoxItem { Content = "Nessuno", Tag = 0 }); for (int i = 1; i <= 5; i++) profilo.Items.Add(new ComboBoxItem { Content = "Profilo " + i, Tag = i });
                int n; int.TryParse(Testo(config, "cfg.potenza.profiloAfterburner"), out n); profilo.SelectedIndex = Math.Max(0, Math.Min(5, n));
                var piano = Trova<ComboBox>("Piano"); piano.Items.Clear(); piano.Items.Add(new ComboBoxItem { Content = "Non cambiarlo", Tag = "" }); piano.SelectedIndex = 0; string scelto = Testo(config, "cfg.pianoEnergia");
                foreach (var x in Righe(Voce(config, "piani"))) { piano.Items.Add(new ComboBoxItem { Content = Testo(x, "nome"), Tag = Testo(x, "id") }); if (Testo(x, "id") == scelto) piano.SelectedIndex = piano.Items.Count - 1; }
                if (!opz.Demo) Trova<CheckBox>("AvvioWindows").IsChecked = File.Exists(FileAvvio); else Trova<CheckBox>("AvvioWindows").IsChecked = true;
                string m = Testo(config, "cfg.modo"); v["spiegaModo"] = m == "osserva" ? "Misura la partita e non cambia niente." : m == "alterna" ? "Una partita con gli interventi e una senza, per confrontarle." : "Interviene a ogni partita e la misura.";
                foreach (var p in programmi) Classifica(p);
            }
            finally { riempio = false; }
            if (!string.IsNullOrEmpty(controlliVisti)) LeggiControlli();   // l'obiettivo può essere cambiato
        }
        static IEnumerable<FrameworkElement> Discendenti(DependencyObject d)
        {
            foreach (var x in LogicalTreeHelper.GetChildren(d).OfType<FrameworkElement>()) { yield return x; foreach (var y in Discendenti(x)) yield return y; }
        }
        void Classifica(RigaProgramma r)
        {
            string win = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + "\\"; Func<string, bool> in_ = k => Elenco(config, "cfg." + k).Contains(r.Chiave, StringComparer.OrdinalIgnoreCase);
            bool gioco = Testo(stato, "fase") == "gioco" && Testo(stato, "nome").Equals(r.Chiave, StringComparison.OrdinalIgnoreCase);
            r.Fisso = gioco ? "È il gioco" : string.IsNullOrEmpty(r.Percorso) || r.Percorso.StartsWith(win, StringComparison.OrdinalIgnoreCase) ? "Di Windows: non si tocca" : protetti.Any(p => p.IsMatch(r.Chiave)) ? "Protetto: non si tocca" : "";
            r.Bloccato = r.Fisso != ""; r.Scelta = in_("chiudiProgrammi") ? 2 : in_("bilanciamento.proteggi") ? 1 : 0;
        }
        KeyValuePair<string, ImageSource> Aspetto(string nome, string file)
        {
            KeyValuePair<string, ImageSource> a; if (aspetto.TryGetValue(nome, out a)) return a;
            string d = nome; ImageSource img = null;
            if (!string.IsNullOrEmpty(file) && File.Exists(file))
            {
                try { var t = FileVersionInfo.GetVersionInfo(file).FileDescription; if (!string.IsNullOrWhiteSpace(t)) d = t.Trim(); } catch (Exception) { }
                try { using (var i = System.Drawing.Icon.ExtractAssociatedIcon(file)) { img = Imaging.CreateBitmapSourceFromHIcon(i.Handle, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); img.Freeze(); } } catch (Exception) { }
            }
            return aspetto[nome] = new KeyValuePair<string, ImageSource>(d, img ?? Iniziale(d));
        }
        // Per i programmi senza icona: l'iniziale su un quadrato colorato
        static ImageSource Iniziale(string nome)
        {
            int somma = nome.Sum(c => (int)c); var colori = new[] { "#4F7CAC", "#8A63B8", "#B8635A", "#3E8E7E", "#A8803A", "#5E6AD2" };
            var testo = new FormattedText(nome.Substring(0, 1).ToUpper(It), It, FlowDirection.LeftToRight, new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal), 15, Brushes.White, 1.0);
            var d = new DrawingGroup(); using (var c = d.Open()) { c.DrawRoundedRectangle(new SolidColorBrush((Color)ColorConverter.ConvertFromString(colori[somma % colori.Length])), null, new Rect(0, 0, 24, 24), 6, 6); c.DrawText(testo, new Point(12 - testo.Width / 2, 12 - testo.Height / 2)); }
            var i = new DrawingImage(d); i.Freeze(); return i;
        }
        void LeggiProgrammi()
        {
            if (Interlocked.Exchange(ref leggendo, 1) == 1) return;
            ultimiProgrammi = DateTime.UtcNow;
            ThreadPool.QueueUserWorkItem(delegate
            {
                List<UsoProgramma> l = null;
                try { l = opz.Demo ? Esempio.Programmi() : processi.Leggi(); foreach (var u in l) lock (aspetto) Aspetto(u.Nome, u.Percorso); } catch (Exception e) { Programma.Annota(opz, "elenco programmi: " + e.Message); }
                w.Dispatcher.BeginInvoke(new Action(() => { try { if (l != null) MostraProgrammi(l); } finally { leggendo = 0; } }));
            });
        }
        void MostraProgrammi(List<UsoProgramma> l)
        {
            bool primo = programmi.Count == 0; riempio = true;
            try
            {
                var vivi = new HashSet<string>(l.Select(x => x.Nome), StringComparer.OrdinalIgnoreCase);
                for (int i = programmi.Count - 1; i >= 0; i--) if (!vivi.Contains(programmi[i].Chiave)) programmi.RemoveAt(i);
                var noti = programmi.ToDictionary(p => p.Chiave, StringComparer.OrdinalIgnoreCase);
                foreach (var u in primo ? l.OrderByDescending(x => x.RamMB).ToList() : l)
                {
                    RigaProgramma r;
                    if (!noti.TryGetValue(u.Nome, out r))
                    {
                        KeyValuePair<string, ImageSource> a; lock (aspetto) a = Aspetto(u.Nome, u.Percorso);
                        r = new RigaProgramma { Chiave = u.Nome, Percorso = u.Percorso, Descrizione = a.Key, Icona = a.Value, Dettaglio = u.Nome + (u.Processi > 1 ? " · " + u.Processi + " processi" : "") }; programmi.Add(r);
                    }
                    r.CpuN = u.Cpu; r.RamN = u.RamMB; r.Cpu = u.Cpu < .05 ? "0 %" : u.Cpu.ToString("0.0", It) + " %"; r.Ram = u.RamMB >= 1024 ? (u.RamMB / 1024).ToString("0.0", It) + " GB" : u.RamMB.ToString("0") + " MB"; Classifica(r);
                }
            }
            finally { riempio = false; }
        }
        void Filtra()
        {
            string t = Trova<TextBox>("Cerca").Text.Trim(); var vista = System.Windows.Data.CollectionViewSource.GetDefaultView(programmi);
            vista.Filter = t == "" ? (Predicate<object>)null : o => { var r = (RigaProgramma)o; return r.Descrizione.IndexOf(t, StringComparison.OrdinalIgnoreCase) >= 0 || r.Chiave.IndexOf(t, StringComparison.OrdinalIgnoreCase) >= 0; };
        }

        // ---------- Azioni ----------

        void Apri(string file) { try { Process.Start(new ProcessStartInfo(file) { UseShellExecute = true }); } catch (Exception e) { MessageBox.Show(w, "Non riesco ad aprire " + file + "\n" + e.Message, "PlayHush"); } }
        void ApriTesto(string nome, string iniziale) { var f = Path.Combine(opz.Dati, nome); if (!File.Exists(f)) { if (iniziale == null) { MessageBox.Show(w, "Il file non c'è ancora: si crea con la prima partita.", "PlayHush"); return; } File.WriteAllText(f, iniziale); } Process.Start("notepad.exe", "\"" + f + "\""); }

        void Premuto(object s, RoutedEventArgs e)
        {
            var c = e.OriginalSource as FrameworkElement; string tag = c == null ? null : c.Tag as string; if (string.IsNullOrEmpty(tag)) return;
            if (tag.StartsWith("finestra:"))
            {
                if (tag == "finestra:riduci") w.WindowState = WindowState.Minimized; else if (tag == "finestra:chiudi") w.Close(); else w.WindowState = w.WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
                return;
            }
            if (tag.StartsWith("partita:")) { partitaScelta = tag; notaSalvata = Trova<TextBox>("NotaPartita").Text.Trim(); MostraPartita(); Trova<ScrollViewer>("Partite").ScrollToTop(); return; }
            if (opz.Demo || riempio || c is ToggleButton) return;
            if (tag.StartsWith("ms-settings:")) { Apri(tag); return; }
            switch (tag)
            {
                case "ordine:pausa": ponte.Invia("pausa", null, Testo(stato, "fase") != "pausa"); break;
                case "ordine:nota": SalvaNota(); break;
                case "ordine:nonGioco": ponte.Invia("nonGioco"); break;
                case "ordine:rileggi": ponte.Invia("rileggi"); break;
                case "ordine:controlli": v["puoControllare"] = false; v["testoControlla"] = "Controllo…"; v["esitoControlli"] = "Controllo in corso"; v.Mostra(); controlliVisti = null; ponte.Controlli = ""; ponte.Invia("controlli"); break;
                case "ordine:apriConfig": ApriTesto("config.json", "{\r\n}\r\n"); break;
                case "ordine:apriRegistro": ApriTesto("game-watch.log", null); break;
                case "ordine:apriPartite": if (File.Exists(Path.Combine(opz.Dati, "partite.csv"))) Apri(Path.Combine(opz.Dati, "partite.csv")); else ApriTesto("partite.csv", null); break;
            }
        }
        // Pagine, modo e interruttori: vale il cambio di stato, che arrivi dal mouse, dalla tastiera o da uno strumento di accessibilità
        void Selezionato(object s, RoutedEventArgs e)
        {
            var i = e.OriginalSource as CheckBox;
            if (i != null && i.Tag is string && !riempio && !opz.Demo)
            {
                bool si = i.IsChecked == true; if ((string)i.Tag != "avvio") { ponte.Invia("voce", ((string)i.Tag).Substring(4), si); return; }
                try { ImpostaAvvio(si); } catch (Exception x) { MessageBox.Show(w, "Avvio automatico non cambiato: " + x.Message, "PlayHush"); }
                riempio = true; i.IsChecked = File.Exists(FileAvvio); riempio = false; return;
            }
            var c = e.OriginalSource as RadioButton; string tag = c == null || c.IsChecked != true ? null : c.Tag as string; if (tag == null) return;
            if (Pagine.Contains(tag)) { if (tag != pagina) VaiA(tag); }
            else if (tag.StartsWith("cfg:") && !riempio && !opz.Demo) ponte.Invia("voce", tag.Substring(4).Split('=')[0], tag.Split('=')[1]);
        }
        void Scelto(object s, SelectionChangedEventArgs e)
        {
            var c = e.OriginalSource as ComboBox; if (c == null || riempio || opz.Demo || !c.IsLoaded) return;
            string tag = c.Tag as string;
            if (tag != null && tag.StartsWith("cfg:")) { var x = c.SelectedItem as ComboBoxItem; if (x != null) ponte.Invia("voce", tag.Substring(4), x.Tag); return; }
            var r = c.DataContext as RigaProgramma; if (tag != "programma" || r == null || c.SelectedIndex < 0 || c.SelectedIndex == r.Scelta) return;
            int scelta = c.SelectedIndex;
            // Si aggiornano i due elenchi della configurazione: da lasciare stare, da chiudere
            foreach (var k in new[] { new { voce = "bilanciamento.proteggi", n = 1 }, new { voce = "chiudiProgrammi", n = 2 } })
            {
                var l = Elenco(config, "cfg." + k.voce); bool c0 = l.Contains(r.Chiave, StringComparer.OrdinalIgnoreCase), deve = scelta == k.n; if (c0 == deve) continue;
                if (deve) l.Add(r.Chiave); else l.RemoveAll(x => x.Equals(r.Chiave, StringComparison.OrdinalIgnoreCase));
                ponte.Invia("voce", k.voce, l.ToArray());
            }
            riempio = true; r.Scelta = scelta; riempio = false;
        }
        public void VaiA(string nome)
        {
            pagina = nome; foreach (var p in Pagine) Trova<FrameworkElement>(p).Visibility = Vedi(p == nome);
            foreach (var r in Trova<StackPanel>("Menu").Children.OfType<RadioButton>()) r.IsChecked = (string)r.Tag == nome;
            if (nome == "Programmi") { programmi.Clear(); ultimiProgrammi = DateTime.MinValue; }
            if (nome == "ControlloPC" && string.IsNullOrEmpty(controlliVisti) && !opz.Demo) { v["puoControllare"] = false; v["testoControlla"] = "Controllo…"; v["esitoControlli"] = "Controllo in corso"; ponte.Invia("controlli"); }
            Aggiorna();
        }

        // Collegamento nella cartella Esecuzione automatica: stesso nome della versione 4, così la sostituisce
        static string FileAvvio { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "PlayHush.lnk"); } }
        void ImpostaAvvio(bool acceso)
        {
            if (!acceso) { File.Delete(FileAvvio); return; }
            dynamic sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")); dynamic l = sh.CreateShortcut(FileAvvio);
            l.TargetPath = Assembly.GetExecutingAssembly().Location; l.Arguments = "--nascosto --dati \"" + opz.Dati + "\""; l.WorkingDirectory = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location); l.WindowStyle = 1; l.Description = "PlayHush"; l.Save();
        }

        // ---------- Immagini per la documentazione, con dati di esempio ----------

        void Scatta(string nome)
        {
            var radice = (FrameworkElement)w.Content; const double scala = 1.5;
            var b = new RenderTargetBitmap((int)(radice.ActualWidth * scala), (int)(radice.ActualHeight * scala), 96 * scala, 96 * scala, PixelFormats.Pbgra32);
            var d = new DrawingVisual(); using (var c = d.RenderOpen()) { var area = new Rect(0, 0, radice.ActualWidth, radice.ActualHeight); c.DrawRectangle(Pennello("Fondo"), null, area); c.DrawRectangle(new VisualBrush(radice) { Stretch = Stretch.None, ViewboxUnits = BrushMappingMode.Absolute, Viewbox = area }, null, area); }
            b.Render(d); var png = new PngBitmapEncoder(); png.Frames.Add(BitmapFrame.Create(b));
            using (var f = File.Create(Path.Combine(opz.Foto, nome + (opz.Chiaro ? "-chiaro" : "") + ".png"))) png.Save(f);
        }
        void Fotografa()
        {
            Directory.CreateDirectory(opz.Foto);
            w.WindowStartupLocation = WindowStartupLocation.Manual; w.Left = -20000; w.Top = 0; w.ShowActivated = false; w.ShowInTaskbar = false; w.Show();
            for (int i = 0; i < 60; i++) Misure();
            foreach (var p in Pagine)
            {
                VaiA(p); var fine = DateTime.UtcNow.AddMilliseconds(p == "Programmi" ? 1500 : 250);
                while (DateTime.UtcNow < fine) { w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Thread.Sleep(20); }
                w.UpdateLayout(); Scatta(p.ToLowerInvariant());
                if (p == "ControlloPC") { Trova<ScrollViewer>(p).ScrollToEnd(); w.UpdateLayout(); w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Scatta("consigli"); }
            }
            uscita = true; Application.Current.Shutdown();
        }
    }
}
