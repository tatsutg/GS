using System.IO;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using System.Windows.Media.Imaging;

namespace GSDataUpdater;

/// <summary>One text on the info panel: what the site shows in English, and the Japanese it comes from.</summary>
public record InfoText(string English, string Japanese, bool Draft)
{
    public bool Left => Preview.HasJapanese(English);
    public bool HasText => English != "";
    public bool Translated => English != Japanese;
}

public record InfoCard(string Label, InfoText Title, InfoText Text)
{
    /// <summary>"" = Global's or hand-made English.</summary>
    public string Badge => Title.Left || Text.Left ? "Japanese" : Title.Draft || Text.Draft ? "AI translation" : "";
    public bool HasBadge => Badge != "";
}

public record InfoForm(string Name, List<InfoCard> Cards) { public bool HasName => Name != ""; }

public class InfoItem
{
    public required InfoText Name { get; init; }
    public required string Sub { get; init; }
    public required string ThumbPath { get; init; }
    public required string ArtPath { get; init; }
    public required List<InfoForm> Forms { get; init; }
    public required int Id { get; init; }
    public string Released { get; init; } = "";
    IEnumerable<InfoText> Texts => Forms.SelectMany(f => f.Cards).SelectMany(c => new[] { c.Title, c.Text }).Append(Name);
    public IEnumerable<string> LeftLines => Texts.Where(t => t.Left).Select(t => t.Japanese);
    public bool HasLeft => LeftLines.Any();
    public bool AnyDraft => Texts.Any(t => t.Draft);
    public bool HasDraft => !HasLeft && AnyDraft;
    public string State => LeftLines.Distinct().Count() is > 0 and var n ? $"{n} Japanese" : HasDraft ? "AI translation" : "\u2713";
    public BitmapSource? Thumb => Picture(ThumbPath, 96);
    public BitmapSource? Art => Picture(ArtPath, 0);

    static BitmapImage? Picture(string path, int width)
    {
        if (!File.Exists(path)) return null;
        try
        {
            var b = new BitmapImage();
            b.BeginInit();
            b.CacheOption = BitmapCacheOption.OnLoad;
            b.CreateOptions = BitmapCreateOptions.IgnoreImageCache;
            b.DecodePixelWidth = width;
            b.UriSource = new Uri(path);
            b.EndInit();
            b.Freeze();
            return b;
        }
        catch (Exception e) when (e is IOException or NotSupportedException or FileFormatException or UnauthorizedAccessException) { return null; }
    }
}

/// <summary>JP units and equips as the site shows them with the "English" text option: the repo's JP data with its
/// English file laid over it (same rule as js/unitsv2.js and js/equipsv2.js on the site).</summary>
public partial class Preview
{
    [GeneratedRegex(@"[ぁ-んァ-ヶ一-龯々〆]")] private static partial Regex Japanese();
    [GeneratedRegex(@"^(.+?) Detail$|^(D\.A \d+) Detail-(\d+)$")] private static partial Regex DetailKey();
    [GeneratedRegex(@"/main/(dlc/.+)$")] private static partial Regex RepoUrl();
    public static bool HasJapanese(string s) => Japanese().IsMatch(s);

    public List<InfoItem> Units { get; private init; } = [];
    public List<InfoItem> Equips { get; private init; } = [];

    readonly HashSet<string> drafts = [];

    public static Preview Load(string repo)
    {
        string others = Path.Combine(repo, "dlc", "Japan", "_DATABASE", "others"), auto = Path.Combine(repo, "tools", "jp_en_auto.json");
        JsonNode? Read(string f) => File.Exists(f) ? JsonNode.Parse(File.ReadAllText(f)) : null;
        JsonNode? units = Read(Path.Combine(others, "unitsv2_detail.json")), unitsEn = Read(Path.Combine(others, "unitsv2_en.json"))?["units"],
            equips = Read(Path.Combine(others, "equipsv2_detail.json")), equipsEn = Read(Path.Combine(others, "equipsv2_en.json"));
        var p = new Preview();
        foreach (var t in Read(auto)?["t"] as JsonObject ?? []) p.drafts.Add((string)t.Value!);
        foreach (var u in units as JsonObject ?? []) p.Units.Add(p.Unit(repo, int.Parse(u.Key), u.Value!.AsObject(), unitsEn?[u.Key] as JsonObject));
        foreach (var e in equips?["equips"] as JsonArray ?? []) p.Equips.Add(p.Equip(repo, e!.AsObject(), equips!, equipsEn));
        Comparison<InfoItem> newest = (a, b) => string.CompareOrdinal(b.Released, a.Released) is not 0 and var c ? c : b.Id - a.Id;
        p.Units.Sort(newest);
        p.Equips.Sort(newest);
        return p;
    }

    static string Str(JsonNode? n) => n is JsonValue v ? v.ToString().Trim() : "";

    InfoText Text(JsonNode? jp, JsonNode? en)
    {
        string j = Str(jp), e = Str(en);
        return new(e == "" ? j : e, j, drafts.Contains(e));
    }

    InfoItem Unit(string repo, int id, JsonObject u, JsonObject? en)
    {
        // on the site a form is the unit's own record with the form's fields over it
        List<InfoCard> Cards(JsonObject rec, JsonObject? e)
        {
            var cards = new List<InfoCard>();
            foreach (var (key, value) in rec)
            {
                if (DetailKey().Match(key) is { Success: true } m)
                {
                    string name = m.Groups[1].Success ? m.Groups[1].Value : $"{m.Groups[2].Value} Name-{m.Groups[3].Value}";
                    cards.Add(new(name.Replace(" Name-", " / "), Text(rec[name], e?[name]), Text(value, e?[key])));
                }
                else if (key.EndsWith(" Lore"))
                {
                    string name = key.Replace(" Lore", " Name");
                    cards.Add(new(key, Text(rec[name], e?[name]), Text(value, e?[key])));
                }
                else if (key == "V.A") cards.Add(new("Voice actor", Text(null, null), Text(value, e?[key])));
            }
            return [.. cards.Where(c => c.Title.HasText || c.Text.HasText)];
        }
        string rarity = Str(u["Rarity"]);
        var forms = new List<InfoForm> { new(rarity == "" ? "Unit" : rarity, Cards(u, en)) };
        foreach (var f in u["_forms"] as JsonObject ?? [])
            forms.Add(new(Str(f.Value!["Rarity"]) is { Length: > 0 } r ? r : f.Key, Cards(f.Value!.AsObject(), en?["_forms"]?[f.Key] as JsonObject)));
        string thumb = Str(u["Unit ID"]);
        string art = u.Where(k => k.Key.EndsWith("★ Art")).Select(k => RepoUrl().Match(Str(k.Value))).LastOrDefault(m => m.Success)?.Groups[1].Value ?? "";
        return new()
        {
            Id = id, Released = Str(u["rel"]).TrimStart('~'),   // "~2021-12-31" = around that day
            Name = Text(u["Name"], en?["Name"]), Forms = forms,
            Sub = string.Join("  \u00b7  ", new[] { Str(u["Type"]), Str(u["Race"]), rarity, Str(u["rel"]).Split('T')[0] }.Where(s => s != "")),
            ThumbPath = Path.Combine(repo, "dlc", "Japan", "unit", "thumbnail", thumb),
            ArtPath = art == "" ? "" : Path.Combine(repo, art.Replace("dlc/unit/", "dlc/Japan/unit/")),
        };
    }

    InfoItem Equip(string repo, JsonObject e, JsonNode data, JsonNode? en)
    {
        int id = (int)e["b"]!;
        var o = en?["equips"]?[$"{id}"];
        var top = e["st"]!.AsArray()[^1]!.AsArray();
        InfoText Named(string map, JsonNode? key) => Text(data[map]?[Str(key)], en?[map]?[Str(key)]);
        InfoCard Skill(string label, JsonNode? key) =>
            new(label, Text(data["skills"]?[Str(key)]?[0], en?["skills"]?[Str(key)]?["0"]), Text(data["skills"]?[Str(key)]?[1], en?["skills"]?[Str(key)]?["1"]));
        var cards = new List<InfoCard> { Skill("Equip skill", top[6]) };
        cards.AddRange((top[7] as JsonArray ?? []).Select(a => Skill("Ability", a)));
        var none = Text(null, null);
        cards.Add(new("Lore", none, Text(e["lore"], o?["lore"])));
        InfoCard Joined(string label, IEnumerable<InfoText> t)
        {
            var l = t.Where(x => x.HasText).Distinct().ToList();
            return new(label, none, new(string.Join(", ", l.Select(x => x.English)), string.Join(", ", l.Select(x => x.Japanese)), l.Any(x => x.Draft)));
        }
        cards.Add(Joined("Tags", (e["tags"] as JsonArray ?? []).Select(t => Named("tagNames", t))));
        cards.Add(Joined("Materials", e["st"]!.AsArray().Select(s => s![10]).OfType<JsonArray>().SelectMany(c => c[1] as JsonArray ?? []).Select(m => Named("mats", m![0]))));
        string image = Str(top[2]);
        return new()
        {
            Id = id, Released = Str(e["rel"]), Name = Text(e["n"], o?["n"]), Forms = [new("", [.. cards.Where(c => c.Title.HasText || c.Text.HasText)])],
            Sub = string.Join("  \u00b7  ", new[] { "\u2605" + Str(e["r"]), Str(e["t"]), Str(e["rel"]).Split('T')[0] }.Where(s => s != "")),
            ThumbPath = Path.Combine(repo, "dlc", "Japan", "item", "thumbnail", $"item_thumbnail_{image}.png"),
            ArtPath = Path.Combine(repo, "dlc", "Japan", "item", "detail", $"item_detail_{image}.png"),
        };
    }
}
