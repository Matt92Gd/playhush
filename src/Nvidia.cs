using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace ModalitaGioco
{
    // Impostazioni globali del Pannello NVIDIA, lette dal driver. Sola lettura: qui non esiste nessuna funzione che scrive.
    public static class Nvidia
    {
        [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr Cerca(uint codice);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Semplice();
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Crea(out IntPtr sessione);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Sessione(IntPtr sessione);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Profilo(IntPtr sessione, out IntPtr profilo);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Elenca(IntPtr sessione, IntPtr profilo, uint primo, ref uint quanti, IntPtr voci);

        static T Funzione<T>(uint codice) where T : class
        {
            var p = Cerca(codice); if (p == IntPtr.Zero) throw new NotSupportedException();
            return Marshal.GetDelegateForFunctionPointer(p, typeof(T)) as T;
        }

        // Codice e valore delle voci numeriche presenti nel profilo globale. Null se il driver non risponde.
        public static Dictionary<int, int> Impostazioni()
        {
            const int Misura = 0x3020, Blocco = 32;   // NVDRS_SETTING, versione 1
            IntPtr sessione = IntPtr.Zero, profilo, voci = IntPtr.Zero;
            try
            {
                if (Funzione<Semplice>(0x0150E828)() != 0 || Funzione<Crea>(0x0694D52E)(out sessione) != 0) return null;   // Initialize, DRS_CreateSession
                if (Funzione<Sessione>(0x375DBD6B)(sessione) != 0 || Funzione<Profilo>(0x617BFF9F)(sessione, out profilo) != 0) return null;   // DRS_LoadSettings, DRS_GetCurrentGlobalProfile
                var elenca = Funzione<Elenca>(0xAE3039DA); var r = new Dictionary<int, int>(); voci = Marshal.AllocHGlobal(Misura * Blocco);   // DRS_EnumSettings
                for (uint primo = 0; ; )
                {
                    for (int i = 0; i < Blocco; i++) Marshal.WriteInt32(voci, i * Misura, 0x10000 | Misura);
                    uint n = Blocco; if (elenca(sessione, profilo, primo, ref n, voci) != 0 || n == 0) break;
                    for (int i = 0; i < n; i++) { var v = IntPtr.Add(voci, i * Misura); if (Marshal.ReadInt32(v, 4104) == 0) r[Marshal.ReadInt32(v, 4100)] = Marshal.ReadInt32(v, 8220); }
                    primo += n;
                }
                return r;
            }
            catch (DllNotFoundException) { return null; }
            catch (EntryPointNotFoundException) { return null; }
            catch (NotSupportedException) { return null; }
            finally
            {
                if (voci != IntPtr.Zero) Marshal.FreeHGlobal(voci);
                if (sessione != IntPtr.Zero) try { Funzione<Sessione>(0xDAD9CFF8)(sessione); } catch (NotSupportedException) { }   // DRS_DestroySession
            }
        }
    }
}
