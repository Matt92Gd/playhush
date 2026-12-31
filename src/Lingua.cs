using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace PlayHush
{
    // Motore e finestra ragionano in italiano; qui i testi diventano inglesi un attimo prima di essere mostrati o scritti nel registro.
    // Così cambiando lingua cambia tutto, anche le partite già salvate. Le frasi stanno in Inglese.txt: «italiano => inglese», con {0} {1} al posto delle parti che variano.
    public static class Lingua
    {
        class Modello { public Regex Cerca; public string Inglese; public int Peso; }
        static readonly Dictionary<string, string> frasi = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        static readonly List<Modello> modelli = new List<Modello>();
        static readonly ConcurrentDictionary<string, string> gia = new ConcurrentDictionary<string, string>();
        static readonly CultureInfo it = CultureInfo.GetCultureInfo("it-IT"), en = CultureInfo.GetCultureInfo("en-GB");
        public static readonly ConcurrentDictionary<string, bool> Mancanti = new ConcurrentDictionary<string, bool>();   // per le prove: testi rimasti com'erano
        static volatile bool inglese;
        public static bool Inglese { get { return inglese; } }
        public static CultureInfo Cultura { get { return inglese ? en : it; } }

        public static void Carica(string catalogo)
        {
            frasi.Clear(); modelli.Clear(); gia.Clear();
            foreach (var riga in catalogo.Split('\n').Select(r => r.Trim('\r', '\uFEFF')).Where(r => r.Trim() != "" && r[0] != '#'))
            {
                int i = riga.IndexOf(" => ", StringComparison.Ordinal); if (i < 0) throw new FormatException("Inglese.txt: " + riga);
                string da = riga.Substring(0, i), a = riga.Substring(i + 4);
                if (!Regex.IsMatch(da, @"\{\d\}")) { frasi[da] = a; continue; }
                string cerca = Regex.Replace(Regex.Escape(da), @"\\\{(\d)}", "(?<p$1>.*?)");
                modelli.Add(new Modello { Cerca = new Regex("^" + cerca + "$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), Inglese = a, Peso = Regex.Replace(da, @"\{\d\}", "").Length });
            }
            modelli.Sort((x, y) => y.Peso.CompareTo(x.Peso));   // prima le frasi più precise
        }
        // "it", "en", oppure vuoto per seguire la lingua di Windows
        public static void Scegli(string lingua)
        {
            bool nuovo = lingua == "en" || (lingua != "it" && CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "it");
            if (nuovo != inglese) gia.Clear(); inglese = nuovo;
        }

        public static string T(string s)
        {
            if (!inglese || string.IsNullOrEmpty(s)) return s;
            string r; if (gia.TryGetValue(s, out r)) return r;
            r = s.IndexOf('\n') >= 0 ? string.Join("\n", s.Split('\n').Select(Traduci)) : Traduci(s);
            if (gia.Count > 2000) gia.Clear(); gia[s] = r; return r;
        }
        static string Traduci(string s)
        {
            string corpo = s.Trim(); if (corpo == "") return s;
            if (!corpo.Any(char.IsLetter)) return Regex.IsMatch(corpo, @"^[-+]?\d+,\d+$") ? s.Replace(',', '.') : s;
            string testa = s.Substring(0, s.IndexOf(corpo[0])), coda = s.Substring(testa.Length + corpo.Length), t;
            if (frasi.TryGetValue(corpo, out t)) return testa + Iniziale(corpo, t) + coda;
            foreach (var m in modelli)
            {
                var x = m.Cerca.Match(corpo); if (!x.Success) continue;
                return testa + Iniziale(corpo, Regex.Replace(m.Inglese, @"\{(\d)\}", y => Traduci(x.Groups["p" + y.Groups[1].Value].Value))) + coda;
            }
            Mancanti[corpo] = true; return s;
        }
        // La stessa frase può stare all'inizio o in mezzo a un'altra: si segue la maiuscola dell'originale
        static string Iniziale(string originale, string t)
        {
            if (t == "" || !char.IsLetter(originale[0]) || !char.IsLetter(t[0]) || (t.Length > 1 && char.IsUpper(t[1]))) return t;
            return (char.IsUpper(originale[0]) ? char.ToUpperInvariant(t[0]) : char.ToLowerInvariant(t[0])) + t.Substring(1);
        }
        // Testi fissi della finestra, tradotti prima di disegnarla
        public static string Xaml(string x)
        {
            if (!inglese) return x;
            return Regex.Replace(x, "(?<=\\s)(Text|Content|ToolTip|AutomationProperties\\.Name)=\"([^\"{&][^\"]*)\"", m => m.Groups[1].Value + "=\"" + System.Security.SecurityElement.Escape(T(m.Groups[2].Value)) + "\"");
        }
    }
}
