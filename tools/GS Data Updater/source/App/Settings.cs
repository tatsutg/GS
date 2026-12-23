using System.IO;
using System.Text.Json;
using System.Windows;

namespace GSDataUpdater;

/// <summary>app\settings.json</summary>
public class Settings
{
    static readonly string FilePath = Path.Combine(AppContext.BaseDirectory, "settings.json");

    public string From { get; set; } = "";
    public string To { get; set; } = "";
    public string Home { get; set; } = "";   // where the app was when the folders were picked
    public string Theme { get; set; } = "System";
    public bool IgnoreSameDate { get; set; } = true;

    /// <summary>First start, the app was moved, or a folder is gone.</summary>
    public bool NeedsSetup() => Home != MainWindow.Home || !IsGameData(From) || !IsRepo(To);

    public static bool IsGameData(string folder) => Steps.Regions.Any(r => Directory.Exists(Path.Combine(folder, r.GameFolder, "dlc")));

    /// <summary>The GS repo: its own scripts do the work, new enough to know --check.</summary>
    public static bool IsRepo(string folder)
    {
        string sync = Path.Combine(folder, "tools", "sync_dlc.py");
        return Directory.Exists(Path.Combine(folder, "dlc")) && File.Exists(sync) && File.ReadAllText(sync).Contains("--check");
    }

    public static Settings Load()
    {
        Settings s;
        try { s = JsonSerializer.Deserialize<Settings>(File.ReadAllText(FilePath)) ?? new(); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { s = new(); }
        if (!IsGameData(s.From)) s.From = "GFEDC".Select(d => $@"{d}:\game data").FirstOrDefault(IsGameData) ?? s.From;
        if (!Directory.Exists(s.To)) s.To = Path.GetFullPath(Path.Combine(MainWindow.Home, "..", ".."));   // the app lives in <repo>\tools\GS Data Updater
        return s;
    }

    public void Save() => File.WriteAllText(FilePath, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));

    public ThemeMode Mode() => Theme switch { "Light" => ThemeMode.Light, "Dark" => ThemeMode.Dark, _ => ThemeMode.System };
}
