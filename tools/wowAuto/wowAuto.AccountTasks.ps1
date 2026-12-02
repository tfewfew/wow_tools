# Account-scoped task configuration. Loading and legacy migration never rewrite user files.
. (Join-Path $PSScriptRoot 'wowAuto.Timing.ps1')
. (Join-Path $PSScriptRoot '..\..\skills\wow-tools\scripts\character-data.ps1')
function ConvertTo-TaskMap($Value) {
    if ($Value -is [Collections.IDictionary]) {$map=@{};foreach($key in $Value.Keys){$map[$key]=ConvertTo-TaskMap $Value[$key]};return $map}
    if ($Value -is [pscustomobject]) {$map=@{};foreach($property in $Value.PSObject.Properties){$map[$property.Name]=ConvertTo-TaskMap $property.Value};return $map}
    if ($Value -is [array]) {return ,@($Value | ForEach-Object {ConvertTo-TaskMap $_})}
    return $Value
}
function New-DetectionPeriods {
    return @{FishMs=100;FightMs=1000;MenuMs=300;LoginMs=300;BaitMs=300;DeathMs=1000;AudioMs=50;PositionMs=1000;CaptureRetryMs=100;OcrMs=1000}
}
function New-RestTaskSettings {
    return @{DurationSeconds=600;Rounds=5;JumpIntervalSeconds=60}
}
function Test-RestTaskSettings($Settings) {
    $defaults=New-RestTaskSettings
    if ($Settings -isnot [Collections.IDictionary] -or $Settings.Count -ne $defaults.Count -or
        @($Settings.Keys | Where-Object {$_ -cnotin $defaults.Keys}).Count) {throw '放号配置字段无效。'}
    foreach ($key in $defaults.Keys) {
        if ($Settings[$key] -isnot [int] -or $Settings[$key] -lt 1) {throw '放号单次时间、轮次和跳跃间隔须为正整数，时间单位为秒。'}
    }
}
function New-ShopTaskSettings {
    return @{ReopenDelayMs=1000;CloseDelayMs=1000;JitterMs=0;JumpOnVisit=$true;JumpIntervalSeconds=60;DurationSeconds=600;InteractKey='F'}
}
function ConvertTo-ShopTaskSettings($Settings) {
    if($Settings -isnot [Collections.IDictionary]){throw '购物配置字段无效。'}
    $next=ConvertTo-TaskMap $Settings
    $legacy=$next.ContainsKey('VisitIntervalSeconds')
    foreach($pair in @(@('VisitIntervalSeconds','ReopenDelayMs'),@('CloseDelaySeconds','CloseDelayMs'))) {
        $old,$new=$pair
        if(-not $next.ContainsKey($old)){continue}
        if($next.ContainsKey($new) -or $next[$old] -isnot [int] -or $next[$old] -lt 1){throw '旧购物间隔配置无效。'}
        $next[$new]=[long]$next[$old]*1000L
        $next.Remove($old)
    }
    $defaults=New-ShopTaskSettings
    if($legacy -and -not $next.ContainsKey('CloseDelayMs')){$next.CloseDelayMs=$defaults.CloseDelayMs}
    foreach($key in @('JitterMs','JumpOnVisit')){
        if(-not $next.ContainsKey($key)){$next[$key]=$defaults[$key]}
    }
    Test-ShopTaskSettings $next
    return $next
}
function Test-ShopTaskSettings($Settings) {
    $defaults=New-ShopTaskSettings
    if ($Settings -isnot [Collections.IDictionary] -or $Settings.Count -ne $defaults.Count -or
        @($Settings.Keys | Where-Object {$_ -cnotin $defaults.Keys}).Count) {throw '购物配置字段无效。'}
    foreach ($key in @('ReopenDelayMs','CloseDelayMs','JitterMs')) {
        $value=$Settings[$key]
        $minimum=if($key -eq 'JitterMs'){0}else{1}
        if(($value -isnot [int] -and $value -isnot [long]) -or $value -lt $minimum -or $value -gt ([long][int]::MaxValue*1000L)){
            throw '开关店间隔须为正整数毫秒，随机浮动须为非负整数毫秒。'
        }
    }
    if($Settings.JumpIntervalSeconds -isnot [int] -or $Settings.JumpIntervalSeconds -lt 0 -or
        $Settings.DurationSeconds -isnot [int] -or $Settings.DurationSeconds -lt 1){
        throw '跳跃间隔和最大购物时长须为整数秒，最大时长至少为 1 秒。'
    }
    if($Settings.JumpOnVisit -isnot [bool]){throw '开店跳跃须为开关值。'}
    if($Settings.InteractKey -isnot [string]){throw '请配置与目标互动的按键。'}
    $binding=ConvertFrom-AutoFightBinding $Settings.InteractKey
    if($binding.Code -in @(13,32)){throw '交互键须与聊天回车和跳跃空格分开。'}
}
function Get-AccountTaskModeLabel([string]$Mode) {
    return @{fish='钓鱼';fight='战斗';rest='放号';tame='抓宠';shop='购物'}[$Mode]
}
function Test-AccountTaskConfiguration($Config) {
    if ($Config.Version -isnot [int] -or $Config.Version -ne 1 -or $Config.Accounts -isnot [Collections.IDictionary] -or $Config.Bindings -isnot [Collections.IDictionary] -or
        @($Config.Keys | Where-Object {$_ -cnotin @('Version','MigrationComplete','Accounts','Bindings','Periods','Operations','Rest','Shop')}).Count) {throw '子战网任务配置格式无效。'}
    if ($Config.ContainsKey('Rest')) {Test-RestTaskSettings $Config.Rest}
    if ($Config.ContainsKey('Shop')) {$null=ConvertTo-ShopTaskSettings $Config.Shop}
    if($Config.ContainsKey('Operations')){Test-OperationTimings $Config.Operations}
    if($Config.ContainsKey('MigrationComplete') -and $Config.MigrationComplete -isnot [bool]){throw '旧配置迁移标识无效。'}
    $defaults=New-DetectionPeriods
    if ($Config.Periods -isnot [Collections.IDictionary] -or $Config.Periods.Count -ne $defaults.Count) {throw '检测周期配置不完整。'}
    foreach($key in $defaults.Keys) {
        $value=$Config.Periods[$key]
        if ($value -isnot [int] -or $value -lt 25 -or $value -gt 60000) {throw "$key 检测周期须为25–60000ms整数。"}
    }
    foreach($key in $Config.Accounts.Keys) {
        if ($key -notmatch '^(titan|forerver):([^\\/\p{C}]+)$') {throw '子战网任务标识无效。'}
        if($Config.Accounts[$key] -isnot [array]){throw '子战网角色任务必须为列表。'}
        $names=@{}
        foreach($role in $Config.Accounts[$key]) {
            if ($role.Name -isnot [string] -or -not (Test-WowDataName $role.Name) -or
                $role.Realm -isnot [string] -or -not $role.Realm -or $role.Realm -match '[\\/\p{C}]' -or
                $role.Mode -cnotin @('fish','fight','rest','shop') -or $role.Enabled -isnot [bool] -or $role.UseItem -isnot [bool]) {throw '角色任务字段无效。'}
            if ($role.Mode -ceq 'rest' -and ($key -cnotlike 'forerver:*' -or $role.UseItem)) {throw '放号仅支持无限服，钓鱼道具须关闭。'}
            if ($role.Mode -ceq 'shop' -and $role.UseItem) {throw '购物任务须关闭钓鱼道具。'}
            if($role.Keys.Count -ne 5 -or @($role.Keys | Where-Object {$_ -cnotin @('Name','Realm','Mode','Enabled','UseItem')}).Count){throw '角色任务存在未知字段。'}
            $identity=$role.Realm+'|'+$role.Name
            if ($names.ContainsKey($identity)) {throw '子战网角色记录重复。'};$names[$identity]=$true
        }
        $enabled=@($Config.Accounts[$key] | Where-Object {$_.Enabled})
        if (@($enabled | Group-Object {$_.Name} | Where-Object Count -gt 1).Count) {throw '同一子战网存在跨服务器同名的已启用角色，OCR无法唯一定位，请只启用其中一个。'}
    }
    foreach($key in $Config.Bindings.Keys) {
        $binding=$Config.Bindings[$key]
        if ($key -notmatch '^[1-9]\d*:[1-9]\d*$' -or $binding.Flavor -cnotin @('titan','forerver') -or
            $binding.Account -isnot [string] -or $binding.Account -match '[\\/\p{C}]') {throw '进程与子战网绑定格式无效。'}
        if($binding.Keys.Count -ne 2 -or @($binding.Keys | Where-Object {$_ -cnotin @('Flavor','Account')}).Count){throw '进程绑定存在未知字段。'}
    }
}
function Initialize-AccountTasks([string]$Path=(Join-Path $PSScriptRoot 'account-tasks.config.json')) {
    $config=@{Version=1;Accounts=@{};Bindings=@{};Periods=(New-DetectionPeriods)}
    if ([IO.File]::Exists($Path)) {$config=ConvertTo-TaskMap ([IO.File]::ReadAllText($Path) | ConvertFrom-Json);Test-AccountTaskConfiguration $config}
    if (-not $config.ContainsKey('Rest')) {$config.Rest=New-RestTaskSettings}
    $config.Shop=if($config.ContainsKey('Shop')){ConvertTo-ShopTaskSettings $config.Shop}else{New-ShopTaskSettings}
    if(-not $config.ContainsKey('Operations')){$config.Operations=Get-LegacyOperationTimings}
    if(-not $config.Operations.ContainsKey('FishColorRetryMs')){$config.Operations.FishColorRetryMs=3000}
    Test-OperationTimings $config.Operations
    if(-not $config.MigrationComplete -and -not $config.Accounts.Count -and $script:rotation.OcrIntervalMs){$config.Periods.OcrMs=[int]$script:rotation.OcrIntervalMs}
    $script:accountTasks=[pscustomobject]@{Path=$Path;Config=$config;Catalog=@{};Warnings=@()}
    Update-AccountTaskCatalog
}
function Update-AccountTaskCatalog {
    $catalog=@{}
    $byFlavor=@{};foreach($flavor in @('titan','forerver')){$byFlavor[$flavor]=@(Get-WowAccountCatalog $script:rotation.GameDirectories[$flavor])}
    foreach($flavor in @('titan','forerver')) {
        foreach($account in $byFlavor[$flavor]) {
            $key=$flavor+':'+$account.Name;$catalog[$key]=$account
            if (-not $script:accountTasks.Config.Accounts.ContainsKey($key)) {
                $roles=@(foreach($record in $account.Characters) {
                    # A conflicting legacy name/task is disabled for explicit review in Settings.
                    $legacy=@(foreach($plan in $script:rotation.Plans.Values) {if ($plan.Account -ceq $account.Name) {$plan.Slots | Where-Object {$_.Name -ceq $record.Name}}})
                    if($script:accountTasks.Config.MigrationComplete){$legacy=@()}
                    $modes=@($legacy.Mode | Sort-Object -Unique)
                    $ambiguous=@($account.Characters | Where-Object Name -ceq $record.Name).Count -gt 1
                    $other=if($flavor -eq 'titan'){'forerver'}else{'titan'}
                    if(@($byFlavor[$other] | Where-Object {$_.Name -ceq $account.Name}).Count){$ambiguous=$true}
                    if ($modes.Count -gt 1) {$script:accountTasks.Warnings+=($key+' / '+$record.Name+'：旧任务冲突，已停用，请核对。')}
                    @{Name=$record.Name;Realm=$record.Realm;Mode=$(if($modes.Count -eq 1){$modes[0]}else{'fish'});
                        Enabled=($legacy.Count -gt 0 -and $modes.Count -eq 1 -and -not $ambiguous);
                        UseItem=($modes.Count -eq 1 -and $modes[0] -eq 'fish' -and @($legacy | Where-Object UseItem).Count -gt 0)}
                })
                $script:accountTasks.Config.Accounts[$key]=$roles
            } else {
                # Newly recorded characters appear disabled; never silently enable a new role.
                foreach($record in $account.Characters) {
                    if (-not @($script:accountTasks.Config.Accounts[$key] | Where-Object {$_.Name -ceq $record.Name -and $_.Realm -ceq $record.Realm}).Count) {
                        $script:accountTasks.Config.Accounts[$key]+=,@{Name=$record.Name;Realm=$record.Realm;Mode='fish';Enabled=$false;UseItem=$false}
                    }
                }
            }
        }
    }
    $script:accountTasks.Catalog=$catalog
}
function Save-AccountTasks($Config=$script:accountTasks.Config) {
    Test-AccountTaskConfiguration $Config
    # The editor continues to live after Save; do not make its mutable draft the active configuration.
    $snapshot=ConvertTo-TaskMap ($Config | ConvertTo-Json -Depth 12 | ConvertFrom-Json)
    if (-not $snapshot.ContainsKey('Rest')) {$snapshot.Rest=New-RestTaskSettings}
    $snapshot.Shop=if($snapshot.ContainsKey('Shop')){ConvertTo-ShopTaskSettings $snapshot.Shop}else{New-ShopTaskSettings}
    if(-not $snapshot.ContainsKey('Operations')){$snapshot.Operations=if($script:accountTasks.Config.Operations){ConvertTo-TaskMap $script:accountTasks.Config.Operations}else{Get-LegacyOperationTimings}}
    if(-not $snapshot.Operations.ContainsKey('FishColorRetryMs')){$snapshot.Operations.FishColorRetryMs=3000}
    Test-OperationTimings $snapshot.Operations
    $snapshot.MigrationComplete=$true
    $temporary=$script:accountTasks.Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::WriteAllText($temporary,($snapshot | ConvertTo-Json -Depth 12),(New-Object Text.UTF8Encoding($false)))
        if([IO.File]::Exists($script:accountTasks.Path)){[IO.File]::Replace($temporary,$script:accountTasks.Path,[System.Management.Automation.Language.NullString]::Value)}
        else{[IO.File]::Move($temporary,$script:accountTasks.Path)}
        $script:accountTasks.Config=$snapshot
    } finally {if([IO.File]::Exists($temporary)){[IO.File]::Delete($temporary)}}
}
function Get-AccountTaskSignature($Roles) {
    return ConvertTo-Json -InputObject @($Roles | ForEach-Object {[ordered]@{Name=$_.Name;Realm=$_.Realm;Mode=$_.Mode;Enabled=$_.Enabled;UseItem=$_.UseItem}}) -Depth 6 -Compress
}
function Get-AccountTaskRoles($Row,[string]$Account=$Row.AccountName) {
    $root=$script:rotation.GameDirectories[$Row.Client.Flavor]
    if($root -and -not [string]::Equals([IO.Path]::GetFullPath($root).TrimEnd('\','/'),(Split-Path $Row.Client.ExecutablePath -Parent),[StringComparison]::OrdinalIgnoreCase)){return @()}
    $key=$Row.Client.Flavor+':'+$Account
    if (-not $script:accountTasks.Config.Accounts.ContainsKey($key) -or -not $script:accountTasks.Catalog.ContainsKey($key)) {return @()}
    $records=$script:accountTasks.Catalog[$key].Characters
    return @($script:accountTasks.Config.Accounts[$key] | Where-Object {
        $role=$_;$role.Enabled -and @($records | Where-Object {$_.Name -ceq $role.Name -and $_.Realm -ceq $role.Realm}).Count
    })
}
function Get-AccountDiscoveryCandidates($Row) {
    $root=$script:rotation.GameDirectories[$Row.Client.Flavor]
    if(-not $root -or -not [string]::Equals([IO.Path]::GetFullPath($root).TrimEnd('\','/'),(Split-Path $Row.Client.ExecutablePath -Parent),[StringComparison]::OrdinalIgnoreCase)){return @()}
    foreach($key in @($script:accountTasks.Catalog.Keys | Sort-Object)) {
        if(-not $key.StartsWith($Row.Client.Flavor+':',[StringComparison]::Ordinal)){continue}
        $account=$key.Substring($Row.Client.Flavor.Length+1)
        $names=@($script:accountTasks.Catalog[$key].Characters | ForEach-Object Name | Sort-Object -Unique)
        if($names.Count){
            @{
                Account=$account
                Names=$names
                OcrNames=@(if($Row.Client.Flavor -eq 'forerver') {
                    foreach($record in $script:accountTasks.Catalog[$key].Characters) {
                        @{Name=$record.Name;Text=($record.FullName -replace '[-\s]','')}
                        if ($record.Name.Contains(' ')) { @{Name=$record.Name;Text=$record.Name.Replace(' ', '')} }
                    }
                })
                Roles=@(Get-AccountTaskRoles $Row $account)
            }
        }
    }
}
function Test-AccountDiscoveryAvailable($Row) {
    $root=$script:rotation.GameDirectories[$Row.Client.Flavor]
    if(-not $root -or -not [string]::Equals([IO.Path]::GetFullPath($root).TrimEnd('\','/'),(Split-Path $Row.Client.ExecutablePath -Parent),[StringComparison]::OrdinalIgnoreCase)){return $false}
    # UI refresh needs only eligibility; materialize full name/task snapshots at command submission.
    foreach($key in $script:accountTasks.Catalog.Keys){
        if($key.StartsWith($Row.Client.Flavor+':',[StringComparison]::Ordinal) -and
            @(Get-AccountTaskRoles $Row $key.Substring($Row.Client.Flavor.Length+1)).Count){return $true}
    }
    return $false
}
