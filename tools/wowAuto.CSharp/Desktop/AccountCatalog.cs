using System.Text.RegularExpressions;
using WowAutoFight;

namespace WowAuto.Desktop;

internal sealed record CharacterRecord(string Account, string Name, string Realm, string DisplayRealm,
    int? Level, int? FreeBagSlots, int? ClassId, long? RecordedAt, string? Professions, string? SecondarySkills, string? BindLocation)
{
    public string? LegacyName { get; init; }
    public string? LegacyRealm { get; init; }
    public int? BoostedRestSeconds { get; init; }
    public string FullName => (LegacyName ?? Name) + "-" + DisplayRealm;
    public string MenuName => Name.Replace(" ", "");
    public string MenuFullName => FullName.Replace(" ", "");
}

internal static partial class AccountCatalog
{
    public static CharacterRecord[] Read(Client client) => ReadDirectory(Path.GetDirectoryName(client.Path)!);

    public static CharacterRecord[] ReadDirectory(string directory) => ReadCatalog(directory).Records;

    public static string RegionalRealmLabel(CharacterRecord record)
    {
        string? scope = RegionalScope(record.Realm) ? record.Realm : LegacyScope(record.Realm);
        return scope == "PvP" ? "PVP" : scope ?? record.DisplayRealm;
    }

    public static (CharacterRecord[] Records, IReadOnlyDictionary<string, int> RealmLevels) ReadCatalog(string directory)
    {
        var records = new List<CharacterRecord>();
        var levels = new Dictionary<string, (int? Level, long RecordedAt)>(StringComparer.Ordinal);
        if (directory.Length > 0)
        {
            var root = new DirectoryInfo(Path.Combine(directory, "WTF", "Account"));
            foreach (DirectoryInfo account in Subdirectories(root))
            {
                var saved = new DirectoryInfo(Path.Combine(account.FullName, "SavedVariables"));
                var file = new FileInfo(Path.Combine(saved.FullName, "wow_tools.lua"));
                try
                {
                    if (!saved.Exists || !file.Exists || file.Length > 16 * 1024 * 1024 ||
                        (saved.Attributes & FileAttributes.ReparsePoint) != 0 || (file.Attributes & FileAttributes.ReparsePoint) != 0)
                        continue;
                    if (new SavedVariablesReader(File.ReadAllText(file.FullName)).ReadCharacterDatabase() is not { } database)
                        continue;
                    records.AddRange(ReadCharacters(account, database));
                    ReadRealmLevels(database, levels);
                }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
                catch (FormatException) { }
            }
        }
        return (records.ToArray(), levels.Where(item => item.Value.Level.HasValue)
            .ToDictionary(item => item.Key, item => item.Value.Level!.Value, StringComparer.Ordinal));
    }

    private static CharacterRecord[] ReadCharacters(DirectoryInfo account, SavedVariablesReader.Table database)
    {
        if (database.Nested("characters") is not { } characters)
            return [];
        var records = new List<CharacterRecord>();
        foreach (var (key, entry) in characters.OrderBy(item => item.Key, StringComparer.Ordinal))
        {
            if (entry.Table is not { } role || role.Text("name") is not { } name || !SettingsRules.ValidRoleName(name) ||
                role.Text("realm") is not { } realm || !ValidRealm(realm) || key != name + "@" + realm.Replace(" ", ""))
                continue;
            int? classId = role.Integer("classId", 1, 1000);
            string? alias = role.Text("displayRealm");
            records.Add(new(account.Name, name, realm, ValidRealm(alias) ? alias! : realm,
                role.Integer("level", 1, 1000), role.Integer("freeBagSlots", 0, 11000),
                classId is int id && SettingsRules.ClassIds.Contains(id) ? id : null,
                role.Integer64("recordedAt", 1, 253402300799), LimitedText(role.Text("professions"), 4096),
                LimitedText(role.Text("secondarySkills"), 4096), LimitedText(role.Text("bindLocation"), 256))
            {
                BoostedRestSeconds = role.Integer("boostedRestSeconds", 0, int.MaxValue)
            });
        }

        // Directory labels identify the surname of regional characters during the transition from realm names.
        var aliases = ReadDisplayRealms(account);
        var uniqueNames = records.GroupBy(role => role.Name, StringComparer.Ordinal)
            .Where(group => group.Count() == 1).Select(group => group.Key).ToHashSet(StringComparer.Ordinal);
        var regional = new Dictionary<(string Name, string Scope), int>();
        for (int i = 0; i < records.Count; i++)
        {
            CharacterRecord role = records[i];
            int space = role.Name.IndexOf(' ');
            if (space > 0 && RegionalScope(role.Realm))
            {
                string name = role.Name[..space], surname = role.Name[(space + 1)..];
                if (aliases.GetValueOrDefault(name) == surname)
                {
                    regional.Add((name, role.Realm), i);
                    records[i] = role with { DisplayRealm = surname, LegacyName = name };
                }
            }
            else if (role.DisplayRealm == role.Realm && uniqueNames.Contains(role.Name) &&
                aliases.GetValueOrDefault(role.Name) is { } alias)
                records[i] = role with { DisplayRealm = alias };
        }

        var pairs = records.Select((role, index) => (Role: role, Index: index))
            .Where(item => item.Role.LegacyName is null)
            .Select(item => (item.Role, item.Index, Scope: LegacyScope(item.Role.Realm)))
            .Where(item => item.Scope is not null && regional.ContainsKey((item.Role.Name, item.Scope)))
            .GroupBy(item => regional[(item.Role.Name, item.Scope!)]);
        var duplicates = new HashSet<int>();
        foreach (var pair in pairs)
        {
            CharacterRecord current = records[pair.Key];
            var legacy = pair.Where(item => item.Role.DisplayRealm == current.DisplayRealm).ToArray();
            if (legacy.Length != 1)
                continue;
            var (old, oldIndex, _) = legacy[0];
            CharacterRecord latest = old.RecordedAt > current.RecordedAt ? old : current;
            records[pair.Key] = latest with
            {
                Name = current.Name, Realm = current.Realm, DisplayRealm = current.DisplayRealm,
                LegacyName = old.Name, LegacyRealm = old.Realm
            };
            duplicates.Add(oldIndex);
        }
        return records.Where((_, index) => !duplicates.Contains(index)).ToArray();
    }

    public static List<RoleSettings> NormalizeRoles(RoleSettings[] saved, CharacterRecord[] records)
    {
        if (saved.Length == 0 || !records.Any(role => role.LegacyName is not null))
            return new(saved);

        var byIdentity = records.ToDictionary(role => (role.Realm, role.Name));
        var aliases = records.Where(role => role.LegacyName is not null)
            .ToDictionary(role => (role.Realm, Name: role.LegacyName!));
        var roles = new List<RoleSettings>();
        var indices = new Dictionary<(string Realm, string Name), int>();
        foreach (RoleSettings role in saved)
        {
            var identity = (role.Realm, role.Name);
            CharacterRecord? canonical = null;
            if (!byIdentity.ContainsKey(identity) && LegacyScope(role.Realm) is { } scope &&
                aliases.TryGetValue((scope, role.Name), out CharacterRecord? alias) &&
                (alias.LegacyRealm is null || alias.LegacyRealm == role.Realm))
                canonical = alias;

            RoleSettings next = canonical is null ? role : role with { Name = canonical.Name, Realm = canonical.Realm };
            var key = (next.Realm, next.Name);
            if (indices.TryGetValue(key, out int index))
            {
                RoleSettings previous = roles[index];
                // A saved unchecked entry must take effect even if another spelling is still enabled.
                roles[index] = (canonical is null ? next : previous) with { Enabled = previous.Enabled && next.Enabled };
            }
            else
            {
                indices.Add(key, roles.Count);
                roles.Add(next);
            }
        }
        return roles;
    }

    private static bool RegionalScope(string realm) => realm is "PvE" or "PvP" or "RP" or "RP-PvP" or "Hardcore";
    private static string? LegacyScope(string realm) => LegacyRealmName().Match(realm) is { Success: true } match &&
        RegionalScope(match.Groups[1].Value) ? match.Groups[1].Value : null;

    [GeneratedRegex(@"\ACN[0-9]+ Realm [0-9]+ ([A-Za-z-]+)\z")]
    private static partial Regex LegacyRealmName();

    private static Dictionary<string, string?> ReadDisplayRealms(DirectoryInfo account)
    {
        var aliases = new Dictionary<string, string?>(StringComparer.Ordinal);
        foreach (var realm in Subdirectories(account).Where(item => long.TryParse(item.Name, out long id) && id > 0))
        foreach (var character in Subdirectories(realm))
        {
            int split = character.Name.IndexOf('-');
            if (split < 1)
                continue;
            string name = character.Name[..split];
            string alias = character.Name[(split + 1)..];
            if (SettingsRules.ValidRoleName(name) && ValidRealm(alias) && !aliases.TryAdd(name, alias) && aliases[name] != alias)
                aliases[name] = null;
        }
        return aliases;
    }

    private static void ReadRealmLevels(SavedVariablesReader.Table database,
        Dictionary<string, (int? Level, long RecordedAt)> levels)
    {
        if (database.Nested("realmLevels") is not { } realms)
            return;
        foreach (var (realm, entry) in realms)
        {
            if (!ValidRealm(realm) || entry.Table is not { } value || value.Integer("maxLevel", 1, 1000) is not int level ||
                value.Integer64("recordedAt", 1, 253402300799) is not long recordedAt)
                continue;
            if (!levels.TryGetValue(realm, out var previous) || recordedAt > previous.RecordedAt)
                levels[realm] = (level, recordedAt);
            else if (recordedAt == previous.RecordedAt && level != previous.Level)
                levels[realm] = (null, recordedAt);
        }
    }

    private static DirectoryInfo[] Subdirectories(DirectoryInfo directory)
    {
        try
        {
            if (!directory.Exists || (directory.Attributes & FileAttributes.ReparsePoint) != 0)
                return [];
            return directory.GetDirectories().Where(item => item.Name != "SavedVariables" &&
                (item.Attributes & FileAttributes.ReparsePoint) == 0).OrderBy(item => item.Name, StringComparer.Ordinal).ToArray();
        }
        catch (IOException) { return []; }
        catch (UnauthorizedAccessException) { return []; }
    }

    private static bool ValidRealm(string? value) => value is { Length: > 0 and <= 128 } &&
        !string.IsNullOrWhiteSpace(value) && !value.Any(char.IsControl) && !value.Contains('/') && !value.Contains('\\');

    private static string? LimitedText(string? value, int maximum) =>
        value is not null && value.Length <= maximum && !value.Any(char.IsControl) ? value : null;

}
