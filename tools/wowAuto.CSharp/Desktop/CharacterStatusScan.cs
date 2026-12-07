using WowAuto.Threading;
using WowAutoFight;
using Capture = WowAutoCapture.Native;
using Rotation = WowAutoRotation.Native;

namespace WowAuto.Desktop;

internal sealed record CharacterScanResult(int Pid, int Scanned, int? Total, string? Error);
internal sealed record CharacterScanReport(int Clients, CharacterScanResult[] Results, bool Stopped);

internal sealed class CharacterStatusScan(Automation automation, GameRow row)
{
    private const int ScrollLimit = 150;
    private readonly ProcessView original = Volatile.Read(ref row.View);
    private readonly long version = row.Endpoint.Advance();
    private readonly Settings settings = automation.Config.Effective;
    private CharacterRecord[] catalog = [];
    private string? account;
    private string? role;
    private int scanned;
    private int? total;
    private Client Client => row.Client;
    private long Now => automation.Hub.Now;
    private sealed record MenuRole(string Name, MenuTarget Target);
    private sealed record Viewport(Size Size, MenuRole[] Roles);

    public async Task<CharacterScanResult> Run(CancellationToken stop)
    {
        string? error = null;
        try
        {
            Publish("正在识别当前游戏界面。");
            catalog = AccountCatalog.Read(Client);
            CharacterRecord? initial = null;
            var confirmed = new HashSet<(string Account, string Realm, string Name)>();
            Viewport? menu = await WaitForMenu(stop, allowOnline: true);
            if (menu is null)
            {
                stop.ThrowIfCancellationRequested();
                Publish("正在下线并保存当前在线角色。");
                (menu, initial) = await LogoutAndSave(catalog, null, automation.Token);
                account = initial.Account;
                scanned++;
                confirmed.Add((initial.Account, initial.Realm, initial.Name));
                Publish($"{initial.Name} 已下线，已确认记录更新。");
                catalog = AccountCatalog.Read(Client);
            }

            Publish("正在滑动角色列表，确认首尾位置。");
            (Viewport lastPage, string[] roster) = await ReadRoster(menu, stop);
            total = roster.Length;
            int initialIndex = -1;
            if (initial is not null)
            {
                int[] matches = Enumerable.Range(0, roster.Length).Where(index => Matches(roster[index], initial)).ToArray();
                if (matches.Length != 1)
                    throw new InvalidOperationException("无法在当前列表唯一确认刚下线的角色。");
                initialIndex = matches[0];
            }
            if (total <= scanned)
                return new(Client.ProcessId, scanned, total, null);
            menu = await SeekTop(lastPage, stop);

            for (int index = 0; index < roster.Length; index++)
            {
                stop.ThrowIfCancellationRequested();
                if (index == initialIndex)
                    continue;
                role = roster[index];
                Publish($"已扫描 {scanned}/{total}，正在定位 {role}。");
                menu = await FindRole(menu, roster, index, stop);
                MenuTarget target = menu.Roles.Single(item => item.Name == role).Target;
                CharacterRecord[] before = AccountCatalog.Read(Client);
                int min = settings.Operations.ClickMinMs, max = settings.Operations.ClickMaxMs;
                int first = Random.Shared.Next(min, max + 1), second = Random.Shared.Next(min, max + 1);
                Size size = menu.Size;
                ActionResult click = await Operate("Rotation.Click", _ => !stop.IsCancellationRequested && LoginMode() == "unknown" &&
                    Rotation.ClickCharacter(Client.ProcessId, Client.StartTicks, Client.Path, target.X, target.Y,
                        size.Width, size.Height, first, second, min, max), automation.Token);
                if (!click.Executed)
                    stop.ThrowIfCancellationRequested();
                Require(click, $"无法登录角色 {role}。");

                // Finish the login/logout pair once the click has been sent, even if the user stops the scan.
                Publish($"已扫描 {scanned}/{total}，等待 {role} 登录。");
                await WaitForLogin(automation.Token);
                Publish($"正在下线并保存 {role}。");
                CharacterRecord saved;
                (menu, saved) = await LogoutAndSave(before, role, automation.Token);
                account = saved.Account;
                if (!confirmed.Add((saved.Account, saved.Realm, saved.Name)))
                    throw new InvalidOperationException("该角色已经扫描过，无法确认选角列表中的条目是否唯一。");
                scanned++;
                Publish($"{saved.Name} 已下线，已确认记录更新（{scanned}/{total}）。");
            }
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested)
        {
            error = "扫描已停止。";
        }
        catch (Exception failure)
        {
            error = role is null ? failure.Message : $"{role}：{failure.Message}";
        }
        finally
        {
            role = null;
            string count = total is int countTotal ? $"{scanned}/{countTotal}" : scanned.ToString();
            string outcome = error is null ? $"角色扫描完成，已确认 {count} 个角色的最新记录。" :
                $"已确认 {count} 个角色的最新记录。{error}";
            Publish(outcome, finished: true);
        }
        return new(Client.ProcessId, scanned, total, error);
    }

    private async Task<(Viewport Menu, string[] Roster)> ReadRoster(Viewport menu, CancellationToken token)
    {
        menu = await SeekTop(menu, token);
        var roster = menu.Roles.Select(item => item.Name).ToList();
        int unchanged = 0;
        for (int attempt = 0; attempt < ScrollLimit; attempt++)
        {
            Viewport next = await Scroll(menu, up: false, token);
            unchanged = SamePage(menu, next) ? unchanged + 1 : 0;
            if (unchanged >= 2)
                return (next, roster.ToArray());

            string[] previous = menu.Roles.Select(item => item.Name).ToArray();
            string[] visible = next.Roles.Select(item => item.Name).ToArray();
            var common = previous.Intersect(visible).ToArray();
            if (common.Length == 0 || !common.SequenceEqual(visible.Intersect(previous)))
                throw new InvalidOperationException("滑动前后无法衔接角色列表，请检查角色分组或识别结果。");
            foreach (string name in visible.Except(previous))
            {
                if (roster.Contains(name) || Array.IndexOf(visible, name) < Array.IndexOf(visible, common[^1]))
                    throw new InvalidOperationException($"滑动后无法唯一定位 {name}，请检查是否有同名角色。");
                roster.Add(name);
            }
            menu = next;
        }
        throw new InvalidOperationException("反复向下滑动后仍无法确认列表底部。");
    }

    private async Task<Viewport> SeekTop(Viewport menu, CancellationToken token)
    {
        int unchanged = 0;
        for (int attempt = 0; attempt < ScrollLimit; attempt++)
        {
            Viewport next = await Scroll(menu, up: true, token);
            unchanged = SamePage(menu, next) ? unchanged + 1 : 0;
            if (unchanged >= 2)
                return next;
            menu = next;
        }
        throw new InvalidOperationException("反复向上滑动后仍无法确认列表顶部。");
    }

    private async Task<Viewport> FindRole(Viewport menu, string[] roster, int index, CancellationToken token)
    {
        int unchanged = 0;
        for (int attempt = 0; attempt < ScrollLimit; attempt++)
        {
            if (menu.Roles.Any(item => item.Name == roster[index]))
                return menu;
            int[] visible = menu.Roles.Select(item => Array.IndexOf(roster, item.Name)).ToArray();
            if (visible.Any(position => position < 0) || (index > visible.Min() && index < visible.Max()))
                break;
            Viewport next = await Scroll(menu, up: index < visible.Min(), token);
            unchanged = SamePage(menu, next) ? unchanged + 1 : 0;
            if (unchanged >= 2)
                break;
            menu = next;
        }
        throw new InvalidOperationException("列表位置已变化，无法重新定位该角色。");
    }

    private async Task<Viewport> Scroll(Viewport menu, bool up, CancellationToken token)
    {
        MenuTarget anchor = menu.Roles[menu.Roles.Length / 2].Target;
        Require(await Operate("Rotation.Scroll", _ => LoginMode() == "unknown" &&
            Rotation.ScrollCharacterList(Client.ProcessId, Client.StartTicks, Client.Path, anchor.X, anchor.Y, menu.Size, up),
            token), "无法滑动角色列表。");
        await Task.Delay(Math.Clamp(settings.Periods.MenuMs, 500, 1500), token);
        return (await WaitForMenu(token))!;
    }

    private async Task<Viewport?> WaitForMenu(CancellationToken token, bool allowOnline = false, int timeout = 45000)
    {
        long until = Now + timeout;
        Viewport? previous = null;
        bool parked = false;
        while (Now < until)
        {
            token.ThrowIfCancellationRequested();
            try
            {
                if (LoginMode() != "unknown")
                {
                    if (allowOnline)
                        return null;
                    previous = null;
                }
                else
                {
                    if (!parked)
                    {
                        var park = await Operate("Rotation.ParkCursor", _ =>
                        {
                            if (LoginMode() != "unknown")
                                return false;
                            Rotation.ParkCursor(Client.ProcessId, Client.StartTicks, Client.Path);
                            return true;
                        }, token);
                        parked = park.Executed;
                    }
                    Size size = Rotation.ReadClientSize(Client.ProcessId, Client.StartTicks, Client.Path);
                    using Bitmap bitmap = Rotation.Capture(Client.ProcessId, Client.StartTicks, Client.Path, size.Width, size.Height);
                    MenuFrame frame = await ScreenOcr.Menu(bitmap, size, Client.Flavor, catalog, token, scan: true);
                    Viewport? current = frame.Menu && frame.Targets.Length != 0 ? MakeViewport(frame) : null;
                    if (previous is not null && current is not null && SamePage(previous, current))
                        return current;
                    previous = current;
                }
            }
            catch (WowAutoCapture.PendingException) { await RestoreCapture(token); }
            catch (OperationCanceledException) when (!token.IsCancellationRequested) { previous = null; }
            await Task.Delay(Math.Clamp(settings.Periods.MenuMs, 300, 1000), token);
        }
        throw new InvalidOperationException("未能确认选角列表，请检查游戏窗口、角色列表和插件登录色块。");
    }

    private Viewport? MakeViewport(MenuFrame frame)
    {
        // Normalize OCR variants from the same row using the saved role names, where available.
        var entries = frame.Targets.GroupBy(target => target.Row).Select(group =>
            group.Select(target => new MenuRole(CanonicalName(target.Raw), target)).DistinctBy(item => item.Name).ToArray()).ToArray();
        if (entries.Any(group => group.Length != 1))
            return null;
        var roles = entries.Select(group => group[0]).ToArray();
        return roles.DistinctBy(item => item.Name).Count() == roles.Length ? new(frame.Size, roles) : null;
    }

    private string CanonicalName(string raw)
    {
        string[] matches = catalog.Where(item => Matches(raw, item))
            .Select(item => item.MenuName).Distinct().ToArray();
        return matches.Length == 1 && catalog.Where(item => item.MenuName == matches[0])
            .Select(item => item.Realm).Distinct().Count() == 1 ? matches[0] : raw;
    }

    private static bool Matches(string name, CharacterRecord record) => name == record.MenuName || name == record.MenuFullName ||
        name == record.LegacyName;

    private static bool SamePage(Viewport left, Viewport right) =>
        Rotation.ClientSizeWithinTolerance(left.Size.Width, left.Size.Height, right.Size.Width, right.Size.Height) &&
        left.Roles.Length == right.Roles.Length && left.Roles.Zip(right.Roles).All(pair =>
            pair.First.Name == pair.Second.Name && Math.Abs(pair.First.Target.Y - pair.Second.Target.Y) < .006);

    private async Task WaitForLogin(CancellationToken token)
    {
        long until = Now + 180000;
        int confirmations = 0;
        while (Now < until)
        {
            token.ThrowIfCancellationRequested();
            try
            {
                confirmations = LoginMode() == "unknown" ? 0 : confirmations + 1;
                if (confirmations >= 3)
                    return;
            }
            catch (WowAutoCapture.PendingException) { await RestoreCapture(token); }
            await Task.Delay(Math.Clamp(settings.Periods.LoginMs, 300, 1500), token);
        }
        throw new InvalidOperationException("等待进入游戏超时，请检查游戏窗口。");
    }

    private async Task<(Viewport Menu, CharacterRecord Saved)> LogoutAndSave(CharacterRecord[] before, string? expected,
        CancellationToken token)
    {
        long earliest = DateTimeOffset.UtcNow.ToUnixTimeSeconds() - 2;
        Require(await Operate("Rotation.Logout", operation => LoginMode() != "unknown" &&
            NativeInput.SendRotationCommand(Client.ProcessId, Client.StartTicks, Client.Path, "logout", 0,
                operation.Timing.ChatKeyPressMs), token), "无法发送下线命令。");
        Viewport menu = (await WaitForMenu(token, timeout: 90000))!;
        var previous = before.ToDictionary(item => (item.Account, item.Realm, item.Name), item => item.RecordedAt);
        long until = Now + 5000;
        do
        {
            CharacterRecord[] refreshed = AccountCatalog.Read(Client).Where(item => (account is null || item.Account == account) &&
                item.RecordedAt is long stamp && stamp >= earliest &&
                stamp > (previous.GetValueOrDefault((item.Account, item.Realm, item.Name)) ?? 0)).ToArray();
            if (refreshed is [var saved] && (expected is null || Matches(expected, saved)))
                return (menu, saved);
            await Task.Delay(400, token);
        } while (Now < until);
        throw new InvalidOperationException("已返回选角界面，但未能确认该角色记录更新，请检查角色记录是否启用。");
    }

    private async Task RestoreCapture(CancellationToken token)
    {
        foreach (var repair in Capture.PendingRestores().Where(item => item.ProcessId == Client.ProcessId && item.StartTicks == Client.StartTicks))
            await Operate("Capture.Restore", _ => { Capture.RestoreMinimized(repair); return true; }, token, foreground: false);
    }

    private Task<ActionResult> Operate(string kind, Func<Operation, bool?> action, CancellationToken token, bool foreground = true) =>
        automation.Operator.Submit(row.Endpoint, version, settings, kind, action, token, foreground);

    private string LoginMode() => Rotation.ReadLoginMode(Client.ProcessId, Client.StartTicks, Client.Path);

    private static void Require(ActionResult action, string message)
    {
        if (!action.Executed)
            throw new InvalidOperationException(action.Error ?? message);
    }

    private void Publish(string message, bool finished = false)
    {
        ProcessView current = Volatile.Read(ref row.View);
        Volatile.Write(ref row.View, original with
        {
            Phase = finished ? "idle" : "scanning", Mode = null, Account = account, Role = role, TargetRole = null,
            Direct = false, Position = current.Position, SessionVersion = version, SampledAt = Now, Message = message,
            Deadline = null, RotationDueAt = null, RoleRound = null, RoleRounds = null, RotationSwitches = 0,
            Metrics = new { scanned, total }, AutomaticRest = false, RestPlan = null
        });
        automation.Log(Client.ProcessId, "character.scan", message);
        automation.Changed();
    }
}
