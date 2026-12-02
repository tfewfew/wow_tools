using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace TgaWatcher
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new WatcherWindow(args.Length == 0 ? null : args[0]));
        }
    }

    internal sealed class WatcherWindow : Form
    {
        private const string EmptyGalleryText = "点击「打开 ZIP」或将 ZIP 拖到窗口";

        private readonly FlowLayoutPanel grid = new FlowLayoutPanel();
        private readonly Label empty = new Label();
        private readonly Label archiveName = new Label();
        private readonly Label status = new Label();
        private readonly ComboBox zoom = Ui.Combo("75%", "100%", "125%", "150%", "200%");
        private readonly NumericUpDown pageInput = new NumericUpDown();
        private readonly Label pageTotal = new Label();
        private readonly Button previous = Ui.Button("上一页", 74);
        private readonly Button next = Ui.Button("下一页", 74);
        private readonly Button jump = Ui.Button("跳转", 62);
        private readonly ToolTip tips = new ToolTip();

        private TgaArchive archive;
        private List<TgaArchive.Preview> previews = new List<TgaArchive.Preview>();
        private CancellationTokenSource activeWork;
        private int page;

        internal WatcherWindow(string initialPath)
        {
            Text = "tgaWatcher";
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Font;
            Font = new Font("Microsoft YaHei UI", 10F);
            BackColor = Ui.Window;
            ForeColor = Ui.Text;
            ClientSize = new Size(1030, 836);
            MinimumSize = new Size(620, 480);

            var layout = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 4,
                Padding = new Padding(22, 13, 22, 7)
            };
            layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 70));
            layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 42));
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            layout.RowStyles.Add(new RowStyle(SizeType.Absolute, 52));
            layout.Controls.Add(CreateHeader(), 0, 0);
            layout.Controls.Add(CreateToolbar(), 0, 1);
            layout.Controls.Add(CreateGallery(), 0, 2);
            layout.Controls.Add(CreateFooter(), 0, 3);
            Controls.Add(layout);

            ZipDrop.Register(this, async path => await OpenArchive(path, replaceCurrent: true));
            Shown += async (sender, args) =>
            {
                if (!string.IsNullOrWhiteSpace(initialPath)) await OpenArchive(initialPath);
            };
            RefreshFooter();
        }

        private Control CreateHeader()
        {
            var header = new TableLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, ColumnCount = 2 };
            header.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            header.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 134));

            var names = new Panel { Dock = DockStyle.Fill, Margin = Padding.Empty };
            var title = new Label
            {
                Text = "TGA 预览", Dock = DockStyle.Top, Height = 40,
                Font = new Font(Font.FontFamily, 22, FontStyle.Bold)
            };
            archiveName.Text = "尚未打开 ZIP";
            archiveName.Dock = DockStyle.Top;
            archiveName.Height = 25;
            archiveName.ForeColor = Ui.Muted;
            archiveName.AutoEllipsis = true;
            names.Controls.Add(archiveName);
            names.Controls.Add(title);

            Button open = Ui.Button("打开 ZIP…", 128);
            open.Anchor = AnchorStyles.Right;
            open.BackColor = Ui.Accent;
            open.ForeColor = Ui.Window;
            open.FlatAppearance.BorderColor = Ui.Accent;
            open.FlatAppearance.MouseOverBackColor = Color.FromArgb(160, 235, 220);
            open.Click += (sender, args) => Browse();
            tips.SetToolTip(open, "Ctrl+O");
            header.Controls.Add(names, 0, 0);
            header.Controls.Add(open, 1, 0);
            return header;
        }

        private Control CreateToolbar()
        {
            var toolbar = new FlowLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty };
            toolbar.Controls.Add(Ui.Label("缩略图", new Padding(0, 7, 8, 0)));
            zoom.AccessibleName = "缩略图大小";
            zoom.SelectedIndex = 1;
            zoom.SelectedIndexChanged += (sender, args) => ResizeTiles();
            toolbar.Controls.Add(zoom);
            return toolbar;
        }

        private Control CreateGallery()
        {
            var gallery = new Panel { Dock = DockStyle.Fill, Margin = Padding.Empty, BackColor = Ui.Gallery };
            grid.Dock = DockStyle.Fill;
            grid.AutoScroll = true;
            grid.Padding = new Padding(7);
            grid.Visible = false;
            empty.Dock = DockStyle.Fill;
            empty.Text = EmptyGalleryText;
            empty.ForeColor = Ui.Muted;
            empty.TextAlign = ContentAlignment.MiddleCenter;
            gallery.Controls.Add(grid);
            gallery.Controls.Add(empty);
            return gallery;
        }

        private Control CreateFooter()
        {
            var footer = new TableLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, ColumnCount = 2 };
            footer.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            footer.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            status.Dock = DockStyle.Fill;
            status.TextAlign = ContentAlignment.MiddleLeft;
            status.AutoEllipsis = true;
            status.ForeColor = Ui.Muted;
            footer.Controls.Add(status, 0, 0);

            var navigation = new FlowLayoutPanel
            {
                AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false,
                Anchor = AnchorStyles.Right, Margin = Padding.Empty
            };
            previous.Click += async (sender, args) => await LoadPage(page - 1);
            next.Click += async (sender, args) => await LoadPage(page + 1);
            pageInput.Width = 66;
            pageInput.Minimum = 1;
            pageInput.Maximum = 1;
            pageInput.AccessibleName = "页码";
            pageInput.BorderStyle = BorderStyle.FixedSingle;
            pageInput.BackColor = Ui.Card;
            pageInput.ForeColor = Ui.Text;
            pageInput.Margin = new Padding(7, 5, 0, 0);
            pageInput.KeyDown += async (sender, args) =>
            {
                if (args.KeyCode != Keys.Enter) return;
                args.SuppressKeyPress = true;
                await LoadPage((int)pageInput.Value);
            };
            pageTotal.AutoSize = true;
            pageTotal.Margin = new Padding(4, 7, 8, 0);
            jump.Click += async (sender, args) => await LoadPage((int)pageInput.Value);
            navigation.Controls.AddRange(new Control[] { previous, pageInput, pageTotal, jump, next });
            footer.Controls.Add(navigation, 1, 0);
            return footer;
        }

        protected override bool ProcessCmdKey(ref Message message, Keys keyData)
        {
            if (keyData != (Keys.Control | Keys.O)) return base.ProcessCmdKey(ref message, keyData);
            Browse();
            return true;
        }

        private async void Browse()
        {
            using (var dialog = new OpenFileDialog { Title = "打开 ZIP 文件", Filter = "ZIP 文件 (*.zip)|*.zip" })
            {
                if (dialog.ShowDialog(this) == DialogResult.OK) await OpenArchive(dialog.FileName);
            }
        }

        private async Task OpenArchive(string path, bool replaceCurrent = false)
        {
            CancellationTokenSource work = BeginWork("正在读取 ZIP…");
            try
            {
                if (replaceCurrent && archive != null)
                {
                    archive = null;
                    archiveName.Text = "尚未打开 ZIP";
                    tips.SetToolTip(archiveName, null);
                    ShowPage(0, new List<TgaArchive.Preview>());
                    RefreshFooter();
                }

                path = Path.GetFullPath(path);
                TgaArchive catalog = await Task.Run(() => TgaArchive.Open(path, work.Token), work.Token);
                List<TgaArchive.Preview> loaded = await Task.Run(() => catalog.LoadPage(1, work.Token), work.Token);
                if (!IsCurrent(work))
                {
                    DisposePreviews(loaded);
                    return;
                }
                archive = catalog;
                archiveName.Text = Path.GetFileName(path);
                tips.SetToolTip(archiveName, path);
                ShowPage(catalog.PageCount == 0 ? 0 : 1, loaded);
            }
            catch (OperationCanceledException) { }
            catch (Exception error)
            {
                if (!TgaArchive.IsReadError(error)) throw;
                if (IsCurrent(work)) ShowError("无法打开 ZIP", error);
            }
            finally
            {
                FinishWork(work);
            }
        }

        private async Task LoadPage(int requestedPage)
        {
            if (activeWork != null || archive == null || requestedPage == page
                || requestedPage < 1 || requestedPage > archive.PageCount) return;

            TgaArchive catalog = archive;
            CancellationTokenSource work = BeginWork("正在读取第 " + requestedPage + " 页…");
            try
            {
                List<TgaArchive.Preview> loaded = await Task.Run(
                    () => catalog.LoadPage(requestedPage, work.Token), work.Token);
                if (IsCurrent(work)) ShowPage(requestedPage, loaded);
                else DisposePreviews(loaded);
            }
            catch (OperationCanceledException) { }
            catch (Exception error)
            {
                if (!TgaArchive.IsReadError(error)) throw;
                if (IsCurrent(work)) ShowError("无法读取此页", error);
            }
            finally
            {
                FinishWork(work);
            }
        }

        private async Task OpenImage(TgaArchive.Entry entry)
        {
            if (activeWork != null || archive == null) return;

            TgaArchive catalog = archive;
            CancellationTokenSource work = BeginWork("正在读取 " + entry.Name + "…");
            Bitmap image = null;
            bool show = false;
            try
            {
                image = await Task.Run(() => catalog.LoadImage(entry, work.Token), work.Token);
                show = IsCurrent(work);
            }
            catch (OperationCanceledException) { }
            catch (Exception error)
            {
                if (!TgaArchive.IsReadError(error)) throw;
                if (IsCurrent(work)) ShowError("无法预览 TGA", error);
            }
            finally
            {
                FinishWork(work);
            }

            string replacement = null;
            using (image)
            {
                if (show)
                {
                    using (var window = new ImageWindow(entry, image))
                    {
                        ZipDrop.Register(window, path =>
                        {
                            replacement = path;
                            window.Close();
                        });
                        window.ShowDialog(this);
                    }
                }
            }
            if (replacement != null) await OpenArchive(replacement, replaceCurrent: true);
        }

        private CancellationTokenSource BeginWork(string message)
        {
            if (activeWork != null) activeWork.Cancel();
            activeWork = new CancellationTokenSource();
            status.Text = message;
            RefreshFooter();
            return activeWork;
        }

        private bool IsCurrent(CancellationTokenSource work)
        {
            return ReferenceEquals(activeWork, work) && !work.IsCancellationRequested;
        }

        private void FinishWork(CancellationTokenSource work)
        {
            if (IsCurrent(work))
            {
                activeWork = null;
                RefreshFooter();
            }
            work.Dispose();
        }

        private void ShowError(string title, Exception error)
        {
            MessageBox.Show(this, TgaArchive.ReadErrorMessage(error),
                title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        private void ShowPage(int number, List<TgaArchive.Preview> loaded)
        {
            grid.SuspendLayout();
            try
            {
                while (grid.Controls.Count > 0)
                {
                    Control tile = grid.Controls[0];
                    tips.SetToolTip(tile, null);
                    tile.Dispose();
                }
                DisposePreviews(previews);
                previews = loaded;
                page = number;

                foreach (TgaArchive.Preview preview in previews)
                {
                    var tile = new PreviewTile(preview) { Size = TileSize };
                    if (preview.Error == null)
                        tile.Click += async (sender, args) => await OpenImage(preview.Entry);
                    else
                        tile.Click += (sender, args) => MessageBox.Show(this, preview.Error, preview.Entry.Path,
                            MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    tips.SetToolTip(tile, preview.Entry.Path + Environment.NewLine
                        + (preview.Error ?? string.Format("{0} × {1} px", preview.Size.Width, preview.Size.Height)));
                    grid.Controls.Add(tile);
                }

                empty.Text = archive == null ? EmptyGalleryText : "此 ZIP 中没有 TGA 文件";
                empty.Visible = loaded.Count == 0;
                grid.Visible = loaded.Count > 0;
            }
            finally
            {
                grid.ResumeLayout();
                grid.AutoScrollPosition = Point.Empty;
            }
        }

        private Size TileSize
        {
            get
            {
                int percent = int.Parse(((string)zoom.SelectedItem).TrimEnd('%'));
                float scale = DeviceDpi / 96f * percent / 100;
                return new Size((int)Math.Round(144 * scale), (int)Math.Round(116 * scale));
            }
        }

        private void ResizeTiles()
        {
            grid.SuspendLayout();
            Size size = TileSize;
            foreach (Control tile in grid.Controls) tile.Size = size;
            grid.ResumeLayout();
            grid.AutoScrollPosition = Point.Empty;
        }

        private void RefreshFooter()
        {
            int total = archive == null ? 0 : archive.PageCount;
            bool ready = activeWork == null && total > 0;
            previous.Enabled = ready && page > 1;
            next.Enabled = ready && page < total;
            jump.Enabled = pageInput.Enabled = ready;
            pageInput.Maximum = Math.Max(total, 1);
            pageInput.Value = Math.Max(page, 1);
            pageInput.Visible = total > 0;
            pageTotal.Text = total == 0 ? "0 页" : "/ " + total.ToString("N0") + " 页";
            zoom.Enabled = total > 0;

            if (activeWork != null) return;
            if (total == 0)
            {
                status.Text = archive == null ? "每页 30 张" : "0 张 TGA";
                return;
            }
            int first = (page - 1) * TgaArchive.PageSize + 1;
            status.Text = string.Format("{0:N0} 张 TGA  ·  显示 {1:N0}–{2:N0}",
                archive.Entries.Length, first, first + previews.Count - 1);
        }

        private static void DisposePreviews(List<TgaArchive.Preview> images)
        {
            foreach (TgaArchive.Preview preview in images) preview.Dispose();
        }

        protected override void OnFormClosed(FormClosedEventArgs args)
        {
            if (activeWork != null) activeWork.Cancel();
            tips.Dispose();
            DisposePreviews(previews);
            base.OnFormClosed(args);
        }
    }

    internal static class ZipDrop
    {
        internal static void Register(Control window, Action<string> open)
        {
            DragEventHandler enter = (sender, args) =>
                args.Effect = GetPath(args) == null ? DragDropEffects.None : DragDropEffects.Copy;
            DragEventHandler drop = (sender, args) =>
            {
                string path = GetPath(args);
                args.Effect = path == null ? DragDropEffects.None : DragDropEffects.Copy;
                if (path != null)
                {
                    // Finish the drop before replacing the thumbnails or closing the image window.
                    window.BeginInvoke(open, path);
                }
            };
            RegisterTree(window, enter, drop);
        }

        private static void RegisterTree(Control target, DragEventHandler enter, DragEventHandler drop)
        {
            target.AllowDrop = true;
            target.DragEnter += enter;
            target.DragDrop += drop;
            target.ControlAdded += (sender, args) => RegisterTree(args.Control, enter, drop);
            foreach (Control child in target.Controls) RegisterTree(child, enter, drop);
        }

        internal static string GetPath(DragEventArgs args)
        {
            if (args.Data == null || (args.AllowedEffect & DragDropEffects.Copy) == 0) return null;

            var paths = args.Data.GetData(DataFormats.FileDrop, false) as string[];
            if (paths == null || paths.Length != 1 || string.IsNullOrEmpty(paths[0])) return null;
            return paths[0].EndsWith(".zip", StringComparison.OrdinalIgnoreCase) ? paths[0] : null;
        }
    }
}
