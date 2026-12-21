using WowAuto.Threading;

namespace WowAuto.Desktop;

internal sealed record AutomaticRestRole(string Name, string Realm, string FullName, int RemainingSeconds, long PlannedSeconds)
{
    public long RoundDurationMs => PlannedSeconds * 1000 / AutomaticRestPlan.RoundCount;
}

internal sealed record AutomaticRestPlan(AutomaticRestRole[] Roles, string[] Unrecorded, int ZeroRemaining,
    int ReserveMinutes, int WithinReserve)
{
    public const int RoundCount = 2;
    public int Rounds => RoundCount;
}

internal sealed partial class GameSession
{
    private void PrepareRestPlan()
    {
        int reserveMinutes = settings.Rest.ReserveMinutes;
        long reserveSeconds = 60L * reserveMinutes;
        var roles = new List<AutomaticRestRole>();
        var unrecorded = new List<string>();
        int zeroRemaining = 0, withinReserve = 0;
        foreach (var record in accountRecords)
        {
            if (record.BoostedRestSeconds is not int remaining)
                unrecorded.Add(record.FullName);
            else if (remaining == 0)
                zeroRemaining++;
            else if (remaining <= reserveSeconds)
                withinReserve++;
            else
                roles.Add(new(record.Name, record.Realm, record.FullName, remaining, remaining - reserveSeconds));
        }
        restPlan = new(roles.ToArray(), unrecorded.ToArray(), zeroRemaining, reserveMinutes, withinReserve);
        plannedRestRoles = restPlan.Roles.Select(record => new RoleSettings
        {
            Name = record.Name, Realm = record.Realm, Mode = "rest", Enabled = true, Rounds = restPlan.Rounds
        }).ToArray();
        if (plannedRestRoles.Length == 0)
            throw new InvalidOperationException($"没有可放号的角色。强化休息剩余时间须超过 {reserveMinutes} 分钟，且已采集到角色记录。");
        message = $"已生成两轮自动放号清单，共 {plannedRestRoles.Length} 个角色。";
        Publish();
    }

    private async Task<string> Rest()
    {
        long? plannedDuration = restPlan?.Roles.Single(item => item.Name == role && item.Realm == roleRealm).RoundDurationMs;
        long startedAt = Now, accumulated = 0, observed = startedAt, lastJump = 0;
        bool wasRest = false, startedRest = false;
        while (Current)
        {
            ApplyConfig();
            if (!direct && !ConfiguredRoles().Any(IsSelectedTask))
                return "角色任务已变更";
            long duration = plannedDuration ?? 1000L * RoleDuration(settings.Rest.DurationSeconds);
            if (direct)
            {
                long end = startedAt + duration;
                if (Now >= end)
                    return "放号完成";
                if (deadline != end)
                {
                    deadline = end;
                    Publish();
                }
            }
            string login;
            try { login = LoginMode(); }
            catch (WowAutoCapture.PendingException)
            {
                wasRest = false;
                if (direct)
                    message = "等待放号色块，倒计时继续。";
                await RepairCapture(direct ? deadline : null);
                continue;
            }
            if (login == "dead")
                return "角色死亡";
            long now = Now;
            bool inRest = login == "rest";
            if (startedRest && inRest && wasRest)
                accumulated += now - observed;
            observed = now;
            wasRest = inRest;
            long elapsed = direct ? now - startedAt : accumulated;
            long remaining = Math.Max(0, duration - elapsed);
            if (remaining == 0 && (direct || (startedRest && inRest)))
                return direct ? "放号完成" : RoundCompleted;
            long next = lastJump + 1000L * settings.Rest.JumpIntervalSeconds;
            deadline = direct || (startedRest && inRest) ? now + remaining : null;
            bool canJump = inRest && now >= retryAt && (!startedRest || next <= now);
            ManualAction? command = Manual(canJump ? "Rest.Jump" : null);
            if (canJump)
            {
                long? expires = deadline;
                using var jumpBudget = expires is not null ? CancellationTokenSource.CreateLinkedTokenSource(Token) : null;
                if (jumpBudget is not null)
                    jumpBudget.CancelAfter((int)Math.Clamp(expires!.Value - Now, 1, int.MaxValue));
                ActionResult result;
                try
                {
                    result = await Operate("Rest.Jump", op => (expires is null || Now < expires) && LoginMode() == "rest" &&
                        (expires is null || Now < expires) && Key(op, "Space"), cancellation: jumpBudget?.Token);
                }
                catch (OperationCanceledException) when (Current && jumpBudget?.IsCancellationRequested == true)
                {
                    command?.Completion.TrySetResult(new("Rest.Jump", Client.ProcessId, false, Now, "放号跳跃已超时。"));
                    continue;
                }
                command?.Completion.TrySetResult(result);
                if (result.Executed)
                {
                    lastJump = result.SentAt;
                    if (!startedRest)
                    {
                        observed = lastJump;
                        if (plannedDuration is not null)
                            deadline = lastJump + duration;
                    }
                    startedRest = true;
                }
                else
                {
                    wasRest = false;
                    if (result.Error?.Contains("前台保护时间", StringComparison.Ordinal) == true)
                        retryAt = Now + settings.Operations.FocusRetryMs;
                }
            }
            metrics = new { inRest, accumulated = elapsed, remaining, nextJumpAt = next,
                round = direct ? 1 : roleRound, rounds = direct ? 1 : roleRounds, startedRest };
            message = inRest ? "放号计时中。" : direct ? "等待放号色块，倒计时继续。" : "放号色块暂不可读，计时暂停。";
            await Tick(deadline is { } due ? (int)Math.Clamp(due - Now, 1, settings.Periods.LoginMs) : settings.Periods.LoginMs);
        }
        return "已停止";
    }

    private async Task<string> Shop()
    {
        long startedShop = Now, stateAt = startedShop, stateDue = 0, lastJump = startedShop, finishedAt = 0;
        string lastState = "";
        int visits = 0;
        long rollingDelay = 0, rollingJitter = -1;
        while (Current)
        {
            ApplyConfig();
            if (!direct && !ConfiguredRoles().Any(IsSelectedTask))
            {
                await CancelShop();
                return "角色任务已变更";
            }
            string state;
            try { state = ShopState(); }
            catch (WowAutoCapture.PendingException) { await RepairCapture(); continue; }
            if (state == "dead")
                return "角色死亡";
            ShopSettings options = settings.Shop;
            long now = Now;
            long end = startedShop + 1000L * RoleDuration(options.DurationSeconds);
            if (state == "bought")
            {
                var receipt = await Operate("Shop.Logout", op => LoginMode() == "shop" && ShopState() == "bought" &&
                    NativeInput.SendRotationCommand(Client.ProcessId, Client.StartTicks, Client.Path, "logout", 0, op.Timing.ChatKeyPressMs));
                if (receipt.Executed)
                {
                    shopPrepared = false;
                    await automation.CloseClient(row, version, settings, Token);
                    return "买到商品，已请求退出";
                }
            }
            if (finishedAt != 0 && now - finishedAt >= 3000)
                return "购物结束";
            if (finishedAt == 0 && now >= end)
            {
                var finish = await Operate("Shop.Stop", op => LoginMode() == "shop" && Chat(op, "finish"));
                if (!finish.Executed && finish.Error is not null)
                    message = finish.Error;
                shopPrepared = !finish.Executed;
                finishedAt = Now;
                continue;
            }
            string? action = null;
            long baseDelay = state == "open" ? options.CloseDelayMs : options.ReopenDelayMs;
            if (state != lastState || baseDelay != rollingDelay || options.JitterMs != rollingJitter)
            {
                if (lastState != state)
                    stateAt = now;
                stateDue = stateAt + Math.Max(1, baseDelay + Random.Shared.NextInt64(-options.JitterMs, options.JitterMs + 1));
                lastState = state;
                rollingDelay = baseDelay;
                rollingJitter = options.JitterMs;
            }
            long nextJump = options.JumpIntervalSeconds > 0 ? lastJump + 1000L * options.JumpIntervalSeconds : long.MaxValue;
            if (finishedAt == 0 && now >= retryAt)
                action = state switch
                {
                    "open" when now >= stateDue => "Shop.Close",
                    "closed" when now >= stateDue => "Shop.Visit",
                    "closed" when now >= nextJump => "Shop.Jump",
                    _ => null
                };
            ManualAction? command = Manual(action);
            if (action is not null)
            {
                string selected = action;
                bool jumped = false;
                bool Ready(Operation op) => op.Current && Now < end && LoginMode() == "shop" && ShopState() == state;
                var result = await Operate(selected, op =>
                {
                    if (!Ready(op))
                        return false;
                    if (selected == "Shop.Close")
                        return Chat(op, "close");
                    if (selected == "Shop.Jump")
                        return Key(op, "Space");
                    if (!Key(op, options.InteractKey))
                        return false;
                    if (options.JumpOnVisit)
                    {
                        if (!op.Current || Now >= end || !(jumped = Key(op, "Space")))
                            return false;
                    }
                    return op.Current && Now < end && LoginMode() == "shop" && Chat(op, "buy");
                });
                command?.Completion.TrySetResult(result);
                if (result.Error?.Contains("前台保护时间", StringComparison.Ordinal) == true)
                    retryAt = Now + settings.Operations.FocusRetryMs;
                if (jumped || (result.Executed && selected == "Shop.Jump"))
                    lastJump = Now;
                if (result.Executed && selected == "Shop.Visit")
                    visits++;
                if (selected != "Shop.Jump")
                    stateDue = Now + Math.Max(100, baseDelay);
            }
            deadline = finishedAt == 0 ? end : finishedAt + 3000;
            metrics = new { state, stateDue, nextJump, visits, startedShop, finishedAt };
            message = $"购物 {state}，已访问 {visits} 次。";
            await Tick(Math.Min(100, settings.Periods.LoginMs));
        }
        return "已停止";
    }

    private async Task CancelShop()
    {
        shopPrepared = false;
        if (automation.Hub.Closing || !WowAutoFight.Native.IsAlive(Client))
            return;
        using var timeout = new CancellationTokenSource(5000);
        try
        {
            await automation.Operator.Submit(Endpoint, Endpoint.Version, settings, "Shop.Stop",
                op => LoginMode() == "shop" && Chat(op, "cancel"), timeout.Token);
        }
        catch (OperationCanceledException) { }
    }
}
