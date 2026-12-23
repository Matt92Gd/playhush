using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

namespace PlayHush
{
    // Marchio: il controller che dorme. Vicino all'orologio dice anche lo stato: sveglio in attesa, addormentato e ramato mentre giochi, grigio se è in pausa.
    public enum Umore { Marchio, Pronto, InGioco, Fermo }

    // L'icona è disegnata dal codice: la stessa per il file .exe, la finestra e l'area vicino all'orologio.
    public static class Icona
    {
        static readonly Color Nero = Color.FromArgb(20, 21, 26), Avorio = Color.FromArgb(241, 235, 223), Rame = Color.FromArgb(232, 163, 107), Grigio = Color.FromArgb(139, 137, 132);

        public static Bitmap Disegna(int lato, Umore umore)
        {
            var b = new Bitmap(lato, lato, PixelFormat.Format32bppArgb);
            bool piccola = lato <= 24;   // nelle misure piccole il controller riempie il quadrato e gli occhi sono più grandi, se no non si leggono
            using (var g = Graphics.FromImage(b))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.ScaleTransform(lato / 64f, lato / 64f);
                using (var fondo = Rettangolo(0, 0, 64, 64, 15)) using (var p = new SolidBrush(Nero)) g.FillPath(p, fondo);
                if (piccola) { g.TranslateTransform(32, 32); g.ScaleTransform(1.18f, 1.24f); g.TranslateTransform(-32, -33.5f); }
                using (var corpo = new GraphicsPath())
                {
                    corpo.AddLine(20, 19, 44, 19);
                    corpo.AddBezier(44, 19, 51, 19, 54, 25, 55.5f, 34); corpo.AddBezier(55.5f, 34, 57, 43, 55, 48, 50.5f, 48); corpo.AddBezier(50.5f, 48, 46, 48, 44, 41, 39, 41);
                    corpo.AddLine(39, 41, 25, 41);
                    corpo.AddBezier(25, 41, 20, 41, 18, 48, 13.5f, 48); corpo.AddBezier(13.5f, 48, 9, 48, 7, 43, 8.5f, 34); corpo.AddBezier(8.5f, 34, 10, 25, 13, 19, 20, 19);
                    corpo.CloseFigure();
                    using (var p = new SolidBrush(umore == Umore.InGioco ? Rame : umore == Umore.Fermo ? Grigio : Avorio)) g.FillPath(p, corpo);
                }
                foreach (float x in new[] { 22.5f, 41.5f }) Occhio(g, x, umore, piccola);
            }
            return b;
        }

        static void Occhio(Graphics g, float x, Umore umore, bool piccola)
        {
            if (umore == Umore.Pronto)
            {
                float w = piccola ? 7.5f : 6, h = piccola ? 11 : 9;
                using (var p = new SolidBrush(Nero)) g.FillEllipse(p, x - w / 2, 29.5f - h / 2, w, h);
                return;
            }
            using (var p = new Pen(Nero, piccola ? 5 : 3.5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
            {
                float m = piccola ? 5 : 4.5f, giu = piccola ? 6 : 3.7f, y = piccola ? 27.5f : 28;
                if (umore == Umore.Fermo) g.DrawLine(p, x - m, 30, x + m, 30);
                else g.DrawBezier(p, x - m, y, x - m / 3, y + giu, x + m / 3, y + giu, x + m, y);
            }
        }

        static GraphicsPath Rettangolo(float x, float y, float w, float h, float r)
        {
            var p = new GraphicsPath(); float d = r * 2;
            p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90); p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90);
            p.CloseFigure(); return p;
        }

        static byte[] Png(int lato, Umore c) { using (var b = Disegna(lato, c)) using (var m = new MemoryStream()) { b.Save(m, ImageFormat.Png); return m.ToArray(); } }

        // File .ico con più misure, ognuna come PNG
        public static byte[] Ico(Umore c, params int[] lati)
        {
            using (var m = new MemoryStream()) using (var w = new BinaryWriter(m))
            {
                w.Write((short)0); w.Write((short)1); w.Write((short)lati.Length);
                var dati = new byte[lati.Length][]; int pos = 6 + 16 * lati.Length;
                for (int i = 0; i < lati.Length; i++)
                {
                    dati[i] = Png(lati[i], c);
                    w.Write((byte)(lati[i] >= 256 ? 0 : lati[i])); w.Write((byte)(lati[i] >= 256 ? 0 : lati[i])); w.Write((short)0); w.Write((short)1); w.Write((short)32);
                    w.Write(dati[i].Length); w.Write(pos); pos += dati[i].Length;
                }
                foreach (var d in dati) w.Write(d);
                w.Flush(); return m.ToArray();
            }
        }

        public static void Salva(string cartella)
        {
            File.WriteAllBytes(Path.Combine(cartella, "icona.ico"), Ico(Umore.Marchio, 16, 20, 24, 32, 48, 64, 128, 256));
            File.WriteAllBytes(Path.Combine(cartella, "icona.png"), Png(192, Umore.Marchio));
        }
    }
}
