using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace PlayHush
{
    // Il menu vicino all'orologio, con gli stessi colori della finestra
    public class AspettoMenu : ToolStripProfessionalRenderer
    {
        readonly Color piano, rialzo, bordo, testo, tenue, accento;
        public AspettoMenu(bool scuro)
        {
            Func<string, string, Color> c = (s, l) => ColorTranslator.FromHtml(scuro ? s : l);
            piano = c("#17181E", "#FFFFFF"); rialzo = c("#2B2C33", "#EDE8DE"); bordo = c("#2B2C33", "#DFD8CB"); testo = c("#F1EBDF", "#1B1A1F"); tenue = c("#A5A199", "#686259"); accento = c("#E8A36B", "#96501F"); RoundedEdges = false;
        }
        static int Scala(Graphics g, int n) { return (int)Math.Round(n * g.DpiX / 96); }
        protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) { using (var b = new SolidBrush(piano)) e.Graphics.FillRectangle(b, e.AffectedBounds); }
        protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) { }
        protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e) { using (var p = new Pen(bordo)) e.Graphics.DrawRectangle(p, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1); }
        protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e) { int m = Scala(e.Graphics, 10), y = e.Item.Height / 2; using (var p = new Pen(bordo)) e.Graphics.DrawLine(p, m, y, e.Item.Width - m, y); }
        protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e)
        {
            if (!e.Item.Enabled || !(e.Item.Selected || e.Item.Pressed)) return;
            int m = Scala(e.Graphics, 4), d = Scala(e.Graphics, 10); var r = new Rectangle(m, 1, e.Item.Width - 2 * m, e.Item.Height - 2);
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var f = new GraphicsPath()) using (var b = new SolidBrush(rialzo))
            { f.AddArc(r.X, r.Y, d, d, 180, 90); f.AddArc(r.Right - d, r.Y, d, d, 270, 90); f.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); f.AddArc(r.X, r.Bottom - d, d, d, 90, 90); f.CloseFigure(); e.Graphics.FillPath(b, f); }
        }
        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { TextRenderer.DrawText(e.Graphics, e.Text, e.TextFont, e.TextRectangle, e.Item.Enabled ? testo : tenue, e.TextFormat); }
        protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = e.Item.Enabled ? tenue : bordo; base.OnRenderArrow(e); }
        protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
        {
            var r = e.ImageRectangle; float x = r.X + r.Width / 2f, y = r.Y + r.Height / 2f, u = Scala(e.Graphics, 4); e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var p = new Pen(accento, u / 2)) e.Graphics.DrawLines(p, new[] { new PointF(x - u, y), new PointF(x - u / 4, y + u * 0.75f), new PointF(x + u, y - u * 0.75f) });
        }
        [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int l);
        // Angoli arrotondati di Windows 11; su Windows 10 la richiesta viene ignorata
        public static void Arrotonda(ToolStripDropDown m) { m.HandleCreated += delegate { int piccoli = 3; DwmSetWindowAttribute(m.Handle, 33, ref piccoli, 4); }; }
    }
}
