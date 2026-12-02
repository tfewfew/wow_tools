using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace TgaWatcher
{
    internal static class Ui
    {
        internal static readonly Color Window = Color.FromArgb(27, 31, 36);
        internal static readonly Color Gallery = Color.FromArgb(19, 23, 28);
        internal static readonly Color Card = Color.FromArgb(35, 41, 49);
        internal static readonly Color Border = Color.FromArgb(72, 83, 97);
        internal static readonly Color Text = Color.FromArgb(237, 242, 248);
        internal static readonly Color Muted = Color.FromArgb(175, 188, 203);
        internal static readonly Color Accent = Color.FromArgb(132, 217, 197);

        internal static Button Button(string text, int width)
        {
            var button = new Button
            {
                Text = text, Size = new Size(width, 32), ForeColor = Text,
                BackColor = Card, FlatStyle = FlatStyle.Flat, UseVisualStyleBackColor = false
            };
            button.FlatAppearance.BorderColor = Border;
            return button;
        }

        internal static ComboBox Combo(params string[] options)
        {
            var combo = new ComboBox
            {
                DropDownStyle = ComboBoxStyle.DropDownList,
                FlatStyle = FlatStyle.Flat,
                BackColor = Card, ForeColor = Text, Width = 100
            };
            combo.Items.AddRange(options);
            return combo;
        }

        internal static Label Label(string text, Padding margin)
        {
            return new Label { Text = text, AutoSize = true, Margin = margin, ForeColor = Muted };
        }
    }

    internal static class ImageDrawing
    {
        private static readonly Color CheckLight = Color.FromArgb(90, 98, 108);
        private static readonly Color CheckDark = Color.FromArgb(66, 73, 83);

        internal static Size Fit(Size image, Size bounds)
        {
            double ratio = Math.Min((double)bounds.Width / image.Width, (double)bounds.Height / image.Height);
            return new Size(Math.Max(1, (int)Math.Round(image.Width * ratio)),
                Math.Max(1, (int)Math.Round(image.Height * ratio)));
        }

        internal static void Checkerboard(Graphics graphics, Rectangle bounds)
        {
            const int cell = 8;
            Rectangle visible = Rectangle.Intersect(bounds, Rectangle.Ceiling(graphics.ClipBounds));
            if (visible.IsEmpty) return;
            using (var light = new SolidBrush(CheckLight))
            using (var dark = new SolidBrush(CheckDark))
            {
                graphics.FillRectangle(dark, visible);
                int firstRow = (visible.Top - bounds.Top) / cell;
                int firstColumn = (visible.Left - bounds.Left) / cell;
                for (int row = firstRow; bounds.Top + row * cell < visible.Bottom; row++)
                {
                    int column = firstColumn + ((row + firstColumn) & 1);
                    for (; bounds.Left + column * cell < visible.Right; column += 2)
                    {
                        var square = new Rectangle(bounds.Left + column * cell, bounds.Top + row * cell, cell, cell);
                        graphics.FillRectangle(light, Rectangle.Intersect(square, visible));
                    }
                }
            }
        }

        internal static void Draw(Graphics graphics, Bitmap image, Rectangle target, bool nearestNeighbor)
        {
            graphics.InterpolationMode = nearestNeighbor
                ? InterpolationMode.NearestNeighbor : InterpolationMode.HighQualityBicubic;
            graphics.PixelOffsetMode = PixelOffsetMode.Half;
            graphics.DrawImage(image, target, 0, 0, image.Width, image.Height, GraphicsUnit.Pixel);
        }
    }

    internal sealed class PreviewTile : Button
    {
        private readonly TgaArchive.Preview preview;
        private bool hovered;

        internal PreviewTile(TgaArchive.Preview preview)
        {
            this.preview = preview;
            Text = preview.Entry.Name;
            AccessibleDescription = preview.Error ?? preview.Entry.Path;
            Margin = new Padding(5);
            Cursor = Cursors.Hand;
            SetStyle(ControlStyles.ResizeRedraw | ControlStyles.OptimizedDoubleBuffer, true);
        }

        protected override void OnPaint(PaintEventArgs args)
        {
            Graphics graphics = args.Graphics;
            graphics.Clear(Ui.Card);
            int textHeight = Font.Height;
            var imageBounds = new Rectangle(8, 8, Width - 16, Height - 2 * textHeight - 12);
            ImageDrawing.Checkerboard(graphics, imageBounds);
            if (preview.Thumbnail != null)
            {
                Bitmap image = preview.Thumbnail;
                Size size = ImageDrawing.Fit(image.Size, imageBounds.Size);
                var target = new Rectangle(imageBounds.Left + (imageBounds.Width - size.Width) / 2,
                    imageBounds.Top + (imageBounds.Height - size.Height) / 2, size.Width, size.Height);
                ImageDrawing.Draw(graphics, image, target, size.Width >= image.Width);
            }

            var nameBounds = new Rectangle(8, Height - 2 * textHeight - 2, Width - 16, textHeight);
            var metadataBounds = new Rectangle(8, Height - textHeight - 2, Width - 16, textHeight);
            var flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis;
            TextRenderer.DrawText(graphics, Text, Font, nameBounds, Ui.Text, flags);
            string metadata = preview.Error == null
                ? string.Format("{0} × {1}", preview.Size.Width, preview.Size.Height) : "无法预览";
            TextRenderer.DrawText(graphics, metadata, Font, metadataBounds, Ui.Muted, flags);
            using (var outline = new Pen(hovered || Focused ? Ui.Accent : Ui.Border))
                graphics.DrawRectangle(outline, 0, 0, Width - 1, Height - 1);
        }

        protected override void OnMouseEnter(EventArgs args)
        {
            base.OnMouseEnter(args);
            hovered = true;
            Invalidate();
        }

        protected override void OnMouseLeave(EventArgs args)
        {
            base.OnMouseLeave(args);
            hovered = false;
            Invalidate();
        }
    }

    internal sealed class ImageWindow : Form
    {
        private static readonly int[] Levels = { 0, 25, 50, 100, 200, 400, 800 };
        private readonly ImageViewport viewport;
        private readonly ComboBox zoom = Ui.Combo("适合窗口", "25%", "50%", "100%", "200%", "400%", "800%");

        internal ImageWindow(TgaArchive.Entry entry, Bitmap image)
        {
            viewport = new ImageViewport(image) { Dock = DockStyle.Fill };
            Text = entry.Name + " · tgaWatcher";
            StartPosition = FormStartPosition.CenterParent;
            ShowInTaskbar = false;
            AutoScaleMode = AutoScaleMode.Font;
            Font = new Font("Microsoft YaHei UI", 10F);
            BackColor = Ui.Window;
            ForeColor = Ui.Text;
            ClientSize = new Size(810, 590);
            MinimumSize = new Size(400, 300);

            var layout = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, Padding = new Padding(14), ColumnCount = 1, RowCount = 3
            };
            layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 40));
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 24));
            var toolbar = new FlowLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty };
            toolbar.Controls.Add(Ui.Label("缩放", new Padding(0, 6, 8, 0)));
            zoom.AccessibleName = "图像缩放";
            toolbar.Controls.Add(zoom);
            toolbar.Controls.Add(Ui.Label(string.Format("{0} × {1} px", image.Width, image.Height),
                new Padding(12, 6, 0, 0)));
            layout.Controls.Add(toolbar, 0, 0);
            layout.Controls.Add(viewport, 0, 1);
            layout.Controls.Add(new Label
            {
                Dock = DockStyle.Fill, Text = entry.Path, AutoEllipsis = true,
                ForeColor = Ui.Muted, TextAlign = ContentAlignment.BottomLeft
            }, 0, 2);
            Controls.Add(layout);

            zoom.SelectedIndexChanged += (sender, args) => viewport.SetZoom(Levels[zoom.SelectedIndex]);
            zoom.SelectedIndex = image.Width <= 746 && image.Height <= 470 ? 3 : 0;
        }

        protected override bool ProcessCmdKey(ref Message message, Keys keyData)
        {
            if (keyData != Keys.Escape) return base.ProcessCmdKey(ref message, keyData);
            Close();
            return true;
        }

        private sealed class ImageViewport : Panel
        {
            private const int Gutter = 10;
            private readonly Bitmap image;
            private Size fixedSize;

            internal ImageViewport(Bitmap image)
            {
                this.image = image;
                BackColor = Ui.Gallery;
                AutoScroll = true;
                SetStyle(ControlStyles.ResizeRedraw | ControlStyles.OptimizedDoubleBuffer, true);
            }

            internal void SetZoom(int percent)
            {
                fixedSize = percent == 0 ? Size.Empty
                    : new Size(Math.Max(1, image.Width * percent / 100), Math.Max(1, image.Height * percent / 100));
                AutoScrollPosition = Point.Empty;
                AutoScrollMinSize = fixedSize.IsEmpty ? Size.Empty : fixedSize + new Size(2 * Gutter, 2 * Gutter);
                Invalidate();
            }

            protected override void OnPaint(PaintEventArgs args)
            {
                var available = new Size(Math.Max(1, ClientSize.Width - 2 * Gutter),
                    Math.Max(1, ClientSize.Height - 2 * Gutter));
                Size size = fixedSize.IsEmpty ? ImageDrawing.Fit(image.Size, available) : fixedSize;
                Point scroll = AutoScrollPosition;
                var target = new Rectangle(Gutter + Math.Max(0, (available.Width - size.Width) / 2) + scroll.X,
                    Gutter + Math.Max(0, (available.Height - size.Height) / 2) + scroll.Y, size.Width, size.Height);
                ImageDrawing.Checkerboard(args.Graphics, target);
                ImageDrawing.Draw(args.Graphics, image, target, size.Width >= image.Width);
            }

            protected override void OnScroll(ScrollEventArgs args)
            {
                base.OnScroll(args);
                Invalidate();
            }
        }
    }
}
