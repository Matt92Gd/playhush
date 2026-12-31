using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace PlayHush
{
    // Il programma si installa e si toglie da solo, per l'utente che lo usa: nessun permesso di amministratore, nessun servizio.
    public static class Installazione
    {
        public static string Base = "";   // solo per le prove: tutto finisce in questa cartella, con un nome a parte nel registro di Windows
        static string Speciale(Environment.SpecialFolder c, string prova) { return Base == "" ? Environment.GetFolderPath(c) : Path.Combine(Base, prova); }
        static string Nome { get { return Base == "" ? "PlayHush" : "PlayHushProva"; } }
        static string Chiave { get { return @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + Nome; } }
        public static string Dati { get { return Path.Combine(Speciale(Environment.SpecialFolder.LocalApplicationData, "Locale"), "PlayHush"); } }
        static string Cartella { get { return Path.Combine(Speciale(Environment.SpecialFolder.LocalApplicationData, "Locale"), "Programs", "PlayHush"); } }
        public static string Eseguibile { get { return Path.Combine(Cartella, "PlayHush.exe"); } }
        public static string Menu { get { return Path.Combine(Speciale(Environment.SpecialFolder.Programs, "Menu"), "PlayHush.lnk"); } }
        public static string Avvio { get { return Path.Combine(Speciale(Environment.SpecialFolder.Startup, "Avvio"), "PlayHush.lnk"); } }
        public static string Io { get { return Assembly.GetExecutingAssembly().Location; } }
        public static bool Qui { get { return string.Equals(Path.GetFullPath(Io), Eseguibile, StringComparison.OrdinalIgnoreCase); } }
        public static bool Presente { get { return File.Exists(Eseguibile); } }
        public static Version Mia { get { return Assembly.GetExecutingAssembly().GetName().Version; } }
        public static Version Installata { get { Version v; return Presente && Version.TryParse(FileVersionInfo.GetVersionInfo(Eseguibile).FileVersion, out v) ? v : new Version(0, 0); } }

        static void Via(string file) { if (File.Exists(file)) File.Delete(file); }
        static void Collegamento(string dove, string file, string argomenti)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(dove));
            dynamic sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")); dynamic l = sh.CreateShortcut(dove);
            l.TargetPath = file; l.Arguments = argomenti; l.WorkingDirectory = Path.GetDirectoryName(file); l.WindowStyle = 1; l.Description = "PlayHush"; l.Save();
        }
        // La cartella dei dati si scrive solo se non è quella normale
        public static string ArgomentiDati(string dati) { return string.Equals(dati, Dati, StringComparison.OrdinalIgnoreCase) ? "" : " --dati \"" + dati + "\""; }
        public static void ImpostaAvvio(bool acceso, string dati)
        {
            if (acceso) Collegamento(Avvio, Presente ? Eseguibile : Io, "--nascosto" + ArgomentiDati(dati)); else Via(Avvio);
        }

        // Scrive il file nuovo accanto e poi lo scambia con quello di prima, che resta da parte finché lo scambio non è riuscito.
        // Se qualcosa va storto, anche a metà, al suo posto torna la versione di prima.
        public static void Sostituisci(byte[] contenuto, string file)
        {
            string nuovo = file + ".nuovo", vecchio = file + ".vecchio";
            try
            {
                using (var s = new FileStream(nuovo, FileMode.Create, FileAccess.Write)) { s.Write(contenuto, 0, contenuto.Length); s.Flush(true); }   // davvero sul disco, non solo in memoria
                if (File.Exists(file)) File.Replace(nuovo, file, vecchio, true); else File.Move(nuovo, file);
            }
            catch
            {
                if (!File.Exists(file) && File.Exists(vecchio)) File.Move(vecchio, file);
                Pulisci(nuovo); throw;
            }
            Pulisci(vecchio);
        }
        static void Pulisci(string file) { try { Via(file); } catch (IOException) { } catch (UnauthorizedAccessException) { } }   // ancora in uso: si toglie la prossima volta

        public static void Installa(string dati)
        {
            Directory.CreateDirectory(Cartella);
            if (!Qui) Sostituisci(File.ReadAllBytes(Io), Eseguibile);
            Collegamento(Menu, Eseguibile, ArgomentiDati(dati).Trim());
            if (File.Exists(Avvio)) ImpostaAvvio(true, dati);
            using (var k = Registry.CurrentUser.CreateSubKey(Chiave))
            {
                k.SetValue("DisplayName", "PlayHush"); k.SetValue("DisplayVersion", Mia.ToString(3)); k.SetValue("Publisher", "Matt92Gd"); k.SetValue("DisplayIcon", Eseguibile);
                k.SetValue("InstallLocation", Cartella); k.SetValue("URLInfoAbout", "https://github.com/Matt92Gd/playhush");
                k.SetValue("UninstallString", "\"" + Eseguibile + "\" --disinstalla" + ArgomentiDati(dati)); k.SetValue("QuietUninstallString", "\"" + Eseguibile + "\" --disinstalla --silenzioso" + ArgomentiDati(dati));
                k.SetValue("EstimatedSize", (int)(new FileInfo(Eseguibile).Length / 1024)); k.SetValue("NoModify", 1); k.SetValue("NoRepair", 1);
            }
        }

        // Toglie solo ciò che ha messo il programma, file per file. Impostazioni e partite restano, se non si chiede altro.
        public static void Togli(string dati, bool ancheDati)
        {
            Via(Menu); Via(Avvio); Pulisci(Eseguibile + ".nuovo"); Pulisci(Eseguibile + ".vecchio"); Registry.CurrentUser.DeleteSubKeyTree(Chiave, false);
            var via = new List<string> { Strumenti.PresentMon, Strumenti.Licenza };
            if (ancheDati) via.AddRange(new[] { "config.json", "partite.csv", "memoria-giochi.json", "nvidia-prima.json", "game-watch.log", "game-watch.log.vecchio", "in-gioco.flag.illeggibile" });
            if (Directory.Exists(dati))
            {
                foreach (var f in new DirectoryInfo(dati).GetFiles().Where(f => via.Contains(f.Name, StringComparer.OrdinalIgnoreCase))) f.Delete();
                if (!Directory.EnumerateFileSystemEntries(dati).Any()) Directory.Delete(dati);
            }
            // Un programma aperto non può cancellare il proprio file: lo fa un comando nascosto, appena è chiuso
            if (Qui) Process.Start(new ProcessStartInfo("cmd.exe", "/d /c for /l %i in (1,1,30) do @(ping -n 2 127.0.0.1 >nul & del /q \"" + Eseguibile + "\" & rd \"" + Cartella + "\" & if not exist \"" + Eseguibile + "\" exit)") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetTempPath() });
            else if (Presente) { File.Delete(Eseguibile); Directory.Delete(Cartella); }
        }
    }

    // PresentMon di Intel (licenza MIT) viaggia dentro il programma e si estrae nella cartella dei dati
    public static class Strumenti
    {
        public const string PresentMon = "PresentMon-2.6.1-x64.exe", Licenza = "PresentMon-LICENSE.txt";
        public static void Estrai(string dati)
        {
            foreach (var nome in new[] { PresentMon, Licenza })
                using (var r = Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))
                {
                    var f = new FileInfo(Path.Combine(dati, nome)); if (f.Exists && f.Length == r.Length) continue;
                    using (var s = f.Create()) r.CopyTo(s);
                }
        }
    }

    // Per misurare i fotogrammi Windows chiede di far parte del gruppo «Performance Log Users». Si entra una volta sola, con la richiesta di amministratore di Windows.
    public static class Permessi
    {
        const string Gruppo = "S-1-5-32-559";
        [DllImport("netapi32.dll", CharSet = CharSet.Unicode)] static extern int NetLocalGroupGetMembers(string server, string gruppo, int livello, out IntPtr dati, int max, out int letti, out int totale, IntPtr ripresa);
        [DllImport("netapi32.dll", CharSet = CharSet.Unicode)] static extern int NetLocalGroupAddMembers(string server, string gruppo, int livello, ref IntPtr sid, int quanti);
        [DllImport("netapi32.dll")] static extern int NetApiBufferFree(IntPtr p);
        // Il nome del gruppo cambia con la lingua di Windows, il suo codice no
        static string NomeGruppo() { return new SecurityIdentifier(Gruppo).Translate(typeof(NTAccount)).Value.Split('\\').Last(); }

        // 0 = si può misurare, 1 = permesso dato ma serve un riavvio, 2 = manca
        public static int StatoFps()
        {
            using (var io = WindowsIdentity.GetCurrent())
            {
                if (io.Groups.Contains(new SecurityIdentifier(Gruppo))) return 0;
                IntPtr p; int letti, totale;
                try { if (NetLocalGroupGetMembers(null, NomeGruppo(), 0, out p, -1, out letti, out totale, IntPtr.Zero) != 0) return 2; } catch (IdentityNotMappedException) { return 2; }
                try { for (int i = 0; i < letti; i++) if (new SecurityIdentifier(Marshal.ReadIntPtr(p, i * IntPtr.Size)).Equals(io.User)) return 1; } finally { NetApiBufferFree(p); }
                return 2;
            }
        }
        // Mostra la richiesta di Windows. Falso se si risponde no
        public static bool Chiedi()
        {
            string sid; using (var io = WindowsIdentity.GetCurrent()) sid = io.User.Value;
            try { using (var p = Process.Start(new ProcessStartInfo(Installazione.Io, "--permesso-fps " + sid) { UseShellExecute = true, Verb = "runas" })) { p.WaitForExit(); return p.ExitCode == 0; } }
            catch (Win32Exception) { return false; }
        }
        // Gira con i permessi di amministratore e fa solo questo: aggiunge un utente vero a quel gruppo
        public static int Dai(string sid)
        {
            if (!Regex.IsMatch(sid, @"^S-1-(5-21|12-1)-[\d-]+$")) return 87;
            var s = new SecurityIdentifier(sid); var b = new byte[s.BinaryLength]; s.GetBinaryForm(b, 0); IntPtr p = Marshal.AllocHGlobal(b.Length);
            try { Marshal.Copy(b, 0, p, b.Length); int e = NetLocalGroupAddMembers(null, NomeGruppo(), 0, ref p, 1); return e == 1378 ? 0 : e; } finally { Marshal.FreeHGlobal(p); }
        }
    }
}
