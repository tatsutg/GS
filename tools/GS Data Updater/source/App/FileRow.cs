using System.IO;
using System.Windows.Media.Imaging;

namespace GSDataUpdater;

/// <summary>One new or changed game file. Root = the game's dlc folder in the game data.</summary>
public record FileRow(bool IsNew, string Path, string Root)
{
    public string Kind => IsNew ? "New" : "Updated";
    public string FileName => System.IO.Path.GetFileName(Path);
    public string FullPath => System.IO.Path.Combine(Root, Path);
    public bool IsImage => System.IO.Path.GetExtension(Path).ToLowerInvariant() is ".png" or ".jpg" or ".jpeg";

    /// <summary>Small picture, read off the UI thread and only for tiles on screen. Null when it cannot be shown.</summary>
    public BitmapSource? Thumb
    {
        get
        {
            try
            {
                using var s = new MemoryStream(File.ReadAllBytes(FullPath));
                int height = BitmapDecoder.Create(s, BitmapCreateOptions.DelayCreation, BitmapCacheOption.None).Frames[0].PixelHeight;
                s.Position = 0;
                var b = new BitmapImage();
                b.BeginInit();
                b.CacheOption = BitmapCacheOption.OnLoad;
                b.StreamSource = s;
                if (height > 240) b.DecodePixelHeight = 240;
                b.EndInit();
                b.Freeze();
                return b;
            }
            catch (Exception) { return null; }   // not a picture
        }
    }
}
