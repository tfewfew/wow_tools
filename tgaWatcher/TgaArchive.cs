using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading;

namespace TgaWatcher
{
    internal sealed class TgaArchive
    {
        internal sealed class Entry
        {
            internal readonly string Path;
            internal readonly int Index;

            internal Entry(string path, int index)
            {
                Path = path;
                Index = index;
            }

            internal string Name
            {
                get { return Path.Substring(Math.Max(Path.LastIndexOf('/'), Path.LastIndexOf('\\')) + 1); }
            }
        }

        internal sealed class Preview : IDisposable
        {
            internal readonly Entry Entry;
            internal Bitmap Thumbnail;
            internal Size Size;
            internal string Error;

            internal Preview(Entry entry) { Entry = entry; }

            public void Dispose()
            {
                if (Thumbnail != null) Thumbnail.Dispose();
            }
        }

        internal const int PageSize = 30;
        internal readonly string FilePath;
        internal readonly Entry[] Entries;

        private TgaArchive(string filePath, Entry[] entries)
        {
            FilePath = filePath;
            Entries = entries;
        }

        internal static TgaArchive Open(string filePath, CancellationToken token)
        {
            using (var zip = ZipFile.OpenRead(filePath))
            {
                var entries = new List<Entry>();
                for (int i = 0; i < zip.Entries.Count; i++)
                {
                    token.ThrowIfCancellationRequested();
                    string path = zip.Entries[i].FullName;
                    if (path.EndsWith(".tga", StringComparison.OrdinalIgnoreCase))
                        entries.Add(new Entry(path, i));
                }

                return new TgaArchive(filePath,
                    entries.OrderBy(entry => entry.Path, StringComparer.OrdinalIgnoreCase).ToArray());
            }
        }

        internal int PageCount
        {
            get { return (Entries.Length + PageSize - 1) / PageSize; }
        }

        internal List<Preview> LoadPage(int page, CancellationToken token)
        {
            var previews = new List<Preview>(PageSize);
            if (Entries.Length == 0) return previews;

            try
            {
                using (var zip = ZipFile.OpenRead(FilePath))
                {
                    foreach (Entry entry in Entries.Skip((page - 1) * PageSize).Take(PageSize))
                    {
                        token.ThrowIfCancellationRequested();
                        var preview = new Preview(entry);
                        previews.Add(preview);
                        try
                        {
                            using (Bitmap image = Decode(zip, entry, token))
                            {
                                preview.Size = image.Size;
                                preview.Thumbnail = MakeThumbnail(image);
                            }
                        }
                        catch (Exception error)
                        {
                            if (!IsReadError(error)) throw;
                            preview.Error = ReadErrorMessage(error);
                        }
                    }
                }
                return previews;
            }
            catch
            {
                foreach (Preview preview in previews) preview.Dispose();
                throw;
            }
        }

        internal Bitmap LoadImage(Entry entry, CancellationToken token)
        {
            using (var zip = ZipFile.OpenRead(FilePath))
                return Decode(zip, entry, token);
        }

        private static Bitmap Decode(ZipArchive zip, Entry entry, CancellationToken token)
        {
            if (entry.Index >= zip.Entries.Count || zip.Entries[entry.Index].FullName != entry.Path)
                throw new InvalidDataException("ZIP 内容已更改，请重新打开。");

            using (var stream = new BufferedStream(zip.Entries[entry.Index].Open(), 32768))
                return TgaDecoder.Read(stream, token);
        }

        internal static bool IsReadError(Exception error)
        {
            return error is IOException || error is InvalidDataException
                || error is NotSupportedException || error is UnauthorizedAccessException || error is ArgumentException;
        }

        internal static string ReadErrorMessage(Exception error)
        {
            return error is EndOfStreamException ? "TGA 数据不完整。" : error.Message;
        }

        private static Bitmap MakeThumbnail(Bitmap image)
        {
            if (image.Width <= 360 && image.Height <= 360) return (Bitmap)image.Clone();

            Size size = ImageDrawing.Fit(image.Size, new Size(360, 360));
            var thumbnail = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
            try
            {
                using (var graphics = Graphics.FromImage(thumbnail))
                    ImageDrawing.Draw(graphics, image, new Rectangle(Point.Empty, size), false);
                return thumbnail;
            }
            catch
            {
                thumbnail.Dispose();
                throw;
            }
        }
    }
}
