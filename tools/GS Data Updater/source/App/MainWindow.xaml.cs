using System.Collections.Concurrent;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace GSDataUpdater;

/// <summary>New and changed files of one game, as the lists show them.</summary>
public class FileList(Region region) : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    public string Key => region.Key;
    public string Name => region.Name;
    public BitmapSource? Banner { get; private set; }
    public bool NoBanner => Banner == null;
    public string Summary { get; private set; } = "";
    public void Say(string summary) { Summary = summary; PropertyChanged?.Invoke(this, new("")); }

    /// <summary>Newest news banner of this game, in the usual wide shape.</summary>
    public async Task LoadBanner(string gameData)
    {
        string folder = Path.Combine(gameData, region.GameFolder, "dlc", "ARTICLE_CACHE_STORAGE");
        Banner = await Task.Run(() =>
        {
            if (!Directory.Exists(folder)) return null;
            foreach (var f in new DirectoryInfo(folder).GetFiles("*.png", SearchOption.AllDirectories).OrderByDescending(f => f.LastWriteTimeUtc))
            {
                try
                {
                    using var s = f.OpenRead();
                    var frame = BitmapDecoder.Create(s, BitmapCreateOptions.None, BitmapCacheOption.OnLoad).Frames[0];
                    if ((double)frame.PixelWidth / frame.PixelHeight is < 2.9 or > 3.4) continue;
                    frame.Freeze();
                    return (BitmapSource)frame;
                }
                catch (Exception e) when (e is IOException or NotSupportedException or FileFormatException or UnauthorizedAccessException) { }   // not a picture: try the next
            }
            return null;
        });
        PropertyChanged?.Invoke(this, new(""));
    }

    public ObservableCollection<FileRow> Data { get; } = [];
    public ObservableCollection<ObservableCollection<FileRow>> Images { get; } = [];   // rows of 5, so only rows on screen are built
    public int ImageCount { get; private set; }
    /// <summary>Nothing new: the pictures are the newest ones already in the repo.</summary>
    public bool ShowsNewest { get; set; }

    public void Add(FileRow row)
    {
        if (!row.IsImage) { Data.Add(row); return; }
        if (ImageCount++ % 5 == 0) Images.Add([]);
        Images[^1].Add(row);
    }

    public void Clear() { Data.Clear(); Images.Clear(); ImageCount = 0; ShowsNewest = false; }
}

public partial class MainWindow : Window
{
    // <Home>\GS Data Updater.exe, <Home>\app\*.dll
    public static readonly string Home = Path.GetDirectoryName(Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory))!;

    enum Mode { Check, Update, Build, Translate, Push }

    readonly Settings settings = Settings.Load();
    readonly Steps steps = new();
    readonly Dictionary<string, FileList> lists = Steps.Regions.ToDictionary(r => r.Key, r => new FileList(r));
    readonly ConcurrentQueue<(Job Job, string Line)> output = new();
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(120) };
    CancellationTokenSource? stop;   // not null = running
    ScriptRunner? runner;
    Mode mode;
    string region = "GL";
    int jobIndex, jobCount;
    bool closing;
    bool copied;   // the lists show what the last update copied, not what a check found

    public MainWindow()
    {
        InitializeComponent();
        Application.Current.ThemeMode = settings.Mode();
        ShowTheme();
        Logo.Source = BitmapDecoder.Create(new Uri("pack://application:,,,/GSDataUpdater;component/app.ico"), BitmapCreateOptions.None, BitmapCacheOption.OnLoad).Frames.MaxBy(f => f.PixelWidth);
        SameDateMenu.IsChecked = settings.IgnoreSameDate;
        Height = Math.Min(960, SystemParameters.WorkArea.Height);
        UpdateRows.ItemsSource = steps.UpdateRows;
        BuildRows.ItemsSource = steps.BuildRows;
        PushRows.ItemsSource = new[] { steps.PushRow };
        ShowMessage();
        (ShowGL.DataContext, ShowJP.DataContext) = (lists["GL"], lists["JP"]);
        timer.Tick += (_, _) => Drain();
        ShowRegion();
        ShowState();
        Loaded += Start;
        Closing += OnClosing;
    }

    async void Start(object sender, RoutedEventArgs e)
    {
        if (settings.NeedsSetup() && !AskFolders()) { ShowState(); return; }
        LoadBanners();
        await Run(Mode.Check);
    }

    void LoadBanners() { foreach (var l in lists.Values) _ = l.LoadBanner(settings.From); }

    bool AskFolders()
    {
        if (new SetupWindow(settings) { Owner = this }.ShowDialog() != true)
        {
            if (settings.NeedsSetup()) Status.Text = "Pick the folders first: Settings > From and to folders.";
            return false;
        }
        Save();
        return true;
    }

    void Save()
    {
        try { settings.Save(); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Status.Text = "Settings not saved: " + ex.Message; }
    }

    void ShowState()
    {
        bool idle = stop == null, ready = idle && !settings.NeedsSetup();
        UpdateButton.IsEnabled = BuildButton.IsEnabled = ready;
        PushButton.IsEnabled = ready && PushWaits && UpdateMessage != "";
        PushKind.IsEnabled = PushGame.IsEnabled = PushName.IsEnabled = idle;
        TranslateButton.IsEnabled = ready && TranslateButton.Tag is > 0;
        ChangeButton.IsEnabled = FoldersMenu.IsEnabled = SameDateMenu.IsEnabled = idle;
        StopButton.IsEnabled = !idle && !stop!.IsCancellationRequested;
        (FromText.Text, ToText.Text) = (settings.From, settings.To);
        CommandManager.InvalidateRequerySuggested();
    }

    async Task Run(Mode what)
    {
        if (stop != null) return;
        if (settings.NeedsSetup()) { Status.Text = "A folder is gone. Check them under Settings > From and to folders."; ShowState(); return; }
        stop = new();
        mode = what;
        runner = new(settings.From, settings.To);
        var jobs = what switch { Mode.Check => steps.Check(), Mode.Update => steps.Update(settings.IgnoreSameDate), Mode.Build => steps.Build(), Mode.Push => steps.Push(UpdateMessage, GameKey), _ => steps.Translate() };
        if (what != Mode.Push) jobs.AddRange(steps.Waiting());
        steps.PushRow.Clear();
        (jobIndex, jobCount) = (0, jobs.Count);
        bool game = what is Mode.Check or Mode.Update;
        if (what != Mode.Push) foreach (var row in game ? steps.UpdateRows : steps.BuildRows) if (what != Mode.Translate || row == steps.TranslateRow) row.Clear();
        (left, lastLine) = (0, "");
        if (game) foreach (var l in lists.Values) l.Clear();
        if (game) copied = what == Mode.Update;
        Log.Clear();
        Bar.Value = 0;
        ShowCounts();
        ShowState();
        timer.Start();
        string? failed = null;
        bool skippedLua = false;
        foreach (var job in jobs)
        {
            if (stop.IsCancellationRequested) break;
            bool waiting = job.Script == Steps.PushScript, pushing = waiting && job.Args[0] == "--message";
            Status.Text = pushing ? "Commit and push..." : $"{(what == Mode.Check ? "Checking" : job.Row.Title)}  ·  {job.Region}";
            Log.AppendText(pushing ? $"===== {UpdateMessage} =====\n" : $"===== {job.Region} {job.Row.Title} =====\n");
            if (job.NeedsLuaKey && runner.LuaKey() == null) { job.Cell.Set("skipped, no key", "warn"); skippedLua = true; }
            else
            {
                job.Cell.Set(pushing ? "pushing" : what == Mode.Check || waiting ? "checking" : "running", "run");
                result = null;
                int code;
                try { code = await runner.Run(job, line => output.Enqueue((job, line)), stop.Token); }
                catch (Exception ex) when (ex is Win32Exception or IOException or InvalidOperationException) { output.Enqueue((job, ex.Message)); code = -1; }
                Drain();
                if (stop.IsCancellationRequested) { job.Cell.Set("stopped", "warn"); break; }
                if (code != 0 && waiting && !pushing) { job.Cell.Set("not known, see the log", "warn"); Bar.Value = (double)++jobIndex / jobCount; continue; }   // no git: the other steps still work
                if (code != 0) { job.Cell.Set("FAILED", "bad"); failed = $"{job.Row.Title} ({job.Region})"; break; }
                string text = result ?? "done";
                job.Cell.Set(text, text.Contains("FAILED") ? "bad" : waiting ? (text is "nothing to push" or "done" ? "done" : "todo") : what == Mode.Check && text != "no change" ? "todo" : "done");
            }
            Bar.Value = (double)++jobIndex / jobCount;
        }
        timer.Stop();
        bool stopped = stop.IsCancellationRequested;
        int found = lists.Values.Sum(l => l.ImageCount + l.Data.Count);
        Status.Text =
            stopped ? "Stopped. Files written so far are kept." :
            failed != null ? $"{failed} failed. Nothing after it was run. See the log." :
            what == Mode.Check ? (found == 0 ? "No new game files found." : $"{found:N0} new or updated files for the repo.") + (notCompared ? " Files with another date are compared in the update." : "") :
            what == Mode.Update ? "Done. Next: step 3 to push it. New Japan data: step 2 first." + (skippedLua ? " Lua was skipped: put the key in tools\\lua_key.txt." : "") :
            what == Mode.Translate ? $"Done: {steps.TranslateRow.JP.Text}. Look them over in the JP English tab, then push in step 3." :
            what == Mode.Push ? $"Pushed: {UpdateMessage}. GitHub now builds the site data, about 5 to 10 minutes." :
            left > 0 ? $"Done, but {left:N0} JP lines have no English yet." : "Done. Next: step 3 to push it.";
        if (failed != null && what is Mode.Translate or Mode.Push) Status.Text = lastLine;   // says what LM Studio needs / why it was not pushed
        if (failed != null) Tabs.SelectedItem = LogTab;
        if (game) await LoadNewest();
        else if (what != Mode.Push) await LoadPreview();
        if (what == Mode.Push && failed == null && !stopped) PushName.Text = "";
        PickGame();
        notCompared = false;
        stop = null;
        runner = null;
        ShowCounts();
        ShowState();
        if (closing) { Close(); return; }
        if (what != Mode.Build || stopped || failed != null || left == 0) return;
        steps.TranslateRow.JP.Set($"{left:N0} still Japanese", "todo");
        if (AskTranslate(left)) await Run(Mode.Translate);
    }

    /// <summary>"Do you want to translate the new JP units and equips?"</summary>
    bool AskTranslate(int lines) => MessageBox.Show(this,
        $"{lines:N0} lines of new JP units and equips have no English yet.\nTranslate them now?\n\n" +
        $"LM Studio on this PC does it: free and offline, about {Math.Max(1, lines / 25)} min. Names and wording follow Global's own text. " +
        "You can stop at any time and go on later.",
        "Translate new JP units and equips", MessageBoxButton.YesNo, MessageBoxImage.Question) == MessageBoxResult.Yes;

    int left;             // lines the English builds left in Japanese
    string lastLine = "";
    string? result;       // summary line of the running script
    bool notCompared;

    /// <summary>Show what the scripts printed since the last call.</summary>
    void Drain()
    {
        var text = new StringBuilder();
        while (output.TryDequeue(out var o))
        {
            var (job, line) = o;
            if (ScriptRunner.Progress(line) is { } p)
            {
                Bar.Value = (jobIndex + p.Done / Math.Max(p.Total, 1.0)) / jobCount;
                Status.Text = $"{(mode == Mode.Check ? "Checking" : job.Row.Title)}  ·  {job.Region}  ·  {p.Done:N0} of {p.Total:N0} {(mode == Mode.Translate ? "lines" : "files")}";
                continue;
            }
            if (job.IsSync && line.Length > 3 && line[0] == '@' && line[2] == ' ')
            {
                string game = Steps.Regions.First(r => r.Key == job.Region).GameFolder;
                lists[job.Region].Add(new(line[1] == '+', line[3..], Path.Combine(settings.From, game, "dlc")));
                continue;
            }
            left += ScriptRunner.Left(line);
            lastLine = line;
            notCompared |= line.Contains("not compared yet");
            result ??= ScriptRunner.Result(line);   // the first one is the main result
            text.Append(line).Append('\n');
        }
        if (text.Length > 0) { Log.AppendText(text.ToString()); Log.ScrollToEnd(); }
        ShowCounts();
    }

    /// <summary>A game without new pictures shows the newest ones in the repo instead of an empty page.</summary>
    async Task LoadNewest()
    {
        foreach (var r in Steps.Regions)
        {
            if (lists[r.Key].ImageCount > 0) continue;
            string root = Path.Combine(settings.To, "dlc", r.Name);
            var newest = await Task.Run(() => Directory.Exists(root)
                ? new DirectoryInfo(root).EnumerateFiles("*", SearchOption.AllDirectories)
                    .Select(f => (f.LastWriteTimeUtc, Row: new FileRow(false, Path.GetRelativePath(root, f.FullName), root)))
                    .Where(f => f.Row.IsImage).OrderByDescending(f => f.LastWriteTimeUtc).Take(300).Select(f => f.Row).ToList()
                : []);
            newest.ForEach(lists[r.Key].Add);
            lists[r.Key].ShowsNewest = true;
        }
    }

    void ShowRegion()
    {
        ShowGL.IsChecked = region == "GL";
        ShowJP.IsChecked = region == "JP";
        Images.ItemsSource = lists[region].Images;
        Files.ItemsSource = lists[region].Data;
        ShowCounts();
    }

    void ShowCounts()
    {
        var l = lists[region];
        int found = l.ShowsNewest ? 0 : l.ImageCount;
        ImagesTab.Header = $"Images ({found:N0})";
        DataTab.Header = $"Data and other files ({l.Data.Count:N0})";
        foreach (var x in lists.Values)
        {
            int n = (x.ShowsNewest ? 0 : x.ImageCount) + x.Data.Count;
            x.Say(n > 0 ? $"{n:N0} {(copied ? "copied" : "new or updated")}" : stop != null ? "Checking..." : "Up to date");
        }
        string where = copied ? "Copied to the repo just now" : "Not in the repo yet";
        ImagesNote.Text = l.ShowsNewest ? $"No new {region} images. These are the newest ones in the repo." : found > 0 ? where : "Looking for new images...";
        DataNote.Text = l.Data.Count > 0 ? where : stop != null ? "Looking for new files..." : $"No new {region} files. Databases and Lua are listed in step 1.";
    }

    async void StartUpdate(object sender, RoutedEventArgs e) => await Run(Mode.Update);
    async void StartBuild(object sender, RoutedEventArgs e) => await Run(Mode.Build);

    // ---- step 3: name the update, commit, push ----
    string GameKey => PushGame.SelectedIndex switch { 0 => "GL", 1 => "JP", _ => "" };
    static int Waits(StepCell c) => int.TryParse(c.Text.Split(' ')[0], out int n) ? n : 0;
    static string Count(int n) => $"{n:N0} file{(n == 1 ? "" : "s")}";
    /// <summary>Files of the picked game, and those that keep waiting.</summary>
    (int Go, int Stay) Picked
    {
        get
        {
            int gl = Waits(steps.PushRow.GL), jp = Waits(steps.PushRow.JP);
            return GameKey switch { "GL" => (gl, jp), "JP" => (jp, gl), _ => (gl + jp, 0) };
        }
    }
    bool OnlyUnpushed => Picked.Go == 0 && (steps.PushRow.GL.Text + steps.PushRow.JP.Text).Contains("not pushed yet");
    bool PushWaits => Picked.Go > 0 || OnlyUnpushed;
    /// <summary>"New update: Gachiakuta (Global)"</summary>
    string UpdateMessage
    {
        get
        {
            string kind = PushKind.Text.Trim(), name = PushName.Text.Trim(), what = kind == "" ? name : name == "" ? kind : $"{kind}: {name}";
            return what == "" ? "" : $"{what} ({PushGame.Text})";
        }
    }

    void ShowMessage()
    {
        var (go, stay) = Picked;
        string other = GameKey == "GL" ? "Japan" : "Global";
        PushText.Text = (UpdateMessage == "" ? "Pick or type what is new." : UpdateMessage) + (stay > 0 ? $"\n{other}: {Count(stay)} not included" : "");
        PushButton.Content = go > 0 ? $"Commit + push {Count(go)}" : "Commit + push";
    }
    void MessageChanged(object sender, RoutedEventArgs e) { if (IsInitialized) Dispatcher.BeginInvoke(() => { ShowMessage(); ShowState(); }); }   // after the box took the pick

    /// <summary>The game with the most waiting files, or both when both have many: a few news files are not an update.</summary>
    void PickGame()
    {
        int gl = Waits(steps.PushRow.GL), jp = Waits(steps.PushRow.JP);
        if (gl + jp > 0) PushGame.SelectedIndex = Math.Min(gl, jp) * 5 > Math.Max(gl, jp) ? 2 : gl >= jp ? 0 : 1;
        ShowMessage();
    }

    async void StartPush(object sender, RoutedEventArgs e)
    {
        var (go, stay) = Picked;
        string files = OnlyUnpushed ? "The last commit is not on GitHub yet. It will be pushed."
            : $"{PushGame.Text}: {Count(go)}\nCommit name: {UpdateMessage}" + (stay > 0 ? $"\n\n{(GameKey == "GL" ? "Japan" : "Global")} keeps {Count(stay)} for its own push." : "");
        if (MessageBox.Show(this, files + "\n\nPush it to GitHub? The website will use it.", "Commit and push", MessageBoxButton.YesNo, MessageBoxImage.Question) == MessageBoxResult.Yes)
            await Run(Mode.Push);
    }
    async void CheckAgain(object sender, ExecutedRoutedEventArgs e) => await Run(Mode.Check);
    void CanStart(object sender, CanExecuteRoutedEventArgs e) => e.CanExecute = UpdateButton.IsEnabled;

    void StopRun(object sender, RoutedEventArgs e)
    {
        stop?.Cancel();
        runner?.Kill();
        ShowState();
    }

    async void ChangeFolders(object sender, RoutedEventArgs e)
    {
        if (stop != null || !AskFolders()) return;
        LoadBanners();
        preview = null;
        ShowPreview();
        await Run(Mode.Check);
    }

    // ---- JP English tab ----
    Preview? preview;

    async void TabChanged(object sender, SelectionChangedEventArgs e)
    {
        if (e.OriginalSource == Tabs && Tabs.SelectedItem == EnglishTab && preview == null && !settings.NeedsSetup()) await LoadPreview();
    }

    async Task LoadPreview()
    {
        try { preview = await Task.Run(() => Preview.Load(settings.To)); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidOperationException or FormatException)
        {
            preview = null;
            Log.AppendText("JP English: " + ex + "\n");
        }
        ShowPreview();
    }

    void ShowPreview()
    {
        if (!IsInitialized) return;
        int? open = (InfoList.SelectedItem as InfoItem)?.Id;
        string q = InfoSearch.Text.Trim();
        var all = ShowUnits.IsChecked == true ? preview?.Units : preview?.Equips;
        var shown = (all ?? []).Where(i => (OnlyLeft.IsChecked != true && OnlyDraft.IsChecked != true || OnlyLeft.IsChecked == true && i.HasLeft || OnlyDraft.IsChecked == true && i.AnyDraft) && (q == "" || i.Id.ToString() == q
            || i.Name.English.Contains(q, StringComparison.OrdinalIgnoreCase) || i.Name.Japanese.Contains(q, StringComparison.OrdinalIgnoreCase))).ToList();
        InfoList.ItemsSource = shown;
        InfoList.SelectedItem = shown.Find(i => i.Id == open) ?? shown.FirstOrDefault();
        int lines = preview == null ? 0 : preview.Units.Concat(preview.Equips).SelectMany(i => i.LeftLines).Distinct().Count();
        TranslateButton.Content = lines > 0 ? $"Translate {lines:N0} line{(lines == 1 ? "" : "s")}" : "All in English";
        TranslateButton.Tag = lines;
        InfoEmpty.Text = preview == null ? "Loading..." : shown.Count > 0 ? "" : OnlyLeft.IsChecked == true && OnlyDraft.IsChecked != true && q == "" ? "Nothing left in Japanese." : "Nothing found.";
        ShowState();
    }

    void InfoPicked(object sender, SelectionChangedEventArgs e) => InfoPanel.ScrollToTop();
    void PreviewFilter(object sender, RoutedEventArgs e) => ShowPreview();
    async void StartTranslate(object sender, RoutedEventArgs e) { if (AskTranslate((int)TranslateButton.Tag)) await Run(Mode.Translate); }

    void PickSameDate(object sender, RoutedEventArgs e) { settings.IgnoreSameDate = SameDateMenu.IsChecked; Save(); }

    void PickRegion(object sender, RoutedEventArgs e)
    {
        region = (string)((FrameworkElement)sender).Tag;
        ShowRegion();
    }

    void PickTheme(object sender, RoutedEventArgs e)
    {
        settings.Theme = (string)((MenuItem)sender).Tag;
        Application.Current.ThemeMode = settings.Mode();
        ShowTheme();
        Save();
    }

    void ShowTheme()
    {
        foreach (MenuItem m in ThemeMenu.Items) m.IsChecked = (string)m.Tag == settings.Theme;
    }

    void ShowImages(object sender, RoutedEventArgs e) => Tabs.SelectedItem = ImagesTab;
    void ShowData(object sender, RoutedEventArgs e) => Tabs.SelectedItem = DataTab;
    void ShowHelp(object sender, ExecutedRoutedEventArgs e) => new HelpWindow { Owner = this }.ShowDialog();
    void ShowEnglish(object sender, RoutedEventArgs e) => Tabs.SelectedItem = EnglishTab;
    void ShowLog(object sender, RoutedEventArgs e) => Tabs.SelectedItem = LogTab;
    void OpenRepo(object sender, RoutedEventArgs e) => Open(settings.To);
    void OpenGameData(object sender, RoutedEventArgs e) => Open(settings.From);
    void Exit(object sender, RoutedEventArgs e) => Close();
    void OpenFile(object sender, RoutedEventArgs e) => Open(((FileRow)((FrameworkElement)sender).DataContext).FullPath);

    void Open(string path)
    {
        try { Process.Start(new ProcessStartInfo(path) { UseShellExecute = true })?.Dispose(); }
        catch (Exception ex) when (ex is Win32Exception or IOException) { Status.Text = ex.Message; }
    }

    void OnClosing(object? sender, CancelEventArgs e)
    {
        if (stop == null) return;
        e.Cancel = true;   // closes by itself once the script has ended
        if (mode != Mode.Check && !closing && MessageBox.Show(this, "Stop the running step and close? Files written so far are kept.", Title,
                MessageBoxButton.YesNo, MessageBoxImage.Question) != MessageBoxResult.Yes) return;
        closing = true;
        if (stop == null) { Dispatcher.BeginInvoke(Close); return; }   // finished while the question was open
        StopRun(this, new());
    }
}
