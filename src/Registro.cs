using System;
using System.IO;
using System.Text;
using System.Threading;

namespace PlayHush
{
    // L'unico punto che scrive nel registro, per la finestra e per il motore. Una riga alla volta e senza tenere il file aperto:
    // chi lo sta leggendo, o lo sposta quando diventa troppo grande, non viene bloccato.
    public static class Registro
    {
        static readonly object uno = new object();
        static readonly UTF8Encoding utf8 = new UTF8Encoding(false);

        // Se il file è occupato per un attimo (un antivirus, un editor) si riprova, invece di perdere la riga. Torna false se è andata persa.
        public static bool Scrivi(string file, string testo)
        {
            byte[] riga = utf8.GetBytes(DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + testo + "\r\n");
            lock (uno)
            {
                for (int i = 0; ; i++)
                {
                    try
                    {
                        using (var f = new FileStream(file, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) f.Write(riga, 0, riga.Length);
                        return true;
                    }
                    catch (IOException) { }
                    catch (UnauthorizedAccessException) { }
                    if (i >= 10) return false;
                    Thread.Sleep(30);
                }
            }
        }
    }
}
