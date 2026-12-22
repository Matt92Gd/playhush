using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

namespace ModalitaGioco
{
    // L'icona è disegnata dal codice: la stessa per il file .exe, la finestra e l'area vicino all'orologio.
    public static class Icona
    {
        public static readonly Color Pronta = Color.FromArgb(16, 169, 120), InGioco = Color.FromArgb(242, 106, 33), Ferma = Color.FromArgb(107, 114, 128);

        public static Bitmap Disegna(int lato, Color colore)
        {
            var b = new Bitmap(lato, lato, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(b))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.ScaleTransform(lato / 64f, lato / 64f);
                var chiaro = Color.FromArgb(Math.Min(255, colore.R + 34), Math.Min(255, colore.G + 34), Math.Min(255, colore.B + 34));
                using (var fondo = Rettangolo(1, 1, 62, 62, 15))
                using (var p = new LinearGradientBrush(new RectangleF(0, 0, 64, 64), chiaro, colore, 60f)) g.FillPath(p, fondo);
                // Controller
                using (var corpo = new GraphicsPath())
                {
                    corpo.AddBezier(19, 20, 11, 20, 8, 34, 8, 42);
                    corpo.AddBezier(8, 50, 16, 50, 21, 43, 21, 43);
                    corpo.AddLine(21, 43, 43, 43);
                    corpo.AddBezier(43, 43, 48, 50, 56, 50, 56, 42);
                    corpo.AddBezier(56, 34, 53, 20, 45, 20, 45, 20);
                    corpo.CloseFigure();
                    g.FillPath(Brushes.White, corpo);
                }
                using (var c = new SolidBrush(colore))
                {
                    g.FillRectangle(c, 17, 29.5f, 11, 4); g.FillRectangle(c, 20.5f, 26, 4, 11);
                    g.FillEllipse(c, 41, 25.5f, 5.5f, 5.5f); g.FillEllipse(c, 36, 32, 5.5f, 5.5f);
                }
            }
            return b;
        }

        static GraphicsPath Rettangolo(float x, float y, float w, float h, float r)
        {
            var p = new GraphicsPath(); float d = r * 2;
            p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90); p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90);
            p.CloseFigure(); return p;
        }

        static byte[] Png(int lato, Color c) { using (var b = Disegna(lato, c)) using (var m = new MemoryStream()) { b.Save(m, ImageFormat.Png); return m.ToArray(); } }

        // File .ico con più misure, ognuna come PNG
        public static byte[] Ico(Color c, params int[] lati)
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
            File.WriteAllBytes(Path.Combine(cartella, "icona.ico"), Ico(Pronta, 16, 20, 24, 32, 48, 64, 128, 256));
            File.WriteAllBytes(Path.Combine(cartella, "icona.png"), Png(192, Pronta));
        }
    }
}
