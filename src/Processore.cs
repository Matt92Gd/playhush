using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace PlayHush
{
    // Un core come lo descrive Windows: i suoi thread (un bit ciascuno), la classe (più alta = più veloce) e i MB della cache L3 che usa
    public class Nucleo { public long Maschera { get; set; } public int Classe { get; set; } public int L3 { get; set; } }

    // Com'è fatto il processore, chiesto a Windows. Serve a scegliere su quali core spostare chi disturba: si legge e basta.
    public static class Processore
    {
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetLogicalProcessorInformationEx(int relazione, IntPtr dati, ref int lunghezza);
        const int Core = 0, Cache = 2;

        static byte[] Leggi(int relazione)
        {
            int n = 0; GetLogicalProcessorInformationEx(relazione, IntPtr.Zero, ref n); if (n <= 0) return null;
            IntPtr p = Marshal.AllocHGlobal(n);
            try { if (!GetLogicalProcessorInformationEx(relazione, p, ref n)) return null; var b = new byte[n]; Marshal.Copy(p, b, 0, n); return b; }
            finally { Marshal.FreeHGlobal(p); }
        }

        // Un core per voce. Null quando la lettura non è chiara: errore, oppure più gruppi di processori (oltre 64 thread)
        public static Nucleo[] Nuclei()
        {
            byte[] c = Leggi(Core), k = Leggi(Cache); if (c == null || k == null) return null;
            var cache = new List<KeyValuePair<long, int>>();
            for (int o = 0; o + 56 <= k.Length; )
            {
                int lungo = BitConverter.ToInt32(k, o + 4); if (lungo <= 0) return null;
                if (k[o + 8] == 3)   // solo la cache L3: dimensione in byte, poi i thread che la usano
                {
                    if (BitConverter.ToUInt16(k, o + 38) > 1 || BitConverter.ToUInt16(k, o + 48) != 0) return null;
                    cache.Add(new KeyValuePair<long, int>(BitConverter.ToInt64(k, o + 40), (int)(BitConverter.ToUInt32(k, o + 12) >> 20)));
                }
                o += lungo;
            }
            var r = new List<Nucleo>();
            for (int o = 0; o + 48 <= c.Length; )
            {
                int lungo = BitConverter.ToInt32(c, o + 4); if (lungo <= 0) return null;
                if (BitConverter.ToUInt16(c, o + 30) != 1 || BitConverter.ToUInt16(c, o + 40) != 0) return null;
                long m = BitConverter.ToInt64(c, o + 32); if (m == 0) return null;
                int l3 = 0; foreach (var x in cache) if ((x.Key & m) != 0) l3 = x.Value;
                r.Add(new Nucleo { Maschera = m, Classe = c[o + 9], L3 = l3 });
                o += lungo;
            }
            return r.Count == 0 ? null : r.ToArray();
        }
    }
}
