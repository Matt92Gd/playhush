using System;
using System.Collections.Generic;
using System.Web.Script.Serialization;

namespace PlayHush
{
    // Dati inventati per provare la finestra e fare le immagini della documentazione (--demo, --foto). Non toccano il PC.
    static class Esempio
    {
        static readonly JavaScriptSerializer js = new JavaScriptSerializer(); static int n;
        public const string Registro = "2026-01-10 21:02:11 GIOCO rilevato: example (78%, cartella di giochi) - modo attiva\n2026-01-10 21:02:12   Ollama: tolto llm-7b (4.7 GB di memoria video)\n2026-01-10 21:02:14   Priorità al gioco: 64 processi in background passano dopo\n2026-01-10 21:02:16   RAM libera: da 14.1 a 16.8 GB (alleggeriti 9 programmi, nessuno chiuso)\n2026-01-10 21:02:17   Scheda video: Profilo 1 attivo e verificato, limite 220 W\n2026-01-10 22:31:40 Gioco chiuso\n2026-01-10 22:32:44 Ripristino completato";

        static object Fatto(string t) { return new { Testo = t, Esito = "ok" }; }
        static object Partita(string q, string g, string m, int min, double f, double l, double s, int c) { return new { Inizio = q, Gioco = g, Titolo = Lingua.T(g), Modo = m, Minuti = min, FpsMedi = f, Fps1Low = l, ScattiAlMinuto = s, GradiMassimi = c, Freno = f > 110 ? "scheda video" : "processore",
            FrenoNome = f > 110 ? "La scheda video" : "Il processore", FrenoTesto = f > 110 ? "È lei che decide gli FPS, com'è normale nei giochi pesanti. Per averne di più scegli un DLSS più veloce, per esempio da Qualità a Bilanciato." : "La scheda video aspetta, quindi abbassare DLSS o risoluzione aiuta poco. Riduci folla, traffico e distanza visiva. Se gli FPS restano sempre sullo stesso numero, è invece un limite dentro il gioco.",
            Dettaglio = "FPS: " + f + " in media, " + l + " nell'1% più lento\nScatti: " + s.ToString(System.Globalization.CultureInfo.GetCultureInfo("it-IT")) + " al minuto, il fotogramma peggiore è durato 31 ms\nAndatura: per 8 secondi su 10 tra " + System.Math.Round(f * .86) + " e " + System.Math.Round(f * 1.08) + " FPS\nScheda video: occupata al 97%, 198 W in media su 220, massimo " + c + " °C\nMemoria: video fino a 7,9 GB, RAM libera scesa a 9,4 GB",
            Nota = min == 89 ? Lingua.T("Ombre da Alte a Medie") : "", PrimaDopo = min == 89 ? "«Ombre da Alte a Medie»: differenza troppo piccola per dire che serve. FPS da 139 a 141, 1% più lento da 104 a 104." : "" }; }
        static object Controllo(string n, string t, string e = "ok", string a = "", string o = "", string ora = "", string dopo = "") { return new { Nome = n, Testo = t, Esito = e, Apri = a, Obiettivo = o, Ora = ora, Dopo = dopo, Firma = dopo == "" ? "" : "1:0:1" }; }
        static object Consiglio(string n, string t, string e = "ok", string ora = "", string dopo = "") { return Controllo(n, t, e, "", "equilibrato", ora, dopo); }

        public static void Riempi(Ponte p)
        {
            p.Config = js.Serialize(new
            {
                cfg = new { modo = "attiva", sfondo = new { attivo = true }, obiettivo = "equilibrato", bilanciamento = new { attivo = true, limitaCore = true, proteggi = new[] { "music" } }, potenza = new { controlla = true, profiloAfterburner = 1 }, notificaFine = true, pianoEnergia = "", chiudiProgrammi = new[] { "cloudsync" }, alleggerisciRam = new[] { "browser" }, contenitoriDocker = new string[0] },
                protetti = new[] { "discord", "steam*" }, piani = new[] { new { id = "a", nome = "Bilanciato" }, new { id = "b", nome = "Prestazioni elevate" } }
            });
            p.Stato = js.Serialize(new
            {
                fase = "gioco", titolo = Lingua.T("Gioco di esempio"), nome = "example", inizio = DateTime.Now.AddMinutes(-47).ToString("s"), modo = "attiva", modoPartita = "attiva", presentMon = true, fps = 141.2, low1 = 103.8,
                fatto = new { priorita = Fatto("64 processi in background passano dopo il gioco"), processore = Fatto("Frenati adesso, su 2 core: converter"), video = Fatto("Liberati 4,7 GB di memoria video dai modelli AI"), ram = Fatto("RAM libera da 14,1 a 16,8 GB"), potenza = Fatto("Profilo 1 attivo e verificato, limite 220 W"), schermo = Fatto("Le immagini arrivano dirette allo schermo"), programmi = Fatto("Chiusi: cloudsync") }
            });
            p.Partite = js.Serialize(new
            {
                confronto = new object[] { new { Titolo = Lingua.T("Corse di esempio"), Con = 92, Senza = 86, Differenza = 7.0, Esito = "meglio in tutte le partite" }, new { Titolo = Lingua.T("Avventura di esempio"), Con = 71, Senza = 70, Differenza = 1.4, Esito = "nessuna differenza chiara" }, new { Titolo = Lingua.T("Gioco di esempio"), Con = 104, Senza = (object)null, Differenza = (object)null, Esito = "servono 3 partite per parte (ora 2 con e 0 senza)" } },
                righe = new[] { Partita("2026-01-06 21:10", "Corse di esempio", "osserva", 52, 121, 86, 1.9, 68), Partita("2026-01-07 21:32", "Corse di esempio", "attiva", 44, 124, 92, 1.1, 67), Partita("2026-01-08 18:05", "Avventura di esempio", "osserva", 73, 96, 70, .8, 70), Partita("2026-01-08 21:15", "Avventura di esempio", "attiva", 61, 97, 71, .7, 70), Partita("2026-01-09 21:40", "Gioco di esempio", "attiva", 38, 139, 104, .4, 66), Partita("2026-01-10 21:02", "Gioco di esempio", "attiva", 89, 141, 104, .5, 67) }
            });
            p.Controlli = js.Serialize(new[] {
                Controllo("Frequenza dello schermo", "È a 60 Hz ma può arrivare a 144: stai perdendo fluidità.", "attenzione", "ms-settings:display-advanced"), Controllo("Potenza della scheda video", "Limite 220 W, valore di fabbrica 220 W."), Controllo("Profilo di MSI Afterburner", "Profilo 1 attivo e verificato."),
                Controllo("Collegamento PCIe", "La scheda usa tutte le 16 linee."), Controllo("Resizable BAR", "Attivo: il processore vede tutta la memoria video."), Controllo("Memoria RAM", "2 moduli a 6000 MT/s."), Controllo("Modalità gioco di Windows", "Accesa."), Controllo("Spazio sui dischi", "Nessun disco quasi pieno."),
                Controllo("Dischi USB con giochi", "Disco di esempio (X:) si è scollegato 2 volte negli ultimi 7 giorni, l'ultima volta il 09/01 alle 21:14. Se non l'hai staccato tu, prova un'altra porta USB e un altro cavo: un gioco installato qui può bloccarsi.", "attenzione"),
                Consiglio("Sincronizzazione verticale", "Ora: disattivata. Consigliato: attivata qui e spenta nei giochi.\nInsieme a G-Sync toglie le righe orizzontali anche quando gli FPS oscillano.", "info", "disattivata", "attivata"),
                Consiglio("Modalità bassa latenza", "Ora: attivata. Consigliato: disattivata.\nSe il gioco ha NVIDIA Reflex usa quello, che lavora meglio. Senza Reflex puoi provarla nel singolo gioco.", "info", "attivata", "disattivata"),
                Consiglio("Frequenza fotogrammi massima", "Ora: 138 FPS. Va bene così.\nPoco sotto i 144 Hz dello schermo, così G-Sync lavora sempre. Se lo schermo sfarfalla nelle scene scure, conta che gli FPS restino costanti."),
                Consiglio("Gestione dell'alimentazione", "Ora: normale. Va bene così.\nLa scheda sale da sola quando serve. «Prestazioni massime» consuma di più anche a riposo."),
                Consiglio("DLSS nei giochi", "Ora: lo scegli nel gioco. Consigliato: Qualità, poi Bilanciato se gli FPS non bastano.\nÈ la voce che cambia di più gli FPS: si sceglie nel menu grafico di ogni gioco.", "info") });
        }
        public static Lettura Misura()
        {
            n++; Func<double, double, double> onda = (c, a) => c + a * Math.Sin(n / 5.0) + a * .6 * Math.Sin(n / 1.7);
            return new Lettura { Scheda = true, Gpu = Math.Min(99, onda(94, 3)), Gradi = 66, Watt = onda(198, 6), Limite = 220, VideoUsata = 7.9 + .15 * Math.Sin(n / 8.0), VideoTotale = 12, Clock = 2730, Cpu = onda(38, 7), RamUsata = 15.2 + .2 * Math.Sin(n / 9.0), RamTotale = 32 };
        }
        static UsoProgramma P(string n, double c, double r, int q = 1, string f = "C:\\Esempio\\programma.exe") { return new UsoProgramma { Nome = n, Cpu = c, RamMB = r, Processi = q, Percorso = f }; }
        public static List<UsoProgramma> Programmi()
        {
            return new List<UsoProgramma> { P("example", 31.4, 6900), P("browser", .8, 2150, 18), P("editor", .4, 940, 6), P("cloudsync", .1, 610, 2), P("discord", .6, 480, 5), P("steam", .2, 390, 3), P("music", .3, 320, 4), P("explorer", .1, 210, 1, "C:\\Windows\\explorer.exe"), P("lights", 0, 95) };
        }
    }
}
