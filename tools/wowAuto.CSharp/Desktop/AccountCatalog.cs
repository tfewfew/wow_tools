using WowAutoFight;

namespace WowAuto.Desktop;

internal sealed record CharacterRecord(string Account, string Name, string Realm, string DisplayRealm,
    int? Level, int? FreeBagSlots, int? ClassId, long? RecordedAt, string? Professions, string? SecondarySkills, string? BindLocation)
{
    public string MenuName => Name.Replace(" ", "");
    public string MenuFullName => MenuName + "-" + DisplayRealm.Replace(" ", "");
}

internal static class AccountCatalog
{
    public static CharacterRecord[] Read(Client client) => ReadDirectory(Path.GetDirectoryName(client.Path)!);

    public static CharacterRecord[] ReadDirectory(string directory) => ReadCatalog(directory).Records;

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
                LimitedText(role.Text("secondarySkills"), 4096), LimitedText(role.Text("bindLocation"), 256)));
        }

        // The connected-realm directory name can supply the menu label for newly recorded characters.
        var uniqueNames = records.GroupBy(role => role.Name, StringComparer.Ordinal)
            .Where(group => group.Count() == 1).Select(group => group.Key).ToHashSet(StringComparer.Ordinal);
        if (uniqueNames.Count > 0)
        {
            var aliases = ReadDisplayRealms(account);
            for (int i = 0; i < records.Count; i++)
            {
                CharacterRecord role = records[i];
                if (role.DisplayRealm == role.Realm && uniqueNames.Contains(role.Name) &&
                    aliases.TryGetValue(role.Name, out string? alias) && alias is not null)
                    records[i] = role with { DisplayRealm = alias };
            }
        }
        return records.ToArray();
    }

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
