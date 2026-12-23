using System.Windows.Media;

namespace GSDataUpdater;

/// <summary>Titles: the site's Oswald, built into the dll (see the .csproj). Text: Windows' own fonts, the game font is hard to read when small.</summary>
public static class Fonts
{
    static readonly Uri Folder = new("pack://application:,,,/GSDataUpdater;component/fonts/");
    public static FontFamily Title { get; } = new(Folder, "./#Oswald, Segoe UI");
    public static FontFamily Text { get; } = new("Segoe UI, Yu Gothic UI");
}
