using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace PlayHush
{
    // Impostazioni globali del Pannello NVIDIA. Si leggono sempre; si scrivono solo con Scrivi, che il motore chiama dopo la conferma nella finestra.
    public static class Nvidia
    {
        [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr Cerca(uint codice);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Semplice();
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Crea(out IntPtr sessione);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Sessione(IntPtr sessione);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Profilo(IntPtr sessione, out IntPtr profilo);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Elenca(IntPtr sessione, IntPtr profilo, uint primo, ref uint quanti, IntPtr voci);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Metti(IntPtr sessione, IntPtr profilo, IntPtr voce);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Togli(IntPtr sessione, IntPtr profilo, uint codice);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Trova(IntPtr sessione, IntPtr nome, out IntPtr profilo, IntPtr programma);

        static T Funzione<T>(uint codice) where T : class
        {
            var p = Cerca(codice); if (p == IntPtr.Zero) throw new NotSupportedException();
            return Marshal.GetDelegateForFunctionPointer(p, typeof(T)) as T;
        }

        // Codice e valore delle voci numeriche presenti nel profilo globale. Null se il driver non risponde.
        public static Dictionary<int, int> Impostazioni() { return Leggi(null)[0]; }

        // Profilo globale e, al secondo posto, quello di un gioco: solo le voci scritte lì, non quelle ereditate. Null dove non c'è niente.
        // Insieme, perché aprire l'archivio del driver è la parte lenta. Il gioco non si tocca: è il driver che cerca il nome nel suo elenco.
        public static Dictionary<int, int>[] ConGioco(string percorso) { return Leggi(percorso); }

        static bool TrovaGioco(IntPtr sessione, string percorso, out IntPtr profilo)
        {
            const int Nome = 4096, Programma = 12296;   // NvAPI_UnicodeString in byte; NVDRS_APPLICATION, versione 1
            IntPtr nome = Marshal.AllocHGlobal(Nome), programma = Marshal.AllocHGlobal(Programma);
            try
            {
                // Prima il percorso intero, che non è mai ambiguo, poi il solo nome
                foreach (var s in new[] { percorso.Replace('\\', '/'), System.IO.Path.GetFileName(percorso) })
                {
                    var b = System.Text.Encoding.Unicode.GetBytes(s); if (b.Length > Nome - 2) continue;
                    Marshal.Copy(new byte[Nome], 0, nome, Nome); Marshal.Copy(b, 0, nome, b.Length);
                    Marshal.Copy(new byte[Programma], 0, programma, Programma); Marshal.WriteInt32(programma, 0x10000 | Programma);
                    if (Funzione<Trova>(0xEEE566B2)(sessione, nome, out profilo, programma) == 0) return true;   // DRS_FindApplicationByName
                }
                profilo = IntPtr.Zero; return false;
            }
            finally { Marshal.FreeHGlobal(nome); Marshal.FreeHGlobal(programma); }
        }

        static Dictionary<int, int>[] Leggi(string gioco)
        {
            IntPtr sessione = IntPtr.Zero, profilo; var r = new Dictionary<int, int>[2];
            try
            {
                if (Funzione<Semplice>(0x0150E828)() != 0 || Funzione<Crea>(0x0694D52E)(out sessione) != 0) return r;   // Initialize, DRS_CreateSession
                if (Funzione<Sessione>(0x375DBD6B)(sessione) != 0) return r;   // DRS_LoadSettings
                if (Funzione<Profilo>(0x617BFF9F)(sessione, out profilo) == 0) r[0] = Voci(sessione, profilo, false);   // DRS_GetCurrentGlobalProfile
                if (!string.IsNullOrEmpty(gioco) && TrovaGioco(sessione, gioco, out profilo)) r[1] = Voci(sessione, profilo, true);
                return r;
            }
            catch (DllNotFoundException) { return r; }
            catch (EntryPointNotFoundException) { return r; }
            catch (NotSupportedException) { return r; }
            finally { if (sessione != IntPtr.Zero) try { Funzione<Sessione>(0xDAD9CFF8)(sessione); } catch (NotSupportedException) { } }   // DRS_DestroySession
        }

        static Dictionary<int, int> Voci(IntPtr sessione, IntPtr profilo, bool soloSue)
        {
            const int Misura = 0x3020, Blocco = 32;   // NVDRS_SETTING, versione 1
            var elenca = Funzione<Elenca>(0xAE3039DA); var r = new Dictionary<int, int>(); var voci = Marshal.AllocHGlobal(Misura * Blocco);   // DRS_EnumSettings
            try
            {
                for (uint primo = 0; ; )
                {
                    for (int i = 0; i < Blocco; i++) Marshal.WriteInt32(voci, i * Misura, 0x10000 | Misura);
                    uint n = Blocco; if (elenca(sessione, profilo, primo, ref n, voci) != 0 || n == 0) break;
                    // 4104 = tipo (0 = numero), 4108 = dove sta scritta (0 = in questo profilo)
                    for (int i = 0; i < n; i++) { var v = IntPtr.Add(voci, i * Misura); if (Marshal.ReadInt32(v, 4104) == 0 && (!soloSue || Marshal.ReadInt32(v, 4108) == 0)) r[Marshal.ReadInt32(v, 4100)] = Marshal.ReadInt32(v, 8220); }
                    primo += n;
                }
                return r;
            }
            finally { Marshal.FreeHGlobal(voci); }
        }

        // Scrive le voci nel profilo globale, tutte o nessuna: il driver le tiene solo con SaveSettings, l'ultimo passo.
        // Valore vuoto = la voce non c'era: si toglie e torna quella di fabbrica. Restituisce 0, oppure il codice di errore del driver.
        public static int Scrivi(int[] codici, string[] valori)
        {
            const int Misura = 0x3020, NonTrovata = -160;
            IntPtr sessione = IntPtr.Zero, profilo, voce = IntPtr.Zero; int e;
            try
            {
                if ((e = Funzione<Semplice>(0x0150E828)()) != 0 || (e = Funzione<Crea>(0x0694D52E)(out sessione)) != 0) return e;
                if ((e = Funzione<Sessione>(0x375DBD6B)(sessione)) != 0 || (e = Funzione<Profilo>(0x617BFF9F)(sessione, out profilo)) != 0) return e;
                voce = Marshal.AllocHGlobal(Misura);
                for (int i = 0; i < codici.Length; i++)
                {
                    if (string.IsNullOrEmpty(valori[i])) { e = Funzione<Togli>(0xE4A26362)(sessione, profilo, (uint)codici[i]); if (e != 0 && e != NonTrovata) return e; continue; }   // DRS_DeleteProfileSetting
                    Marshal.Copy(new byte[Misura], 0, voce, Misura);
                    Marshal.WriteInt32(voce, 0x10000 | Misura); Marshal.WriteInt32(voce, 4100, codici[i]); Marshal.WriteInt32(voce, 8220, int.Parse(valori[i]));   // tipo 0 = numero
                    if ((e = Funzione<Metti>(0x577DD202)(sessione, profilo, voce)) != 0) return e;   // DRS_SetSetting
                }
                return Funzione<Sessione>(0xFCBC7E14)(sessione);   // DRS_SaveSettings
            }
            catch (DllNotFoundException) { return -1; }
            catch (EntryPointNotFoundException) { return -1; }
            catch (NotSupportedException) { return -3; }
            finally
            {
                if (voce != IntPtr.Zero) Marshal.FreeHGlobal(voce);
                if (sessione != IntPtr.Zero) try { Funzione<Sessione>(0xDAD9CFF8)(sessione); } catch (NotSupportedException) { }
            }
        }
    }
}
