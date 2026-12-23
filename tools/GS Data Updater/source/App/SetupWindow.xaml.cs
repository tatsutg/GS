using System.IO;
using System.Windows;
using System.Windows.Controls;
using Microsoft.Win32;

namespace GSDataUpdater;

public partial class SetupWindow : Window
{
    readonly Settings settings;

    public SetupWindow(Settings settings)
    {
        this.settings = settings;
        InitializeComponent();
        Intro.Text = settings.Home == "" ? "First start: check both folders. You can change them later under Settings."
            : settings.Home != MainWindow.Home ? "The app was moved. Check that both folders are still right."
            : "Pick where the game files are and which repo gets them.";
        From.Text = settings.From;
        To.Text = settings.To;
    }

    static string Clean(TextBox box) => box.Text.Trim().Trim('"');

    void Check(object sender, TextChangedEventArgs e)
    {
        if (ToNote == null || Ok == null) return;   // still loading
        string from = Clean(From), to = Clean(To);
        var games = Path.IsPathFullyQualified(from) ? Steps.Regions.Where(r => Directory.Exists(Path.Combine(from, r.GameFolder, "dlc"))).ToList() : [];
        FromNote.Text = games.Count > 0 ? $"Found {string.Join(" and ", games.Select(g => g.Key))}. This folder is only read, never changed."
            : "Pick the folder that holds \"GL GRAND SUMMONERS\" and \"JP GRAND SUMMONERS\" (GS Asset Extractor fills it).";
        bool repo = Path.IsPathFullyQualified(to) && Settings.IsRepo(to);
        ToNote.Text = repo ? "GS repo found. Its own scripts in \"tools\" do the work." : "Pick the GS repo (it holds \"dlc\" and an up-to-date \"tools\" folder).";
        Ok.IsEnabled = games.Count > 0 && repo;
    }

    void BrowseFrom(object sender, RoutedEventArgs e) => Browse(From, "Game data folder");
    void BrowseTo(object sender, RoutedEventArgs e) => Browse(To, "GS repo folder");

    void Browse(TextBox box, string title)
    {
        var d = new OpenFolderDialog { Title = title };
        if (Directory.Exists(Clean(box))) d.InitialDirectory = Path.GetFullPath(Clean(box));
        if (d.ShowDialog(this) == true) box.Text = d.FolderName;
    }

    void Accept(object sender, RoutedEventArgs e)
    {
        (settings.From, settings.To, settings.Home) = (Clean(From), Clean(To), MainWindow.Home);
        DialogResult = true;
    }
}
