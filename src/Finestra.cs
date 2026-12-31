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
            set { object o; if (value is string) value = Lingua.T((string)value); if (v.TryGetValue(k, out o) && Equals(o, value)) return; v[k] = value; cambiato = true; }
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
        string nome; public string Nome { get { return nome; } set { nome = Lingua.T(value); } }
        public string Valore { get { return valore; } set { Metti(ref valore, value, "Valore"); } }
        public string Unita { get { return unita; } set { Metti(ref unita, value, "Unita"); } }
        public string Sotto { get { return sotto; } set { Metti(ref sotto, Lingua.T(value), "Sotto"); } }
        public double[] Punti { get { return punti; } set { Metti(ref punti, value, "Punti"); } }
        public void Aggiungi(double percento) { storia.Add(percento); if (storia.Count > 60) storia.RemoveAt(0); Punti = storia.ToArray(); }
    }
    public class RigaEsito { string nome, testo; public string Nome { get { return nome; } set { nome = Lingua.T(value); } } public string Testo { get { return testo; } set { testo = Lingua.T(value); } } public string Bottone { get { return Lingua.T(Apri == "ordine:permessoFps" ? "Dai il permesso" : "Apri impostazione"); } } public string Esito { get; set; } public string Apri { get; set; } public bool HaApri { get { return !string.IsNullOrEmpty(Apri); } } }
    public class RigaProgramma : Osservabile
    {
        string cpu = "", ram = "", fisso = ""; int scelta; bool bloccato;
        public string Chiave, Percorso; public double CpuN, RamN;
        public string Descrizione { get; set; } public string Dettaglio { get; set; } public ImageSource Icona { get; set; }
        public string Cpu { get { return cpu; } set { Metti(ref cpu, value, "Cpu"); } }
        public string Ram { get { return ram; } set { Metti(ref ram, value, "Ram"); } }
        public string Fisso { get { return fisso; } set { Metti(ref fisso, Lingua.T(value), "Fisso"); } }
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
        public bool Intero { get; set; }   // i punti occupano tutta la larghezza, invece di un minuto di letture
        static readonly Brush Sfuma = Sfumatura();   // sotto la linea il colore svanisce verso il basso
        static Brush Sfumatura() { var b = new LinearGradientBrush(Color.FromArgb(62, 0, 0, 0), Color.FromArgb(0, 0, 0, 0), 90); b.Freeze(); return b; }
        protected override void OnRender(DrawingContext d)
        {
            var p = Punti; if (p == null || p.Length < 2 || Colore == null) return;
            double w = ActualWidth, h = ActualHeight, passo = w / (Intero ? p.Length - 1 : 59), x0 = w - passo * (p.Length - 1);
            Func<int, Point> dove = i => new Point(x0 + i * passo, h - 2 - Math.Max(0, Math.Min(100, p[i])) / 100 * (h - 5));
            var linea = new StreamGeometry(); using (var c = linea.Open()) { c.BeginFigure(dove(0), false, false); for (int i = 1; i < p.Length; i++) c.LineTo(dove(i), true, true); }
            var area = new StreamGeometry(); using (var c = area.Open()) { c.BeginFigure(new Point(x0, h), true, true); for (int i = 0; i < p.Length; i++) c.LineTo(dove(i), false, false); c.LineTo(new Point(w, h), false, false); }
            d.PushOpacityMask(Sfuma); d.DrawGeometry(Colore, null, area); d.Pop();
            d.DrawGeometry(null, new Pen(Colore, 1.4) { LineJoin = PenLineJoin.Round }, linea);
        }
    }

    // Icone del menu, nello stile del marchio: forme piene e arrotondate, con i dettagli scavati nel colore dello sfondo
    public class Segno : FrameworkElement
    {
        class Forma { public Geometry Pieno, Scavo; public double Bordo, Largo; public Forma(string p, double b, string s, double l) { Pieno = Geometry.Parse(p); Pieno.Freeze(); Scavo = Geometry.Parse(s); Scavo.Freeze(); Bordo = b; Largo = l; } }
        static readonly Dictionary<string, Forma> Forme = new Dictionary<string, Forma> {
            { "Panoramica", new Forma("M5,11.2 L12,5 L19,11.2 V19 H5 Z", 2.4, "M12,21 V15.8", 3.2) },
            { "Partite", new Forma("M7,6 H17 C20,6 21.2,8.5 21.8,12.3 C22.5,16 21.6,18.2 19.8,18.2 C17.9,18.2 17,15.2 15,15.2 H9 C7,15.2 6.1,18.2 4.2,18.2 C2.4,18.2 1.5,16 2.2,12.3 C2.8,8.5 4,6 7,6 Z", .6, "M6.2,9.8 Q8,12.2 9.8,9.8 M14.2,9.8 Q16,12.2 17.8,9.8", 1.7) },
            { "Programmi", new Forma("M4.5,5.5 h1 v1 h-1 Z M4.5,11.5 h1 v1 h-1 Z M4.5,17.5 h1 v1 h-1 Z M11,6 H20 M11,12 H20 M11,18 H20", 3.2, "", 0) },
            { "ControlloPC", new Forma("M5,5 H19 V19 H5 Z", 3, "M5.6,12.4 H8.6 L10.6,8.6 L13.4,15.8 L15.3,12.4 H18.4", 1.8) },
            { "Impostazioni", new Forma("M12,6.5 A5.5,5.5 0 1 1 11.99,6.5 Z M12,4 V20 M4,12 H20 M6.4,6.4 L17.6,17.6 M17.6,6.4 L6.4,17.6", 3.4, "M12,12 h.01", 5.6) },
            { "Registro", new Forma("M6.2,4.2 H13.6 L17.8,8.4 V19.8 H6.2 Z", 2.4, "M9,12 H15 M9,16 H13", 1.8) } };
        public static readonly DependencyProperty NomeProperty = DependencyProperty.Register("Nome", typeof(object), typeof(Segno), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
        public static readonly DependencyProperty ColoreProperty = DependencyProperty.Register("Colore", typeof(Brush), typeof(Segno), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
        public static readonly DependencyProperty SfondoProperty = DependencyProperty.Register("Sfondo", typeof(Brush), typeof(Segno), new FrameworkPropertyMetadata(null, FrameworkPropertyMetadataOptions.AffectsRender));
        public object Nome { get { return GetValue(NomeProperty); } set { SetValue(NomeProperty, value); } }
        public Brush Colore { get { return (Brush)GetValue(ColoreProperty); } set { SetValue(ColoreProperty, value); } }
        public Brush Sfondo { get { return (Brush)GetValue(SfondoProperty); } set { SetValue(SfondoProperty, value); } }
        static Pen Penna(Brush b, double l) { return new Pen(b, l) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; }
        protected override void OnRender(DrawingContext d)
        {
            Forma f; if (Colore == null || !Forme.TryGetValue(Convert.ToString(Nome), out f)) return;
            d.PushTransform(new ScaleTransform(ActualWidth / 24, ActualHeight / 24));
            d.DrawGeometry(Colore, Penna(Colore, f.Bordo), f.Pieno); if (f.Largo > 0) d.DrawGeometry(null, Penna(Sfondo, f.Largo), f.Scavo); d.Pop();
        }
    }

    public class Finestra
    {
        static CultureInfo It { get { return Lingua.Cultura; } }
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
        WF.NotifyIcon vassoio; WF.ToolStripMenuItem voceStato, vocePartita, voceControllo, voceModo, vocePausa, voceNonGioco; int avvisiPc; string iconaVista;
        readonly Dictionary<string, System.Drawing.Icon> icone = new Dictionary<string, System.Drawing.Icon>();

        readonly bool disegnataInglese = Lingua.Inglese; bool rifaccio; int passo, permessoFps; readonly Action<string, string> suAvviso;
        T Trova<T>(string nome) where T : class { return w.FindName(nome) as T; }

        public Finestra(Ponte p, Opzioni o)
        {
            ponte = p; opz = o;
            w = (Window)XamlReader.Parse(Lingua.Xaml(Programma.Risorsa("Finestra.xaml"))); w.DataContext = v;
            Tema();
            w.Icon = Immagine(64, Umore.Marchio); Trova<Image>("Logo").Source = w.Icon;
            Trova<ItemsControl>("Tessere").ItemsSource = tessere; Trova<ItemsControl>("ElencoProgrammi").ItemsSource = programmi;
            var ver = Assembly.GetExecutingAssembly().GetName().Version; v["versione"] = "Versione " + ver.ToString(3);
            v["testoControlla"] = "Controlla"; v["vediNvidia"] = v["vediApplica"] = v["vediIndietro"] = v["vediConferma"] = Visibility.Collapsed; v["vediGuida"] = Visibility.Collapsed; v["vediPagine"] = Visibility.Visible; v["vediInstalla"] = Vedi(opz.Demo || !Installazione.Qui); v["vediAvanti"] = Vedi(!opz.Demo && Installazione.Qui); MostraPermesso(opz.Demo ? 2 : Permessi.StatoFps());
            v["puoControllare"] = true; v["esitoControlli"] = "Premi Controlla per iniziare"; v["fps"] = "–"; v["low1"] = "–";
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
            suAvviso = (testo, tipo) => w.Dispatcher.BeginInvoke(new Action(() => Avvisa(testo, tipo))); ponte.Avviso += suAvviso;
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
        public void Chiudi() { orologio.Stop(); uscita = true; ponte.Avviso -= suAvviso; if (vassoio != null) { vassoio.Visible = false; vassoio.Dispose(); vassoio = null; } w.Close(); }
        // La stessa finestra in un'altra lingua: stesso posto, stessa pagina, e la nota che si stava scrivendo
        public void Continua(Finestra x)
        {
            w.WindowStartupLocation = WindowStartupLocation.Manual; var p = x.w.RestoreBounds; if (!p.IsEmpty) { w.Left = p.Left; w.Top = p.Top; w.Width = p.Width; w.Height = p.Height; }
            w.WindowState = x.w.WindowState; avvisatoNascosta = x.avvisatoNascosta; partitaScelta = x.partitaMostrata; passo = x.passo;
            CreaVassoio(); orologio.Start(); Aggiorna(); if (partitaMostrata != null && partitaMostrata == x.partitaMostrata) Trova<TextBox>("NotaPartita").Text = x.Trova<TextBox>("NotaPartita").Text;
            MostraGuida(passo); if (x.w.IsVisible) Mostra(); VaiA(x.pagina);
        }

        // A finestra chiusa restituisce a Windows la RAM usata per disegnarla e per l'avvio
        [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool SetProcessWorkingSetSize(IntPtr p, IntPtr min, IntPtr max);
        int battiti;
        void Alleggerisci() { programmi.Clear(); lock (aspetto) aspetto.Clear(); GC.Collect(); GC.WaitForPendingFinalizers(); GC.Collect(); using (var p = Process.GetCurrentProcess()) SetProcessWorkingSetSize(p.Handle, new IntPtr(-1), new IntPtr(-1)); }

        void CreaVassoio()
        {
            int lato = Math.Max(16, WF.SystemInformation.SmallIconSize.Width);
            foreach (var c in new[] { new { n = "pronto", c = Umore.Pronto }, new { n = "gioco", c = Umore.InGioco }, new { n = "fermo", c = Umore.Fermo } })
                icone[c.n] = new System.Drawing.Icon(new MemoryStream(Icona.Ico(c.c, lato)));
            vassoio = new WF.NotifyIcon { Icon = icone["pronto"], Text = "PlayHush", ContextMenuStrip = CreaMenu(), Visible = true };
            vassoio.MouseClick += (s, e) => { if (e.Button == WF.MouseButtons.Left) Mostra(); };
            vassoio.BalloonTipClicked += delegate { Mostra(); };
        }
        static WF.ToolStripMenuItem VoceMenu(string testo, Action fai) { var x = new WF.ToolStripMenuItem(Lingua.T(testo)) { Padding = new WF.Padding(0, 4, 0, 4) }; if (fai != null) x.Click += delegate { fai(); }; return x; }
        WF.ContextMenuStrip CreaMenu()
        {
            var m = new WF.ContextMenuStrip { ShowImageMargin = false, Font = new System.Drawing.Font("Segoe UI", 9.5f), Padding = new WF.Padding(2, 5, 2, 5) };
            voceStato = VoceMenu("Avvio in corso", null); voceStato.Enabled = false;
            vocePartita = VoceMenu("Ultima partita", () => { partitaScelta = null; Mostra(); VaiA("Partite"); if (cronologia.Count > 0) MostraPartita(); Trova<ScrollViewer>("Partite").ScrollToTop(); });
            voceControllo = VoceMenu("Controllo PC", () => { Mostra(); VaiA("ControlloPC"); });
            voceModo = VoceMenu("Modo", null); foreach (var x in new[] { "Attiva", "Osserva", "Alterna" }) { string modo = x.ToLowerInvariant(); var voce = VoceMenu(x, () => ponte.Invia("voce", "modo", modo)); voce.Tag = modo; voceModo.DropDownItems.Add(voce); }
            vocePausa = VoceMenu("Pausa", () => { if (Testo(stato, "fase") == "pausa") ponte.Invia("pausa", null, false); });
            voceNonGioco = VoceMenu("Non è un gioco", () => ponte.Invia("nonGioco"));
            m.Items.AddRange(new WF.ToolStripItem[] { voceStato, new WF.ToolStripSeparator(), VoceMenu("Apri", Mostra), vocePartita, voceControllo, new WF.ToolStripSeparator(), voceModo, vocePausa, voceNonGioco, new WF.ToolStripSeparator(), VoceMenu("Esci", () => { voceStato.Text = Lingua.T("Rimetto tutto a posto…"); ponte.Invia("esci"); }) });
            var tendina = (WF.ToolStripDropDownMenu)voceModo.DropDown; tendina.ShowImageMargin = false; tendina.ShowCheckMargin = true; tendina.Font = m.Font; AspettoMenu.Arrotonda(m); AspettoMenu.Arrotonda(tendina);
            m.Opening += delegate { AggiornaMenu(); m.Renderer = tendina.Renderer = new AspettoMenu(LeggiScuro()); if (vocePausa.HasDropDownItems) vocePausa.DropDown.Renderer = m.Renderer; };
            return m;
        }
        void AggiornaMenu()
        {
            string f = Testo(stato, "fase"), modo = Testo(stato, "modo"); bool regolabile = f != "" && f != "errore", ferma = f == "pausa";
            voceStato.Text = Lingua.T(Riassunto()).Replace("&", "&&");
            vocePartita.Visible = cronologia.Count > 0; voceNonGioco.Visible = f == "gioco"; voceModo.Enabled = vocePausa.Enabled = regolabile;
            voceControllo.Text = Lingua.T(avvisiPc == 0 ? "Controllo PC" : avvisiPc == 1 ? "Controllo PC: un avviso" : "Controllo PC: " + avvisiPc + " avvisi");
            foreach (WF.ToolStripMenuItem x in voceModo.DropDownItems) x.Checked = (string)x.Tag == modo;
            // In pausa la voce diventa «Riprendi» e basta; altrimenti chiede per quanto
            vocePausa.Text = Lingua.T(ferma ? "Riprendi" : "Pausa");
            if (ferma == vocePausa.HasDropDownItems)
            {
                vocePausa.DropDownItems.Clear(); if (ferma) return;
                vocePausa.DropDownItems.Add(VoceMenu("Per un'ora", () => ponte.Invia("pausa", "60", true))); vocePausa.DropDownItems.Add(VoceMenu("Finché non riprendo", () => ponte.Invia("pausa", null, true)));
                var t = (WF.ToolStripDropDownMenu)vocePausa.DropDown; t.ShowImageMargin = false; t.Font = voceModo.DropDown.Font; if (!pausaTonda) { pausaTonda = true; AspettoMenu.Arrotonda(t); }
            }
        }
        bool pausaTonda;
        void Avvisa(string testo, string tipo) { if (vassoio != null) vassoio.ShowBalloonTip(8000, "PlayHush", Lingua.T(testo), tipo == "Warning" ? WF.ToolTipIcon.Warning : WF.ToolTipIcon.Info); }

        // ---------- Aspetto ----------

        bool LeggiScuro()
        {
            object chiaro = Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 0);
            return opz.Demo ? !opz.Chiaro : !(chiaro is int && (int)chiaro == 1);
        }
        void Tema()
        {
            scuro = LeggiScuro();
            var c = scuro
                ? new[] { "Fondo", "#101116", "Piano", "#17181E", "Rialzo", "#22232B", "Bordo", "#2B2C33", "Testo", "#F1EBDF", "Tenue", "#A5A199", "Accento", "#E8A36B", "SuAccento", "#2A1608", "Avviso", "#F2857A" }
                : new[] { "Fondo", "#F8F5EF", "Piano", "#FFFFFF", "Rialzo", "#EDE8DE", "Bordo", "#DFD8CB", "Testo", "#1B1A1F", "Tenue", "#686259", "Accento", "#96501F", "SuAccento", "#FFFFFF", "Avviso", "#B3382C" };
            for (int i = 0; i < c.Length; i += 2) { var b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(c[i + 1])); b.Freeze(); w.Resources[c[i]] = b; }
            statoVisto = null;
        }
        [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int l);
        void ColoreBarra() { var h = new WindowInteropHelper(w).Handle; if (h == IntPtr.Zero) return; int s = scuro ? 1 : 0; DwmSetWindowAttribute(h, 20, ref s, 4); }
        Brush Pennello(string nome) { return (Brush)w.Resources[nome]; }
        static Visibility Vedi(bool si) { return si ? Visibility.Visible : Visibility.Collapsed; }
        static ImageSource Immagine(int lato, Umore c)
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
            if (ponte.Config != configVista && ponte.Config != "") { configVista = ponte.Config; config = js.Deserialize<Dictionary<string, object>>(configVista); if (!opz.Demo && disegnataInglese != Lingua.Inglese && !rifaccio) { rifaccio = true; w.Dispatcher.BeginInvoke(new Action(() => Programma.Ridisegna(ponte, opz))); return; } LeggiConfig(); nuovo = true; }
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
                case "gioco": string fps = Numero(Testo(stato, "fps"), 0); return "In gioco: " + Testo(stato, "titolo") + (fps == "" ? "" : ", " + fps + " FPS");
                case "pausa": string fino = Testo(stato, "pausaFino"); return fino == "" ? "In pausa" : "In pausa fino alle " + fino;
                case "attesa": return "Gioco chiuso, tra poco rimetto tutto a posto";
                case "errore": return "Impostazioni da correggere";
                case "pronto": return "Pronto";
                default: return "Avvio in corso";
            }
        }
        void AggiornaVassoio()
        {
            if (vassoio == null) return;
            string f = Testo(stato, "fase"), i = f == "gioco" ? "gioco" : f == "pausa" || f == "errore" ? "fermo" : "pronto", t = Lingua.T(Riassunto());
            if (i != iconaVista) { iconaVista = i; vassoio.Icon = icone[i]; }
            AggiornaMenu(); t = "PlayHush - " + t; vassoio.Text = t.Length > 63 ? t.Substring(0, 63) : t;
        }

        void Panoramica(bool nuovo)
        {
            string f = Testo(stato, "fase"); bool gioca = f == "gioco", osserva = Testo(stato, "modoPartita") == "osserva";
            if (inPartita != (gioca && !opz.Demo)) { inPartita = gioca && !opz.Demo; BottoneControlla(); }
            v["coloreStato"] = Pennello(gioca ? "Accento" : f == "errore" ? "Avviso" : "Tenue");
            DateTime inizio; string durata = "";
            if (gioca && DateTime.TryParse(Testo(stato, "inizio"), CultureInfo.InvariantCulture, DateTimeStyles.None, out inizio)) { var t = DateTime.Now - inizio; durata = t.TotalMinutes < 1 ? " da adesso" : " da " + (t.TotalHours >= 1 ? (int)t.TotalHours + " h " + t.Minutes + " min" : (int)t.TotalMinutes + " min"); }
            v["etichetta"] = gioca ? (osserva ? "Osservo senza intervenire" : "Silenzio attivo") + durata : f == "pausa" ? "In pausa" : f == "attesa" ? "Partita finita" : f == "errore" ? "Serve una correzione" : f == "" ? "Avvio in corso" : "Attivo in background";
            v["titolo"] = gioca ? Testo(stato, "titolo") : f == "pausa" ? "Non sto intervenendo" : f == "attesa" ? "Rimetto tutto com'era" : f == "errore" ? "Impostazioni non valide" : f == "" ? "Un momento…" : "Pronto a giocare";
            string sotto = "Avvia un gioco: lo riconosco da solo e gli lascio il PC.";
            if (f == "pausa") sotto = "I giochi non vengono riconosciuti finché non riprendi.";
            else if (f == "attesa") sotto = "Aspetto un momento, nel caso riapri il gioco.";
            else if (f == "errore") sotto = Testo(stato, "guasto");
            v["sotto"] = gioca ? "" : sotto; v["vediSotto"] = Vedi(!gioca);
            v["vediNonGioco"] = Vedi(gioca); v["vediGuasto"] = Vedi(f == "errore"); v["vediPausa"] = Vedi(f != "errore" && f != ""); v["testoPausa"] = f == "pausa" ? "Riprendi" : "Pausa";
            v["modo"] = NomeModo(Testo(stato, "modo")); v["puoNvidia"] = !gioca || opz.Demo;
            if (gioca)
            {
                string fps = Numero(Testo(stato, "fps"), 0); v["fps"] = fps == "" ? "–" : fps; string low = Numero(Testo(stato, "low1"), 0); v["low1"] = low == "" ? "–" : low;
                v["notaFps"] = !Acceso(stato, "presentMon") ? "PresentMon non trovato: gli FPS non si possono misurare." : permessoFps != 0 && !opz.Demo ? "Per misurare gli FPS serve un permesso di Windows: dallo in Controllo PC." : fps == "" ? "La prima misura arriva dopo un paio di minuti." : "Ultimo campione di un minuto. Si ripete ogni cinque.";
            }
            v["vediFps"] = Vedi(gioca || (string)v["fps"] != "–"); v["vediOnda"] = Vedi(!gioca && onda != null);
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
            titoloMostrato = Testo(r, "Titolo"); v["partitaTitolo"] = titoloMostrato; v["partitaQuando"] = Testo(r, "Quando") + " · " + Testo(r, "Minuti") + (Testo(r, "Minuti") == "1" ? " minuto · " : " minuti · ") + (Testo(r, "Modo") == "osserva" ? "senza interventi" : "con interventi");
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
        string titoloMostrato;   // per il link a PCGamingWiki: parte solo con un clic
        double[] onda;
        // FPS medi delle ultime partite allo stesso gioco. L'altezza copre almeno il 30% della media: due FPS di differenza non devono sembrare un crollo.
        void LeggiOnda(List<Dictionary<string, object>> tutte)
        {
            onda = null; var u = tutte.FirstOrDefault(x => Testo(x, "FpsMedi") != "–"); if (u == null) return;
            var f = tutte.Where(x => Testo(x, "Titolo") == Testo(u, "Titolo") && Testo(x, "FpsMedi") != "–").Take(12).Select(x => double.Parse(Testo(x, "FpsMedi"), It)).Reverse().ToArray(); if (f.Length < 3) return;
            double min = f.Min(), max = f.Max(), campo = Math.Max(max - min, f.Average() * .3), centro = (min + max) / 2;
            onda = f.Select(x => 55 + (x - centro) / campo * 80).ToArray(); v["onda"] = onda;
            v["notaOnda"] = "FPS medi, ultime " + f.Length + " partite a " + Testo(u, "Titolo") + ": da " + min.ToString("0", It) + " a " + max.ToString("0", It);
        }
        void LeggiPartite()
        {
            var d = js.Deserialize<Dictionary<string, object>>(partiteViste); var tutte = Righe(Voce(d, "righe")); tutte.Reverse();
            foreach (var r in tutte)
            {
                DateTime q; r["Quando"] = DateTime.TryParse(Testo(r, "Inizio"), CultureInfo.InvariantCulture, DateTimeStyles.None, out q) ? q.ToString("d MMM, HH:mm", It) : Testo(r, "Inizio");
                r["Interventi"] = Lingua.T(Testo(r, "Modo") == "osserva" ? "Senza" : "Con"); if (Testo(r, "Titolo") == "") r["Titolo"] = Testo(r, "Gioco");
                foreach (var k in new[] { "Minuti", "FpsMedi", "Fps1Low" }) { string n = Numero(Testo(r, k), 0); r[k] = n == "" ? "–" : n; }
                string s = Numero(Testo(r, "ScattiAlMinuto"), 1); r["ScattiAlMinuto"] = s == "" ? "–" : s;
                string f = Testo(r, "Freno"); if (Testo(r, "FrenoNome") == "Forse il processore") f = "processore"; r["FrenoBreve"] = f == "" ? "–" : f == "misto" ? Lingua.T("Nessuno") : f.StartsWith("limite ") ? Lingua.T("Limite " + f.Split(' ')[1]) : Lingua.T(char.ToUpper(f[0]) + f.Substring(1)) + (Testo(r, "FrenoNome").StartsWith("Forse") ? "?" : "");
                r["Tag"] = "partita:" + Testo(r, "Inizio") + "|" + Testo(r, "Gioco"); r["NomeRiga"] = Testo(r, "Titolo") + ", " + Testo(r, "Quando");
            }
            var conf = Righe(Voce(d, "confronto"));
            foreach (var r in conf)
            {
                string diff = Numero(Testo(r, "Differenza"), 1); r["Diff"] = diff == "" ? "" : (diff.StartsWith("-") ? "" : "+") + diff + " %";
                foreach (var k in new[] { "Con", "Senza" }) { string n = Numero(Testo(r, k), 0); r[k] = n == "" ? "–" : n + " FPS"; }
                string e = Testo(r, "Esito"); if (e != "") r["Esito"] = Lingua.T(char.ToUpper(e[0]) + e.Substring(1));
            }
            cronologia = tutte; LeggiOnda(tutte); MostraPartita(); Trova<ItemsControl>("Cronologia").ItemsSource = tutte; Trova<ItemsControl>("Confronto").ItemsSource = conf;
            v["vediVuotoPartite"] = Vedi(tutte.Count == 0); v["vediPartite"] = Vedi(tutte.Count > 0); v["vediVuotoConfronto"] = Vedi(conf.Count == 0);
            v["vuotoConfronto"] = "Il confronto usa l'1% di fotogrammi più lenti, quello che senti come scatti. Servono almeno 3 partite con gli interventi e 3 senza, per ogni gioco.";
            if (Testo(stato, "fase") != "gioco")
            {
                var u = tutte.FirstOrDefault(x => Testo(x, "FpsMedi") != "–");
                v["fps"] = u == null ? "–" : Testo(u, "FpsMedi"); v["low1"] = u == null ? "–" : Testo(u, "Fps1Low"); v["notaFps"] = u == null ? "Compaiono qui dopo la prima partita." : "Ultima partita: " + Testo(u, "Titolo") + ", " + Testo(u, "Quando");
            }
        }
        // In partita Controllo PC non parte: legge driver, nvidia-smi e registro eventi, e intanto il motore non ascolta la vedetta
        bool inPartita, controllando;
        void BottoneControlla()
        {
            bool visti = !string.IsNullOrEmpty(controlliVisti);
            if (inPartita) { v["puoControllare"] = false; v["testoControlla"] = "A partita finita"; if (!visti) v["esitoControlli"] = "In partita il controllo non parte, per non disturbare il gioco"; }
            else if (controllando) { v["puoControllare"] = false; v["testoControlla"] = "Controllo…"; v["esitoControlli"] = "Controllo in corso"; }
            else { v["puoControllare"] = true; v["testoControlla"] = visti ? "Ricontrolla" : "Controlla"; if (!visti) v["esitoControlli"] = "Premi Controlla per iniziare"; }
        }
        void LeggiControlli()
        {
            object o = js.DeserializeObject(controlliVisti); var r = new List<RigaEsito>();
            var elenco = o is object[] ? (object[])o : new[] { o };
            foreach (var x in elenco.OfType<Dictionary<string, object>>().Where(x => Testo(x, "Obiettivo") == "")) r.Add(new RigaEsito { Nome = Testo(x, "Nome"), Testo = Testo(x, "Testo"), Esito = Testo(x, "Esito"), Apri = Testo(x, "Apri") });
            r = r.OrderBy(x => x.Esito == "attenzione" ? 0 : x.Esito == "info" ? 1 : 2).ToList(); int n = r.Count(x => x.Esito == "attenzione"); avvisiPc = n;
            Trova<ItemsControl>("ElencoControlli").ItemsSource = r; v["esitoControlli"] = n == 0 ? "Tutto a posto" : n == 1 ? "Una cosa da sistemare" : n + " cose da sistemare"; controllando = false; BottoneControlla();
            string scelto = Testo(config, "cfg.obiettivo"); var nv = elenco.OfType<Dictionary<string, object>>().Where(x => Testo(x, "Obiettivo") != "" && Testo(x, "Obiettivo") == scelto).Select(x => new RigaEsito { Nome = Testo(x, "Nome"), Testo = Testo(x, "Testo"), Esito = Testo(x, "Esito") }).ToList();
            Trova<ItemsControl>("ElencoNvidia").ItemsSource = nv; v["vediNvidia"] = Vedi(nv.Count > 0);
            MostraNvidia(elenco.OfType<Dictionary<string, object>>().ToList(), scelto);
        }

        // ---------- Applicare i consigli NVIDIA: prima si vede cosa cambia, poi si conferma ----------

        List<Dictionary<string, object>> daApplicare = new List<Dictionary<string, object>>(), daRimettere = new List<Dictionary<string, object>>(); string obiettivoVisto, esitoVecchio, inConferma;
        static string QuanteVoci(int n, string una, string tante) { return n == 1 ? una : tante.Replace("#", n.ToString()); }
        string NomeObiettivo { get { return obiettivoVisto == "fps" ? "Massimi FPS" : obiettivoVisto == "qualita" ? "Qualità" : "Equilibrato"; } }
        void MostraNvidia(List<Dictionary<string, object>> tutti, string scelto)
        {
            if (scelto != obiettivoVisto) { if (obiettivoVisto != null) esitoVecchio = controlliVisti; obiettivoVisto = scelto; }
            daApplicare = tutti.Where(x => Testo(x, "Obiettivo") == scelto && Testo(x, "Firma") != "").ToList(); daRimettere = tutti.Where(x => Testo(x, "Obiettivo") == "indietro").ToList();
            var fatto = controlliVisti == esitoVecchio ? null : tutti.FirstOrDefault(x => Testo(x, "Obiettivo") == "esito");
            v["notaNvidia"] = fatto != null ? Testo(fatto, "Testo") : daApplicare.Count == 0 ? "Le voci che posso cambiare per «" + NomeObiettivo + "» sono già a posto." : QuanteVoci(daApplicare.Count, "Per «" + NomeObiettivo + "» c'è una voce che posso cambiare io.", "Per «" + NomeObiettivo + "» ci sono # voci che posso cambiare io.");
            v["vediApplica"] = Vedi(daApplicare.Count > 0); v["vediIndietro"] = Vedi(daRimettere.Count > 0); ChiudiConferma();
        }
        void ApriConferma(string cosa)
        {
            var l = cosa == "indietro" ? daRimettere : daApplicare; if (l.Count == 0) return;
            inConferma = cosa; v["titoloConferma"] = cosa == "indietro" ? "Torno alle impostazioni di prima?" : QuanteVoci(l.Count, "Cambio questa voce?", "Cambio queste # voci?");
            Trova<ItemsControl>("ElencoCambi").ItemsSource = l.Select(x => new { Nome = Lingua.T(Testo(x, "Nome")), Ora = Lingua.T(Testo(x, "Ora")), Dopo = Lingua.T(Testo(x, "Dopo")) }).ToList();
            v["notaConferma"] = "Vale per tutti i giochi senza un'impostazione propria. " + (cosa == "indietro" ? "" : "I valori di adesso restano salvati per tornare indietro. ") + "Il DLSS non lo tocco.";
            v["vediConferma"] = Visibility.Visible; v.Mostra(); w.UpdateLayout(); Trova<Border>("Conferma").BringIntoView();
        }
        void ChiudiConferma() { inConferma = null; v["vediConferma"] = Visibility.Collapsed; }
        void ConfermaNvidia()
        {
            if (inConferma == null) return;
            string cosa = inConferma, firme = string.Join("|", (cosa == "indietro" ? daRimettere : daApplicare).Select(x => Testo(x, "Firma")));
            ChiudiConferma(); v["vediApplica"] = v["vediIndietro"] = Visibility.Collapsed; v["notaNvidia"] = "Un momento…"; v.Mostra();
            controlliVisti = null; ponte.Controlli = ""; ponte.Invia("nvidia", cosa == "indietro" ? cosa : obiettivoVisto, firme);
        }
        void LeggiRegistro()
        {
            var f = Path.Combine(opz.Dati ?? "", "game-watch.log"); var t = Trova<TextBox>("TestoRegistro");
            if (opz.Demo) { if (t.Text == "") t.Text = string.Join("\n", Esempio.Registro.Split('\n').Select(x => x.Substring(0, 20) + Lingua.T(x.Substring(20)))); return; }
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
                foreach (var c in Discendenti(Trova<StackPanel>("PannelloImpostazioni")).Concat(Discendenti(Trova<Grid>("Guida"))).Concat(Discendenti(Trova<StackPanel>("Obiettivi"))))
                {
                    string tag = c.Tag as string; if (tag == null || !tag.StartsWith("cfg:")) continue; tag = tag.Substring(4);
                    if (c is CheckBox) ((CheckBox)c).IsChecked = Acceso(config, "cfg." + tag);
                    if (c is RadioButton) { var p = tag.Split('='); ((RadioButton)c).IsChecked = p[0] == "lingua" ? (p[1] == "en") == Lingua.Inglese : Testo(config, "cfg." + p[0]) == p[1]; }
                }
                var profilo = Trova<ComboBox>("Profilo"); profilo.Items.Clear(); profilo.Items.Add(new ComboBoxItem { Content = Lingua.T("Nessuno"), Tag = 0 }); for (int i = 1; i <= 5; i++) profilo.Items.Add(new ComboBoxItem { Content = Lingua.T("Profilo " + i), Tag = i });
                int n; int.TryParse(Testo(config, "cfg.potenza.profiloAfterburner"), out n); profilo.SelectedIndex = Math.Max(0, Math.Min(5, n));
                var piano = Trova<ComboBox>("Piano"); piano.Items.Clear(); piano.Items.Add(new ComboBoxItem { Content = Lingua.T("Non cambiarlo"), Tag = "" }); piano.SelectedIndex = 0; string scelto = Testo(config, "cfg.pianoEnergia");
                foreach (var x in Righe(Voce(config, "piani"))) { piano.Items.Add(new ComboBoxItem { Content = Testo(x, "nome"), Tag = Testo(x, "id") }); if (Testo(x, "id") == scelto) piano.SelectedIndex = piano.Items.Count - 1; }
                MostraAvvio();
                string m = Testo(config, "cfg.modo"); v["spiegaModo"] = m == "osserva" ? "Misura la partita e non cambia niente." : m == "alterna" ? "Una partita con gli interventi e una senza, per confrontarle." : "Interviene a ogni partita e la misura.";
                foreach (var p in programmi) Classifica(p);
            }
            finally { riempio = false; }
            if (passo == 0 && Equals(Voce(config, "cfg.guidaVista"), false)) MostraGuida(Math.Max(1, opz.Passo));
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
                        r = new RigaProgramma { Chiave = u.Nome, Percorso = u.Percorso, Descrizione = a.Key, Icona = a.Value, Dettaglio = u.Nome + (u.Processi > 1 ? " · " + u.Processi + Lingua.T(" processi") : "") }; programmi.Add(r);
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

        void Dillo(string testo) { MessageBox.Show(w, Lingua.T(testo), "PlayHush"); }
        void MostraAvvio() { bool si = opz.Demo || File.Exists(Installazione.Avvio); Trova<CheckBox>("AvvioWindows").IsChecked = si; Trova<CheckBox>("AvvioGuida").IsChecked = si; }
        void MostraPermesso(int s)
        {
            permessoFps = s; v["vediPermesso"] = Vedi(s == 2);
            v["statoPermesso"] = s == 0 ? "Pronta: a ogni partita vedrai FPS e scatti." : s == 1 ? "Permesso dato: riavvia il PC per usarlo." : "Windows chiede un permesso per leggere i fotogrammi. Si dà una volta sola e vale dopo un riavvio.";
        }
        void ChiediPermesso()
        {
            v["vediPermesso"] = Visibility.Collapsed; v.Mostra();
            ThreadPool.QueueUserWorkItem(delegate { Permessi.Chiedi(); int s = Permessi.StatoFps(); w.Dispatcher.BeginInvoke(new Action(() => { MostraPermesso(s); v.Mostra(); if (!string.IsNullOrEmpty(controlliVisti) && !inPartita) ponte.Invia("controlli"); })); });
        }

        // ---------- Guida iniziale e installazione ----------

        void MostraGuida(int n)
        {
            passo = n; v["vediGuida"] = Vedi(n > 0); v["vediPagine"] = Vedi(n == 0); v["passoGuida"] = "Passo " + n + " di 3";
            for (int i = 1; i <= 3; i++) v["vediGuida" + i] = Vedi(n == i);
            v.Mostra();
        }
        void InstallaOra()
        {
            if (Testo(stato, "fase") == "gioco") { Dillo("Stai giocando. Chiudi il gioco, aspetta un minuto e riprova."); return; }
            try
            {
                Installazione.Installa(opz.Dati);
                Process.Start(Installazione.Eseguibile, "--dopo " + Process.GetCurrentProcess().Id + " --passo 2" + Installazione.ArgomentiDati(opz.Dati)); ponte.Invia("esci");
            }
            catch (Exception e) { Dillo("Installazione non riuscita: " + e.Message); }
        }

        void Apri(string file) { try { Process.Start(new ProcessStartInfo(file) { UseShellExecute = true }); } catch (Exception e) { Dillo("Non riesco ad aprire " + file + "\n" + e.Message); } }
        void ApriTesto(string nome, string iniziale) { var f = Path.Combine(opz.Dati, nome); if (!File.Exists(f)) { if (iniziale == null) { Dillo("Il file non c'è ancora: si crea con la prima partita."); return; } File.WriteAllText(f, iniziale); } Process.Start("notepad.exe", "\"" + f + "\""); }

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
                case "ordine:controlli": if (inPartita) break; controllando = true; controlliVisti = null; ponte.Controlli = ""; BottoneControlla(); v.Mostra(); ponte.Invia("controlli"); break;
                case "ordine:permessoFps": ChiediPermesso(); break;
                case "guida:installa": InstallaOra(); break;
                case "guida:avanti": MostraGuida(passo + 1); break;
                case "guida:indietro": MostraGuida(passo - 1); break;
                case "guida:rivedi": MostraGuida(1); break;
                case "guida:fine": MostraGuida(0); ponte.Invia("voce", "guidaVista", true); break;
                case "nvidia:applica": ApriConferma("applica"); break;
                case "nvidia:indietro": ApriConferma("indietro"); break;
                case "nvidia:annulla": ChiudiConferma(); v.Mostra(); break;
                case "nvidia:conferma": ConfermaNvidia(); break;
                case "ordine:apriConfig": ApriTesto("config.json", "{\r\n}\r\n"); break;
                case "ordine:apriRegistro": ApriTesto("game-watch.log", null); break;
                case "ordine:wiki": if (!string.IsNullOrEmpty(titoloMostrato)) Apri("https://www.pcgamingwiki.com/w/index.php?search=" + Uri.EscapeDataString(titoloMostrato)); break;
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
                try { Installazione.ImpostaAvvio(si, opz.Dati); } catch (Exception x) { Dillo("Avvio automatico non cambiato: " + x.Message); }
                riempio = true; MostraAvvio(); riempio = false; return;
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
            // I due elenchi (da lasciare stare, da chiudere) li cambia il motore, partendo dalla configurazione vera: la copia che ha la finestra
            // può essere vecchia di un paio di secondi, e due scelte veloci si cancellerebbero a vicenda
            ponte.Invia("programma", r.Chiave, scelta);
            riempio = true; r.Scelta = scelta; riempio = false;
        }
        public void VaiA(string nome)
        {
            pagina = nome; foreach (var p in Pagine) Trova<FrameworkElement>(p).Visibility = Vedi(p == nome);
            foreach (var r in Trova<StackPanel>("Menu").Children.OfType<RadioButton>()) r.IsChecked = (string)r.Tag == nome;
            if (nome == "Programmi") { programmi.Clear(); ultimiProgrammi = DateTime.MinValue; }
            if (nome == "ControlloPC" && !opz.Demo) { if (string.IsNullOrEmpty(controlliVisti) && !inPartita) { controllando = true; ponte.Invia("controlli"); } BottoneControlla(); }
            Aggiorna();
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
        void FotoMenu()
        {
            using (var m = CreaMenu())
            {
                AggiornaMenu(); var aspetto = new AspettoMenu(LeggiScuro()); int i = 0;
                foreach (var x in new WF.ToolStripDropDown[] { m, voceModo.DropDown, vocePausa.DropDown })
                {
                    x.Renderer = aspetto; x.CreateControl(); x.PerformLayout(); x.Size = x.GetPreferredSize(System.Drawing.Size.Empty);
                    using (var b = new System.Drawing.Bitmap(x.Width, x.Height)) { x.DrawToBitmap(b, new System.Drawing.Rectangle(0, 0, b.Width, b.Height)); b.Save(Path.Combine(opz.Foto, "menu" + (i++ == 0 ? "" : i.ToString()) + (opz.Chiaro ? "-chiaro" : "") + ".png")); }
                }
            }
        }
        // Un errore a metà non deve lasciare il programma aperto e invisibile: esce comunque, e l'errore va a chi l'ha avviato
        void Fotografa()
        {
            try { FaiFoto(); } catch (Exception e) { Console.Error.WriteLine("foto: " + e.Message); } finally { uscita = true; Application.Current.Shutdown(); }
        }
        void FaiFoto()
        {
            Directory.CreateDirectory(opz.Foto);
            w.WindowStartupLocation = WindowStartupLocation.Manual; w.Left = -20000; w.Top = 0; w.ShowActivated = false; w.ShowInTaskbar = false; w.Show();
            for (int i = 0; i < 60; i++) Misure();
            foreach (var p in Pagine)
            {
                VaiA(p); var fine = DateTime.UtcNow.AddMilliseconds(p == "Programmi" ? 1500 : 250);
                while (DateTime.UtcNow < fine) { w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Thread.Sleep(20); }
                w.UpdateLayout(); Scatta(p.ToLowerInvariant());
                if (p == "ControlloPC") { Trova<ScrollViewer>(p).ScrollToEnd(); w.UpdateLayout(); w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Scatta("consigli"); ApriConferma("applica"); Trova<ScrollViewer>(p).ScrollToEnd(); w.UpdateLayout(); w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Scatta("conferma"); }
            }
            for (int i = 1; i <= 3; i++) { MostraGuida(i); w.UpdateLayout(); w.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.ApplicationIdle); Scatta("guida" + i); }
            FotoMenu();
            // Per le prove: i testi che in inglese sono rimasti com'erano. Un file per tema: i due temi si fotografano insieme, nella stessa cartella
            if (Lingua.Inglese) File.WriteAllLines(Path.Combine(opz.Foto, "mancanti" + (opz.Chiaro ? "-chiaro" : "") + ".txt"), Lingua.Mancanti.Keys);
        }
    }
}
