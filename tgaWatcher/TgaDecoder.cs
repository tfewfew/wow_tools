using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace TgaWatcher
{
    internal static class TgaDecoder
    {
        private const int MaxPixels = 16 * 1024 * 1024;

        internal static Bitmap Read(Stream source, CancellationToken token)
        {
            using (var reader = new BinaryReader(source, System.Text.Encoding.UTF8, true))
            {
                int idLength = reader.ReadByte();
                int mapType = reader.ReadByte();
                int imageType = reader.ReadByte();
                int firstColor = reader.ReadUInt16();
                int colorCount = reader.ReadUInt16();
                int colorDepth = reader.ReadByte();
                reader.ReadUInt16(); // X and Y coordinates within the original canvas.
                reader.ReadUInt16();
                int width = reader.ReadUInt16();
                int height = reader.ReadUInt16();
                int depth = reader.ReadByte();
                int descriptor = reader.ReadByte();

                bool rle = imageType == 9 || imageType == 10 || imageType == 11;
                int type = rle ? imageType - 8 : imageType;
                if (type < 1 || type > 3 || mapType > 1 || (type == 1 && mapType != 1))
                    throw new InvalidDataException("不支持此 TGA 图像类型。");
                if (width == 0 || height == 0 || (long)width * height > MaxPixels)
                    throw new InvalidDataException("TGA 尺寸无效或超过 1677 万像素。");
                if ((descriptor & 0xc0) != 0)
                    throw new InvalidDataException("不支持交错存储的 TGA 图像。");
                if ((type == 1 && depth != 8 && depth != 16)
                    || (type == 2 && !IsColorDepth(depth))
                    || (type == 3 && depth != 8 && depth != 16))
                    throw new InvalidDataException("不支持此 TGA 像素位深。");
                if (reader.ReadBytes(idLength).Length != idLength) throw new EndOfStreamException();

                int[] palette = null;
                bool hasAlpha = (descriptor & 0x0f) != 0;
                if (mapType == 1)
                {
                    if (!IsColorDepth(colorDepth) || colorCount == 0 || firstColor + colorCount > 65536)
                        throw new InvalidDataException("TGA 调色板无效。");

                    palette = new int[colorCount];
                    for (int i = 0; i < palette.Length; i++)
                        palette[i] = ReadColor(reader, colorDepth, colorDepth == 32 || hasAlpha);
                }

                Func<int> readPixel;
                if (type == 1)
                {
                    readPixel = () =>
                    {
                        int index = (depth == 8 ? reader.ReadByte() : reader.ReadUInt16()) - firstColor;
                        if (index < 0 || index >= palette.Length)
                            throw new InvalidDataException("TGA 使用了无效的调色板索引。");
                        return palette[index];
                    };
                }
                else if (type == 2)
                {
                    readPixel = () => ReadColor(reader, depth, hasAlpha);
                }
                else
                {
                    readPixel = () =>
                    {
                        int value = reader.ReadByte();
                        int alpha = depth == 16 ? reader.ReadByte() : 255;
                        return Argb(alpha, value, value, value);
                    };
                }

                return ReadImage(reader, readPixel, width, height, descriptor, rle, token);
            }
        }

        private static Bitmap ReadImage(BinaryReader reader, Func<int> readPixel, int width, int height,
            int descriptor, bool rle, CancellationToken token)
        {
            var bitmap = new Bitmap(width, height, PixelFormat.Format32bppArgb);
            try
            {
                var row = new int[width];
                var bounds = new Rectangle(0, 0, width, height);
                BitmapData data = bitmap.LockBits(bounds, ImageLockMode.WriteOnly, bitmap.PixelFormat);
                try
                {
                    bool rightOrigin = (descriptor & 0x10) != 0;
                    bool topOrigin = (descriptor & 0x20) != 0;
                    int remaining = width * height;
                    int packetLength = 0;
                    int repeatedPixel = 0;
                    bool repeat = false;

                    for (int y = 0; y < height; y++)
                    {
                        token.ThrowIfCancellationRequested();
                        for (int x = 0; x < width; x++)
                        {
                            if (rle)
                            {
                                if (packetLength == 0)
                                {
                                    int packet = reader.ReadByte();
                                    packetLength = (packet & 127) + 1;
                                    if (packetLength > remaining)
                                        throw new InvalidDataException("TGA 压缩数据超过图像尺寸。");
                                    repeat = (packet & 128) != 0;
                                    if (repeat) repeatedPixel = readPixel();
                                }
                                packetLength--;
                            }
                            row[rightOrigin ? width - 1 - x : x] = repeat ? repeatedPixel : readPixel();
                            remaining--;
                        }

                        int targetY = topOrigin ? y : height - 1 - y;
                        Marshal.Copy(row, 0, IntPtr.Add(data.Scan0, targetY * data.Stride), width);
                    }
                }
                finally
                {
                    bitmap.UnlockBits(data);
                }
                return bitmap;
            }
            catch
            {
                bitmap.Dispose();
                throw;
            }
        }

        private static bool IsColorDepth(int depth)
        {
            return depth == 15 || depth == 16 || depth == 24 || depth == 32;
        }

        private static int ReadColor(BinaryReader reader, int depth, bool hasAlpha)
        {
            if (depth == 15 || depth == 16)
            {
                int pixel = reader.ReadUInt16();
                int alpha = depth == 16 && hasAlpha && (pixel & 0x8000) == 0 ? 0 : 255;
                return Argb(alpha, Expand5((pixel >> 10) & 31),
                    Expand5((pixel >> 5) & 31), Expand5(pixel & 31));
            }

            int blue = reader.ReadByte();
            int green = reader.ReadByte();
            int red = reader.ReadByte();
            int last = depth == 32 ? reader.ReadByte() : 255;
            return Argb(hasAlpha ? last : 255, red, green, blue);
        }

        private static int Expand5(int value) { return (value << 3) | (value >> 2); }

        private static int Argb(int alpha, int red, int green, int blue)
        {
            return (alpha << 24) | (red << 16) | (green << 8) | blue;
        }
    }
}
