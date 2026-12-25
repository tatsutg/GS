using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Text.RegularExpressions;

namespace GSDataUpdater;

public record Region(string Key, string Name, string GameFolder);

/// <summary>One script run. Env "Japan" = GS_REGION for the build scripts.</summary>
public record Job(StepRow Row, string Region, string Script, string[] Args, bool Japan = false, bool NeedsLuaKey = false)
{
    public StepCell Cell => Region == "GL" ? Row.GL : Row.JP;
    public bool IsSync => Script == "sync_dlc.py";
}

/// <summary>One game in one step.</summary>
public class StepCell(string key, bool used) : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    public bool Used => used;
    public string Text { get; private set; } = "";
    /// <summary>"" = not started, run, todo (check found something), done, warn or bad.</summary>
    public string State { get; private set; } = "";
    public string Label => (State switch { "run" => "\u2026 ", "todo" => "\u2022 ", "done" => "\u2713 ", "warn" or "bad" => "! ", _ => "" }) + key;
    public string Tip => $"{key}: {(Text == "" ? "not run" : Text)}";
    public void Set(string text, string state = "") { (Text, State) = (text, state); PropertyChanged?.Invoke(this, new("")); }
}

public class StepRow : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    public string Title { get; }
    public StepCell GL { get; }
    public StepCell JP { get; }

    public StepRow(string title, bool gl = true)
    {
        (Title, GL, JP) = (title, new("GL", gl), new("JP", true));
        GL.PropertyChanged += (_, _) => Refresh();
        JP.PropertyChanged += (_, _) => Refresh();
    }

    void Refresh() => PropertyChanged?.Invoke(this, new(""));
    public void Clear() { GL.Set(""); JP.Set(""); }

    /// <summary>Line under the title: "GL 4 new  ·  JP no change".</summary>
    public string Detail => GL.Used && GL.State != "" && GL.Text == JP.Text ? GL.Text
        : string.Join("  \u00b7  ", new[] { ("GL", GL), ("JP", JP) }.Where(c => c.Item2.State != "").Select(c => $"{(GL.Used ? c.Item1 + " " : "")}{c.Item2.Text}"));
    public bool HasDetail => Detail != "";
}

/// <summary>What the two .bat files in the repo's tools folder do, in the same order.</summary>
public class Steps
{
    public static readonly Region[] Regions = [new("GL", "Global", "GL GRAND SUMMONERS"), new("JP", "Japan", "JP GRAND SUMMONERS")];

    public StepRow[] UpdateRows { get; } = [new("Decrypt databases"), new("Sync game files"), new("Decrypt Lua")];
    public StepRow[] BuildRows { get; } = [new("Units"), new("Equips"), new("Summons", false), new("Quests", false), new("English units", false), new("English equips", false), new("Translate new lines", false)];

    public StepRow PushRow { get; } = new("Files to push");
    /// <summary>How many changed files the repo has; runs after every step.</summary>
    public List<Job> Waiting() => [.. Regions.Select(r => new Job(PushRow, r.Key, PushScript, ["--status", r.Key]))];
    /// <summary>game: "GL", "JP" or "" for both.</summary>
    public List<Job> Push(string message, string game) =>
        [new(PushRow, game == "JP" ? "JP" : "GL", PushScript, ["--message", message, .. game == "" ? Array.Empty<string>() : ["--game", game]]), .. Waiting()];
    public const string PushScript = "push_update.py";

    public List<Job> Update(bool ignoreSameDate)
    {
        string[] all = ignoreSameDate ? [] : ["--all"];
        var r = UpdateRows;
        return
        [
            new(r[0], "GL", "decrypt_db.py", ["GL", .. all]), new(r[0], "JP", "decrypt_db.py", ["JP", .. all]),
            // JP first: GL skips files that are the same as in Japan
            new(r[1], "JP", "sync_dlc.py", ["JP", "--list", .. all]), new(r[1], "GL", "sync_dlc.py", ["GL", "--list", .. all]),
            new(r[2], "GL", "decrypt_lua.py", ["Global", .. all], NeedsLuaKey: true), new(r[2], "JP", "decrypt_lua.py", ["Japan", .. all], NeedsLuaKey: true),
        ];
    }

    /// <summary>JP unit / equip lines Global has no text for yet, by the AI model in LM Studio on this PC.</summary>
    public StepRow TranslateRow => BuildRows[^1];
    public List<Job> Translate() => [new(TranslateRow, "JP", "translate_jp_new.py", [])];

    /// <summary>Writes nothing: says what an update would bring.</summary>
    public List<Job> Check() =>
        [.. Update(true).Select(j => j with { Args = [.. j.Args, "--check"], NeedsLuaKey = false })];

    public List<Job> Build()
    {
        var r = BuildRows;
        return
        [
            // Global first: the JP English names and the JP-only list read the Global build
            new(r[0], "GL", "build_unitsv2_detail.py", []), new(r[1], "GL", "build_equipsv2_detail.py", []),
            new(r[0], "JP", "build_unitsv2_detail.py", [], Japan: true), new(r[1], "JP", "build_equipsv2_detail.py", [], Japan: true),
            new(r[2], "JP", "build_summons_detail.py", [], Japan: true), new(r[3], "JP", "build_quests_detail.py", [], Japan: true),
            new(r[4], "JP", "build_unitsv2_en.py", []), new(r[5], "JP", "build_equipsv2_en.py", []),
        ];
    }
}

/// <summary>Runs one repo script with the Python that comes with the app.</summary>
public partial class ScriptRunner(string gameData, string repo)
{
    static readonly string Python = Path.Combine(AppContext.BaseDirectory, "python", "python.exe");
    Process? process;
    readonly Lock gate = new();

    [GeneratedRegex(@"^\[(?:GL|JP)\] (\d+) / (\d+) files \(\d+%\)")] private static partial Regex ProgressLine();
    [GeneratedRegex(@"^\[(?:GL|JP)\] (?:TOTAL  )?same (\d+) / changed (\d+) / new (\d+)")] private static partial Regex TotalLine();
    [GeneratedRegex(@"^(?:Global|Japan) (\d+) written, (\d+) unchanged, (\d+) failed")] private static partial Regex LuaLine();
    [GeneratedRegex(@"^(?:\[(?:GL|JP)\]|Global|Japan) (\d+) (?:databases|files) to decrypt")] private static partial Regex WaitLine();

    [GeneratedRegex(@"^\[(?:GL|JP)\] (nothing to push|commit not pushed yet|(\d+ files?) to push)$")] private static partial Regex PushLine();
    [GeneratedRegex(@"^(\d+) lines still Japanese")] private static partial Regex LeftLine();
    [GeneratedRegex(@"^(\d+) translated, (\d+) still Japanese")] private static partial Regex TranslatedLine();
    /// <summary>Lines the English build scripts found no English for.</summary>
    public static int Left(string line) => LeftLine().Match(line) is { Success: true } m ? int.Parse(m.Groups[1].Value) : 0;

    public string? LuaKey()
    {
        string? k = Environment.GetEnvironmentVariable("GS_LUA_KEY");
        string f = Path.Combine(repo, "tools", "lua_key.txt");
        if (string.IsNullOrWhiteSpace(k) && File.Exists(f)) k = File.ReadLines(f).FirstOrDefault();
        return string.IsNullOrWhiteSpace(k) ? null : k.Trim();
    }

    /// <summary>Short result from a script's summary line, or null when the line is not one.</summary>
    public static string? Result(string line)
    {
        if (TotalLine().Match(line) is { Success: true } t)
        {
            int changed = int.Parse(t.Groups[2].Value), added = int.Parse(t.Groups[3].Value);
            return (changed, added) switch
            {
                (0, 0) => "no change", (0, _) => $"{added:N0} new", (_, 0) => $"{changed:N0} updated", _ => $"{added:N0} new, {changed:N0} updated",
            };
        }
        if (TranslatedLine().Match(line) is { Success: true } tr) return tr.Groups[1].Value + " translated" + (tr.Groups[2].Value == "0" ? "" : $", {tr.Groups[2].Value} left");
        if (LuaLine().Match(line) is { Success: true } l)
            return (l.Groups[1].Value == "0" ? "no change" : l.Groups[1].Value + " written") + (l.Groups[3].Value == "0" ? "" : $", {l.Groups[3].Value} FAILED");
        if (PushLine().Match(line) is { Success: true } w) return w.Groups[2].Success ? w.Groups[2].Value : w.Groups[1].Value;
        if (WaitLine().Match(line) is { Success: true } d) return d.Groups[1].Value == "0" ? "no change" : d.Groups[1].Value + " to decrypt";
        int arrow = line.IndexOf(" -> ", StringComparison.Ordinal);   // build scripts: "1234 families -> path (KB)"
        return arrow > 0 && line[0] is not ('[' or '{') ? line[..arrow].Split(',')[0] : null;
    }

    public static (int Done, int Total)? Progress(string line) =>
        ProgressLine().Match(line) is { Success: true } m ? (int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value)) : null;

    /// <summary>Exit code. onLine is called on background threads.</summary>
    public async Task<int> Run(Job job, Action<string> onLine, CancellationToken stop)
    {
        var info = new ProcessStartInfo(Python)
        {
            WorkingDirectory = repo, UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardOutputEncoding = System.Text.Encoding.UTF8, StandardErrorEncoding = System.Text.Encoding.UTF8,
        };
        info.ArgumentList.Add("-u");
        info.ArgumentList.Add(Path.Combine(repo, "tools", job.Script));
        foreach (var a in job.Args) info.ArgumentList.Add(a);
        var env = info.Environment;
        foreach (var k in (string[])["PYTHONHOME", "PYTHONPATH", "GS_REGION", "GS_LUA_KEY"]) env.Remove(k);
        env["PYTHONUTF8"] = "1";
        env["PYTHONNOUSERSITE"] = "1";
        env["PYTHONDONTWRITEBYTECODE"] = "1";
        env["GS_GAME_DATA"] = gameData;
        if (job.Japan) env["GS_REGION"] = "Japan";
        if (job.NeedsLuaKey) env["GS_LUA_KEY"] = LuaKey();

        using var p = new Process { StartInfo = info };
        lock (gate)
        {
            if (stop.IsCancellationRequested) return -1;
            p.Start();
            process = p;
        }
        async Task Pump(StreamReader r) { while (await r.ReadLineAsync() is { } line) if (line.Trim().Length > 0) onLine(line); }
        await Task.WhenAll(Pump(p.StandardOutput), Pump(p.StandardError));
        await p.WaitForExitAsync();
        lock (gate) process = null;
        return p.ExitCode;
    }

    public void Kill()
    {
        lock (gate)
        {
            try { process?.Kill(entireProcessTree: true); }
            catch (Exception e) when (e is InvalidOperationException or Win32Exception) { }   // just ended
        }
    }
}
