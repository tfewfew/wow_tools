using System.Globalization;
using System.Text.RegularExpressions;

namespace WowAuto.Desktop;

// Reads only Lua literals. Tables below the catalog fields are validated and skipped.
internal sealed partial class SavedVariablesReader(string source)
{
    private Match? next;
    private int offset;

    internal readonly record struct Value(string? Text, long? Number, Table? Table);

    internal sealed class Table() : Dictionary<string, Value>(StringComparer.Ordinal)
    {
        public string? Text(string key) => this.GetValueOrDefault(key).Text;
        public Table? Nested(string key) => this.GetValueOrDefault(key).Table;
        public int? Integer(string key, int minimum, int maximum) => (int?)Integer64(key, minimum, maximum);
        public long? Integer64(string key, long minimum, long maximum) =>
            this.GetValueOrDefault(key).Number is long number && number >= minimum && number <= maximum ? number : null;
    }

    public Table? ReadCharacterDatabase()
    {
        Table? database = null;
        var globals = new HashSet<string>(StringComparer.Ordinal);
        while (Peek() is { } name)
        {
            if (!IsName(name) || !globals.Add(Take()))
                throw InvalidData();
            Expect("=");
            bool isDatabase = name == "wowToolsCharacterInfoDB";
            Value value = ReadValue(0, isDatabase ? 3 : 0);
            if (isDatabase)
                database = value.Table;
        }
        return database;
    }

    private Value ReadValue(int depth, int fields)
    {
        string token = Take();
        if (token == "{")
            return new(null, null, ReadTable(depth + 1, fields));
        if (IsString(token))
            return fields >= 0 ? new(Decode(token), null, null) : default;
        if (IsNumber(token))
            return fields >= 0 && long.TryParse(token, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out long number)
                ? new(null, number, null) : default;
        if (token is "true" or "false" or "nil")
            return default;
        throw InvalidData();
    }

    private Table? ReadTable(int depth, int fields)
    {
        if (depth > 64)
            throw InvalidData();
        var result = fields > 0 ? new Table() : null;
        while (!Accept("}"))
        {
            if (Accept("["))
            {
                string key = Take();
                if (!IsString(key) && !IsNumber(key))
                    throw InvalidData();
                Expect("]");
                Expect("=");
                Value value = ReadValue(depth, fields - 1);
                if (result is not null && IsString(key) && !result.TryAdd(Decode(key), value))
                    throw InvalidData();
            }
            else if (Peek() is { } member && IsName(member))
            {
                Take();
                if (Accept("="))
                {
                    Value value = ReadValue(depth, fields - 1);
                    if (result is not null && !result.TryAdd(member, value))
                        throw InvalidData();
                }
                else if (member is not ("true" or "false" or "nil"))
                    throw InvalidData();
            }
            else
                ReadValue(depth, -1);
            if (!Accept(",") && !Accept(";"))
            {
                Expect("}");
                break;
            }
        }
        return result;
    }

    private string? Peek()
    {
        if (next is not null)
            return next.Value;
        while (offset < source.Length)
        {
            if (char.IsWhiteSpace(source[offset]))
            {
                offset++;
                continue;
            }
            Match token = Tokens().Match(source, offset);
            if (!token.Success)
                throw InvalidData();
            if (!token.Value.StartsWith("--", StringComparison.Ordinal))
            {
                next = token;
                return token.Value;
            }
            offset += token.Length;
        }
        return null;
    }

    private string Take()
    {
        string token = Peek() ?? throw InvalidData();
        offset += next!.Length;
        next = null;
        return token;
    }

    private bool Accept(string token)
    {
        if (Peek() != token)
            return false;
        Take();
        return true;
    }

    private void Expect(string token)
    {
        if (!Accept(token))
            throw InvalidData();
    }

    private static bool IsName(string token) => char.IsAsciiLetter(token[0]) || token[0] == '_';
    private static bool IsString(string token) => token[0] is '"' or '\'';
    private static bool IsNumber(string token) => char.IsAsciiDigit(token[0]) || token[0] is '.' or '-';
    private static FormatException InvalidData() => new("Invalid SavedVariables literal.");

    private static string Decode(string token) => Escapes().Replace(token[1..^1], match => match.Value[1] switch
    {
        'n' => "\n", 'r' => "\r", 't' => "\t", 'a' => "\a", 'b' => "\b", 'f' => "\f", 'v' => "\v",
        '\r' or '\n' => "\n",
        >= '0' and <= '9' => byte.TryParse(match.Value.AsSpan(1), NumberStyles.None, CultureInfo.InvariantCulture, out byte value)
            ? ((char)value).ToString() : throw InvalidData(),
        _ => match.Value[1..]
    });

    [GeneratedRegex("""\G(?:--\[(?<long>=*)\[.*?\]\k<long>\]|--[^\r\n]*|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|[A-Za-z_][A-Za-z_0-9]*|-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|[{}\[\]=,;])""",
        RegexOptions.Singleline)]
    private static partial Regex Tokens();

    [GeneratedRegex(@"\\(?:\d{1,3}|\r\n|.)", RegexOptions.Singleline)]
    private static partial Regex Escapes();
}
