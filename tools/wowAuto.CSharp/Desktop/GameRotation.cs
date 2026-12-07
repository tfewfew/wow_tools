using WowAuto.Threading;
using Capture = WowAutoCapture.Native;
using Rotation = WowAutoRotation.Native;

namespace WowAuto.Desktop;

internal sealed partial class GameSession
{
    private async Task<bool> Rotate(RotationBatch currentBatch)
    {
        phase = "switching";
        message = "正在返回角色选择界面。";
        metrics = null;
        deadline = Now + 180000;
        CharacterRecord[] catalog = AccountCatalog.Read(Client);
        bool readRestCatalog = automaticRest && restPlan is null;
        if (catalog.Length == 0 && !readRestCatalog)
            throw new InvalidOperationException("此客户端没有可校验的插件角色记录。");
        if (account is not null)
        {
            accountRecords = catalog.Where(item => item.Account == account).ToArray();
            if (accountRecords.Length == 0)
                throw new InvalidOperationException("已识别子战网的插件角色记录不可用。");
            if (!ChooseRole())
                return false;
        }

        long lastLogout = Now;
        if (await ObserveMode() != "unknown")
            await Logout();
        await Barrier(currentBatch, 1);

        int menus = 0, repeats = 0, retries = 0;
        long nextOcr = 0;
        MenuTarget? prior = null;
        Size priorSize = Size.Empty;
        while (Current)
        {
            if (Now >= deadline)
                throw new InvalidOperationException("选角超过 180 秒，已停止本进程任务。");
            ApplyConfig();
            string login = await ObserveMode();
            if (login != "unknown")
            {
                menus = repeats = 0;
                prior = null;
                if (Now >= lastLogout + 30000)
                {
                    await Logout();
                    lastLogout = Now;
                }
                await Tick(settings.Periods.MenuMs);
                continue;
            }
            if (Now < nextOcr)
            {
                await WaitUntil(nextOcr);
                continue;
            }
            nextOcr = Now + settings.Periods.OcrMs;
            if (Client.Flavor == "forerver")
            {
                var park = await Operate("Rotation.ParkCursor", _ =>
                {
                    if (LoginMode() != "unknown")
                        return false;
                    Rotation.ParkCursor(Client.ProcessId, Client.StartTicks, Client.Path);
                    return true;
                });
                if (!park.Executed)
                {
                    message = park.Error ?? "等待选角界面。";
                    continue;
                }
            }
            MenuFrame frame;
            try
            {
                frame = await ReadMenuFrame(catalog, Token);
            }
            catch (WowAutoCapture.PendingException) { await RepairCapture(); continue; }
            catch (OperationCanceledException) when (Current) { message = "OCR 超时，等待重试。"; continue; }
            if (!frame.Menu)
            {
                menus = repeats = 0;
                prior = null;
                message = "等待角色选择界面。";
                continue;
            }
            if (!automaticRest)
                deadline = Now + 180000;
            menus++;
            metrics = new { menus, retries, targets = frame.Targets };
            if (menus < 3)
                continue;
            if (readRestCatalog)
            {
                // The character just logged out may have written a newer Boosted Rest duration.
                catalog = AccountCatalog.Read(Client);
                readRestCatalog = false;
                if (catalog.Length == 0)
                    throw new InvalidOperationException("此客户端没有可校验的插件角色记录。");
            }
            if (account is null)
            {
                account = ResolveAccount(frame.Targets, catalog);
                if (account is not null)
                {
                    accountRecords = catalog.Where(item => item.Account == account).ToArray();
                    message = $"OCR 已识别子战网 {account}。";
                    if (automaticRest)
                        PrepareRestPlan();
                    if (!ChooseRole())
                        return false;
                }
            }
            var matches = account is null || role is null ? [] : frame.Targets
                .GroupBy(item => item.Row).Where(MatchesSelectedRole).Select(group => group.First()).ToArray();
            if (matches.Length > 1)
                throw new InvalidOperationException("选角界面存在多个同名角色。");
            if (matches.Length == 0)
            {
                if (retries >= 30)
                {
                    if (automaticRest)
                        throw new InvalidOperationException(account is null ? "无法唯一识别当前子战网，已停止自动放号。" :
                            $"无法在选角页唯一定位 {role}，已停止自动放号。");
                    message = "重识别 30 次仍无法唯一定位，准备退出客户端。";
                    currentBatch.Drop(Endpoint.Key);
                    await automation.CloseClient(row, version, settings, Token);
                    return false;
                }
                var up = await Operate("Rotation.Up", op => LoginMode() == "unknown" &&
                    NativeInput.PressChord(Client.ProcessId, Client.StartTicks, Client.Path, 38, false, false, false, op.Timing.ChatKeyPressMs));
                if (up.Executed)
                    retries++;
                repeats = 0;
                prior = null;
                await Tick(settings.Periods.MenuMs);
                continue;
            }
            MenuTarget selected = matches[0];
            bool stable = prior is not null && prior.Row == selected.Row && Math.Abs(prior.X - selected.X) < .005 &&
                Math.Abs(prior.Y - selected.Y) < .005 &&
                Rotation.ClientSizeWithinTolerance(priorSize.Width, priorSize.Height, frame.Size.Width, frame.Size.Height);
            if (!stable)
                priorSize = frame.Size;
            repeats = stable ? repeats + 1 : 1;
            prior = selected;
            if (repeats < 2)
                continue;
            message = $"已定位第 {selected.Row} 个槽位 {role}，等待其他进程。";
            await Barrier(currentBatch, 2);
            ApplyConfig();
            if (!ConfiguredRoles().Any(item => IsSelectedTask(item) && IsEligible(item)))
            {
                currentBatch.Clear(Endpoint.Key, 2);
                if (!ChooseRole())
                    return false;
                repeats = 0;
                prior = null;
                continue;
            }
            int min = settings.Operations.ClickMinMs, max = settings.Operations.ClickMaxMs;
            int first = Random.Shared.Next(min, max + 1), second = Random.Shared.Next(min, max + 1);
            Size baseline = priorSize;
            var click = await Operate("Rotation.Click", op => automation.Config.Revision == seenConfig &&
                LoginMode() == "unknown" && Rotation.ClickCharacter(
                Client.ProcessId, Client.StartTicks, Client.Path, selected.X, selected.Y, baseline.Width, baseline.Height,
                first, second, min, max));
            if (click.Executed)
            {
                if (automaticRest)
                    deadline = Now + 180000;
                break;
            }
            currentBatch.Clear(Endpoint.Key, 2);
            repeats = 0;
            prior = null;
        }

        message = $"等待角色 {role} 登录。";
        await Barrier(currentBatch, 4);
        int confirmations = 0;
        while (Current && confirmations < 3)
        {
            if (Now >= deadline)
                throw new InvalidOperationException("登录确认超过 180 秒。");
            string login = await ObserveMode();
            if (login == "dead")
            {
                ExcludeSelectedRole();
                message = $"角色 {role} 已死亡。";
                currentBatch.Drop(Endpoint.Key);
                if (!ConfiguredRoles().Any(IsEligible))
                {
                    if (automaticRest)
                        await FinishAutomaticRest();
                    return false;
                }
                batch = await automation.JoinRotation(Endpoint, Token);
                return await Rotate(batch);
            }
            confirmations = login == "unknown" ? 0 : confirmations + 1;
            if (confirmations < 3)
                await Tick(settings.Periods.LoginMs);
        }
        ApplyConfig();
        if (!ConfiguredRoles().Any(IsSelectedTask))
        {
            message = $"角色 {role} 的任务设置已更改。";
            return false;
        }
        await Enable("Rotation.Enable");
        await Barrier(currentBatch, 8);
        deadline = null;
        return Current;
    }

    private bool ChooseRole()
    {
        RoleSettings[] configured = ConfiguredRoles();
        RoleSettings? pick = null;
        if (target is not null)
        {
            var candidates = configured.Where(IsEligible).ToArray();
            pick = candidates.FirstOrDefault(item => item.Name == target);
            if (pick is null)
            {
                var aliases = accountRecords.Where(record => record.LegacyName == target).ToArray();
                if (aliases.Length == 1)
                    pick = candidates.FirstOrDefault(item => item.Name == aliases[0].Name && item.Realm == aliases[0].Realm);
            }
            if (pick is null)
                throw new InvalidOperationException($"角色 {target} 不在当前子战网的可运行列表中。");
            target = null;
        }
        int previous = Array.FindIndex(configured, IsSelectedRole);
        pick ??= configured.Skip(previous + 1).Concat(configured.Take(previous + 1)).FirstOrDefault(IsEligible);
        if (pick is null)
        {
            role = roleRealm = null;
            message = "当前子战网没有启用且可校验的角色任务。";
            return false;
        }
        role = pick.Name;
        roleRealm = pick.Realm;
        mode = pick.Mode;
        selectedRole = pick;
        roleUseItem = pick.UseItem;
        return true;
    }

    private async Task Barrier(RotationBatch currentBatch, int flag)
    {
        Token.ThrowIfCancellationRequested();
        currentBatch.Mark(Endpoint.Key, flag);
        automation.Hub.Wake.Set();
        while (!currentBatch.All(flag))
        {
            await Tick(Math.Max(10, settings.Operations.CommandReceiveMs));
            if (deadline is not null && Now >= deadline.Value)
                throw new InvalidOperationException("等待换角批次超时。");
        }
    }

    private Task<ActionResult> Logout(CancellationToken? cancellation = null) => Operate("Rotation.Logout", op => LoginMode() != "unknown" &&
        NativeInput.SendRotationCommand(Client.ProcessId, Client.StartTicks, Client.Path, "logout", 0, op.Timing.ChatKeyPressMs),
        cancellation: cancellation);

    private async Task<MenuFrame> ReadMenuFrame(CharacterRecord[] catalog, CancellationToken cancellation)
    {
        Size size = Capture.ReadClientSize(Client.ProcessId, Client.StartTicks, Client.Path);
        using Bitmap bitmap = Rotation.Capture(Client.ProcessId, Client.StartTicks, Client.Path, size.Width, size.Height);
        return await ScreenOcr.Menu(bitmap, size, Client.Flavor, catalog, cancellation);
    }

    private async Task FinishAutomaticRest()
    {
        const int logoutTimeoutMs = 90000;
        phase = "logging-out";
        message = "本次自动放号已结束，正在登出最后一个角色。";
        metrics = null;
        long until = Now + logoutTimeoutMs;
        deadline = until;
        Publish();

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(Token);
        timeout.CancelAfter(logoutTimeoutMs);
        long nextLogout = Now;
        try
        {
            while (Now < until)
            {
                timeout.Token.ThrowIfCancellationRequested();
                try
                {
                    if (LoginMode() == "unknown")
                    {
                        if ((await ReadMenuFrame(accountRecords, timeout.Token)).Menu)
                        {
                            message = "本次自动放号已结束，已返回角色选择界面。";
                            return;
                        }
                    }
                    else if (Now >= nextLogout)
                    {
                        await Logout(timeout.Token);
                        // Leave time for the client's normal logout countdown before sending again.
                        nextLogout = Now + 30000;
                    }
                }
                catch (WowAutoCapture.PendingException) { await RepairCapture(until, timeout.Token); continue; }
                catch (OperationCanceledException) when (!timeout.IsCancellationRequested) { }
                await Tick(Math.Clamp(settings.Periods.MenuMs, 300, 1000));
            }
        }
        catch (OperationCanceledException) when (Current && timeout.IsCancellationRequested) { }
        throw new InvalidOperationException("自动放号收尾超时，未能确认最后一个角色已登出，请检查游戏窗口。");
    }

    private static string? ResolveAccount(MenuTarget[] targets, CharacterRecord[] catalog)
    {
        var hits = targets.Select(item => ResolveName(item.Raw, catalog)).OfType<NameMatch>().ToArray();
        var exact = hits.Where(match => match.Exact).ToArray();
        if (hits.Length == 0)
            return null;
        var evidence = exact.Length == 0 ? hits : exact;
        var possible = evidence[0].Records.Select(item => item.Account).ToHashSet(StringComparer.Ordinal);
        foreach (var match in evidence.Skip(1))
            possible.IntersectWith(match.Records.Select(item => item.Account));
        if (possible.Count > 1)
            foreach (var match in hits.Where(match => !match.Exact))
                possible.IntersectWith(match.Records.Select(item => item.Account));
        return possible.Count == 1 ? possible.Single() : null;
    }

    private bool MatchesSelectedRole(IEnumerable<MenuTarget> row)
    {
        var hits = row.Select(item => ResolveName(item.Raw, accountRecords)).OfType<NameMatch>().ToArray();
        var exact = hits.Where(hit => hit.Exact).ToArray();
        var matches = (exact.Length > 0 ? exact : hits).SelectMany(hit => hit.Records)
            .DistinctBy(item => (item.Realm, item.Name)).ToArray();
        return matches.Length == 1 && matches[0].Name == role && matches[0].Realm == roleRealm;
    }

    private sealed record NameMatch(bool Exact, CharacterRecord[] Records);

    private static NameMatch? ResolveName(string text, CharacterRecord[] catalog)
    {
        var matches = catalog.Where(role => text == role.MenuName || text == role.MenuFullName).ToArray();
        bool exact = matches.Length > 0;
        if (!exact)
            matches = catalog.Where(role => Near(text, role.MenuName) || Near(text, role.MenuFullName)).ToArray();
        string[] names = matches.Select(role => role.Name).Distinct().ToArray();
        return names.Length == 1 ? new(exact, matches) : null;
    }

    private static bool Near(string text, string name) => text.Length == name.Length && name.Length >= 2 &&
        text.Zip(name, (left, right) => left != right).Count(different => different) <= 1;
}
