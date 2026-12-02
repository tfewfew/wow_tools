# Read the role panel's account SavedVariables, never login credentials.
. (Join-Path $PSScriptRoot 'wowAuto.Classes.ps1')
. (Join-Path $PSScriptRoot '..\..\skills\wow-tools\scripts\character-data.ps1')
function Format-WowCharacterSkills($Skills) {
    if($null -eq $Skills){return '未知'}
    if(-not @($Skills).Count){return '未学习'}
    return (@($Skills | ForEach-Object {$_.Name+' '+$_.Rank+'/'+$_.MaxRank}) -join "`n")
}
function Get-WowCharacterDisplayName($Record) {
    if ($Record.FullName) {return [string]$Record.FullName}
    if ($Record.Realm) {return $Record.Name+'-'+$Record.Realm}
    return [string]$Record.Name
}
function Get-WowCharacterLevelGroups($Roles,$Records,$RealmLevels=@{}) {
    $full=@();$leveling=@();$order=0
    foreach($role in $Roles){
        $record=@($Records | Where-Object {$_.Name -ceq $role.Name -and $_.Realm -ceq $role.Realm})
        if($record.Count -ne 1){continue}
        $maximum=$null
        if($RealmLevels -and $RealmLevels.ContainsKey($record[0].Realm)){$maximum=$RealmLevels[$record[0].Realm].MaxLevel}
        $entry=[pscustomobject]@{Role=$role;Record=$record[0];MaxLevel=$maximum;Order=$order++}
        if($null -ne $record[0].Level -and $null -ne $maximum -and $record[0].Level -ge $maximum){$full+=,$entry}
        else{$leveling+=,$entry}
    }
    $leveling=@($leveling | Sort-Object -Property @{Expression={if($null -eq $_.Record.Level){-1}else{$_.Record.Level}};Descending=$true},Order)
    return [pscustomobject]@{Full=$full;Leveling=$leveling}
}
function ConvertTo-RotationGameDirectories($Value) {
    $roots=@{}
    $keys=if ($Value -is [Collections.IDictionary]) {@($Value.Keys)} else {@($Value.PSObject.Properties.Name)}
    if ($keys.Count -ne 2 -or @($keys | Where-Object {$_ -cnotin @('titan','forerver')}).Count) {throw '游戏目录须分别配置两服。'}
    foreach ($flavor in @('titan','forerver')) {
        $path=$Value.$flavor
        if ($path -isnot [string] -or $path -match '[\p{C}]' -or ($path -and -not [IO.Path]::IsPathRooted($path))) {throw '游戏目录格式无效。'}
        # Reading existing config does not require the disk/client to be online.
        $roots[$flavor]=$path
    }
    return $roots
}
function Set-RowSlotTask($Row,$Slot) {
    $Row.SlotUseItem=$Slot.Mode -eq 'fish' -and $Slot.PSObject.Properties['UseItem'] -and [bool]$Slot.UseItem
    Set-RowTaskMode $Row $Slot.Mode
}
function Get-WowAccountCatalog([string]$GameDirectory) {
    if (-not $GameDirectory) { return }
    $root = Join-Path $GameDirectory 'WTF\Account'
    $levels = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $accounts = foreach ($account in Get-WowDataDirectories $root) {
        $data = Read-WowAccountCharacterData $account.FullName
        if ($data) {
            foreach ($realm in $data.RealmLevels.Keys) {
                $entry = $data.RealmLevels[$realm]
                $previous = $levels[$realm]
                if (-not $previous -or $entry.RecordedAt -gt $previous.RecordedAt) { $levels[$realm] = $entry }
                elseif ($entry.RecordedAt -eq $previous.RecordedAt -and $entry.MaxLevel -ne $previous.MaxLevel) {
                    $levels[$realm] = [pscustomobject]@{MaxLevel=$null; RecordedAt=$entry.RecordedAt}
                }
            }
        }
        [pscustomobject]@{Name=$account.Name; Characters=@($data.Characters | Where-Object { $null -ne $_ }); RealmLevels=$levels}
    }
    return $accounts
}

function Resolve-WowGameDirectory([string]$Path,[string]$Flavor) {
    if ($Flavor -cnotin @('titan','forerver')) {throw '客户端版本无效。'}
    if (-not $Path.Trim()) {return ''}
    if (-not [IO.Path]::IsPathRooted($Path)) {throw '游戏目录须为绝对路径。'}
    $full=[IO.Path]::GetFullPath($Path.Trim())
    if ($full -ne [IO.Path]::GetPathRoot($full)) {$full=$full.TrimEnd('\','/')}
    [string[]]$products=if ($Flavor -eq 'titan') {@('_classic_titan_')} else {@('_forever_','_cn_beta_')}
    $executable=if ($Flavor -eq 'titan') {'WowClassic.exe'} else {'Wow.exe'}
    if ((Split-Path $full -Leaf) -notin $products) {
        $parent=$full;$full=Join-Path $parent $products[0]
        foreach($product in $products){
            $candidate=Join-Path $parent $product
            if([IO.File]::Exists((Join-Path $candidate $executable))){$full=$candidate;break}
        }
    }
    $exe=Join-Path $full $executable
    if (-not [IO.File]::Exists($exe)) {throw "目录内没有对应客户端：$exe"}
    $version=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion
    if ([WowAuto.NativeInput]::GetClientFlavor($exe,$version) -ne $Flavor) {throw '游戏目录与所选版本不符。'}
    return $full
}
function Get-RowAccounts($Row) {
    $root=$script:rotation.GameDirectories[$Row.Client.Flavor]
    if ($root -and -not [string]::Equals([IO.Path]::GetFullPath($root).TrimEnd('\','/'),(Split-Path $Row.Client.ExecutablePath -Parent),[StringComparison]::OrdinalIgnoreCase)) {
        throw '进程的客户端目录与设置中的游戏目录不一致，请修改对应版本的目录。'
    }
    return @(Get-WowAccountCatalog $root)
}
function Get-RowAccountNames($Row,[string]$Account=$Row.AccountName) {
    $entry=@(Get-RowAccounts $Row | Where-Object {$_.Name -ceq $Account})
    if ($entry.Count -ne 1) {return @()}
    return @($entry[0].Characters.Name | Sort-Object -Unique)
}
function Test-RowAccountPlan($Row,$Plan,[string]$Account=$Row.AccountName) {
    $accounts=@(Get-RowAccounts $Row)
    if (-not $Account -or -not @($accounts | Where-Object {$_.Name -ceq $Account}).Count) {throw '请设置游戏目录，并为当前进程选择存在的子战网。'}
    $names=@(Get-RowAccountNames $Row $Account)
    foreach ($slot in $Plan.Slots) {
        if ($slot.Name -and $slot.Name -cnotin $names) {throw "子战网 $Account 的插件记录中没有角色：$($slot.Name)。请登录该角色并正常下线，再刷新。"}
    }
}
function Update-RowAccountChoices($Row) {
    if (-not $Row.PSObject.Properties['AccountName']) {return}
    try {
        $accounts=@(Get-RowAccounts $Row)
        $plan=Get-RowRotationPlan $Row
        $selected=if ($plan.PSObject.Properties['Account']) {[string]$plan.Account} else {''}
        # A sole account or a uniquely matching legacy plan is safe to suggest; timestamps are not process identity.
        if (-not $plan.PSObject.Properties['Account']) {
            $used=@($plan.Slots | Where-Object {$_.Name} | ForEach-Object {$_.Name})
            $candidates=@($accounts | Where-Object {
                $names=@($_.Characters.Name)
                -not @($used | Where-Object {$_ -cnotin $names}).Count
            })
            if ($candidates.Count -eq 1) {$selected=$candidates[0].Name}
        }
        $Row.AccountName=$selected
        $Row.AccountNames=@($accounts | ForEach-Object {$_.Name})
        $Row.AccountError=if ($selected -and $selected -cnotin $Row.AccountNames) {'已保存子战网不存在，请重新选择。'} else {''}
    } catch {
        $Row.AccountName='';$Row.AccountNames=@();$Row.AccountError='账号目录读取失败：'+$_.Exception.Message
    }
}
function Initialize-RowAccount($Row) {
    $Row | Add-Member NoteProperty AccountName ''
    $Row | Add-Member NoteProperty AccountNames @()
    $Row | Add-Member NoteProperty AccountError ''
    Update-RowAccountChoices $Row
}
function New-GameDirectorySettingsPage {
    $page=New-Object System.Windows.Forms.TabPage;$page.Text='游戏目录';$page.BackColor=$script:uiColors.Background;$page.AutoScroll=$true
    $hint=New-Object System.Windows.Forms.Label;$hint.Text='选择客户端目录，或包含客户端的魔兽世界总目录。读取 WTF\\Account 下的子战网及插件角色记录；账号归属由每个进程的子战网选项指定。';$hint.SetBounds(20,20,920,70);$page.Controls.Add($hint)
    $inputs=@{}
    $i=0
    foreach ($flavor in @('titan','forerver')) {
        $y=110+$i*95;$i++
        $label=New-Object System.Windows.Forms.Label;$label.Text=if ($flavor -eq 'titan') {'时光服目录'} else {'无限服目录'};$label.SetBounds(20,$y,140,32)
        $text=New-Object System.Windows.Forms.TextBox;$text.Text=$script:rotation.GameDirectories[$flavor];$text.SetBounds(165,$y,620,34);$text.BackColor=$script:uiColors.Input;$text.ForeColor=$script:uiColors.Text
        $browse=New-Object WowAuto.DimButton;$browse.Text='浏览';$browse.SetBounds(805,$y,100,34);Set-UiButtonStyle $browse;$browse.Tag=$text
        $browse.Add_Click({param($sender,$e)
            $picker=New-Object System.Windows.Forms.FolderBrowserDialog
            try {$picker.SelectedPath=$sender.Tag.Text;if ($picker.ShowDialog($sender.FindForm()) -eq 'OK') {$sender.Tag.Text=$picker.SelectedPath}} finally {$picker.Dispose()}
        })
        $inputs[$flavor]=$text;$page.Controls.AddRange([System.Windows.Forms.Control[]]@($label,$text,$browse))
    }
    $errorLabel=New-Object System.Windows.Forms.Label;$errorLabel.SetBounds(20,305,900,110)
    $errorLabel.Text='角色列表只显示有插件保存记录的角色。上线和下线都会采集资料，无需启动检测；正常下线或 /reload 落盘后再刷新。等级与背包空格为最近保存快照。留空可停用该版本扫描。'
    $save=New-Object WowAuto.DimButton;$save.Text='保存游戏目录';$save.SetBounds(20,440,180,38);Set-UiButtonStyle $save $true
    $page.Tag=[pscustomobject]@{Inputs=$inputs;Error=$errorLabel;Save=$save};$save.Tag=$page
    $save.Add_Click({param($sender,$e)
        $editor=$sender.Tag.Tag
        try {
            $roots=@{};foreach ($flavor in @('titan','forerver')) {$roots[$flavor]=Resolve-WowGameDirectory $editor.Inputs[$flavor].Text $flavor;[void](Get-WowAccountCatalog $roots[$flavor])}
            Save-RotationConfiguration -GameDirectories $roots
            foreach ($row in $script:rows.Values) {Stop-Row $row '游戏目录已保存，请核对子战网和角色编排。' -CancelExit;$row.Validated=$false;Update-RowAccountChoices $row}
            foreach ($flavor in @('titan','forerver')) {$editor.Inputs[$flavor].Text=$roots[$flavor]}
            $editor.Error.Text='游戏目录已保存，子战网列表已刷新。'
        } catch {$editor.Error.Text=$_.Exception.Message}
    })
    $page.Controls.AddRange([System.Windows.Forms.Control[]]@($errorLabel,$save));return $page
}
