using System.Windows;
using System.Windows.Input;
using System.Windows.Media.Imaging;

namespace GSDataUpdater;

public record HelpMark(int Number, string Text);

/// <summary>Picture = help\*.png, made from the real app by make_help.py. The numbers in it are the marks below it.</summary>
public class HelpTopic(string title, string intro, string picture, params string[] marks)
{
    public string Title => title;
    public string Intro => intro;
    public BitmapSource Picture { get; } = BitmapFrame.Create(new Uri($"pack://application:,,,/GSDataUpdater;component/help/{picture}.png"), BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
    public double Width => Picture.PixelWidth / 1.25;   // the pictures are taken at 125 %
    public List<HelpMark> Marks { get; } = [.. marks.Select((m, i) => new HelpMark(i + 1, m))];
}

public partial class HelpWindow : Window
{
    public HelpWindow()
    {
        InitializeComponent();
        Topics.ItemsSource = new HelpTopic[]
        {
            new("Step 1: Update game data", "Copies what is new in your game data folder to the GS repo.", "step1",
                "The app checks by itself when it opens. A dot means something new is waiting.",
                "A green tick means done, or nothing new.",
                "Press this to copy the new files."),
            new("Step 2: Build JP data + English", "Makes the files the website reads. Do it after step 1.", "step2",
                "Units, equips, summons and quests, each in its own row.",
                "New Japanese text that Global does not have yet. At the end the app asks if you want to translate it.",
                "Press this to build."),
            new("Step 3: Commit + push", "Sends the new files to GitHub, so the website shows them.", "step3",
                "How many files wait, for each game.",
                "What is new, and which game to push: Global, Japan or both. The other game keeps waiting for its own push.",
                "The name of the update, like Gachiakuta. The line below shows how it will read on GitHub.",
                "Press this to push. If it fails, for example offline, press it again later."),
            new("Global and Japan", "Click a picture to choose whose new files the tabs below show.", "games",
                "Blue border: this one is shown now.",
                "How many files are new.",
                "Images: the new pictures. Click one to open it."),
            new("JP English: not translated yet", "This tab shows units and equips like the website does with Japan server + English.", "left",
                "Red \"1 Japanese\": one text of this equip is still in Japanese.",
                "English on top, grey Japanese below: translated. The grey is only the original, so you can compare.",
                "Only Japanese, with a red \"Japanese\" label: not translated yet.",
                "Press this to translate all that is left. It needs LM Studio on this PC (free, offline)."),
            new("JP English: translated", "The same equip after translating.", "done",
                "Blue \"AI translation\": the AI wrote this one. Check names and he / she.",
                "English on top: this is what the website shows. No label means it is Global's own text or made by hand.",
                "Grey Japanese below: the original."),
        };
    }

    void CloseHelp(object sender, ExecutedRoutedEventArgs e) => Close();
}
