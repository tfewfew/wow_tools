. (Join-Path $PSScriptRoot 'migrate-bigfoot.ps1')

function ConvertFrom-WowSkillRecord([string]$Text,[string]$Group) {
    if($Text -ceq '?'){return $null}
    if($Text -ceq ''){return ,@()}
    if($Text.Length -gt 4096){throw 'Skill record is too large.'}
    $allowed=if($Group -ceq 'primary'){@(164,165,171,182,186,197,202,333,393,755,773)}else{@(129,185,356,794)}
    $skills=@();$seen=@{}
    foreach($part in $Text.Split(';')){
        $match=[regex]::Match($part,'\A(?<id>[1-9]\d{0,5})\|(?<name>[^|;{}\p{C}]{1,128})\|(?<rank>\d{1,6})\|(?<max>\d{1,6})\z')
        if(-not $match.Success){throw 'Invalid skill record.'}
        $id=[int]$match.Groups['id'].Value;$rank=[int]$match.Groups['rank'].Value;$maximum=[int]$match.Groups['max'].Value
        if($id -notin $allowed -or $seen.ContainsKey($id) -or $maximum -lt 1 -or $maximum -gt 100000 -or $rank -gt $maximum){throw 'Invalid skill identity or rank.'}
        $seen[$id]=$true
        $skills+=,[pscustomobject]@{Id=$id;Name=$match.Groups['name'].Value;Rank=$rank;MaxRank=$maximum}
    }
    return ,$skills
}
function ConvertFrom-WowLuaString([string]$Text) {
    return [regex]::Replace($Text,'\\(?<escape>\d{1,3}|.)',{
        param($escape)
        $value=$escape.Groups['escape'].Value
        switch($value){
            'n'{return "`n"} 'r'{return "`r"} 't'{return "`t"}
            '"'{return '"'} "'" {return "'"} '\'{return '\'}
            'a'{return [string][char]7} 'b'{return [string][char]8} 'f'{return [string][char]12} 'v'{return [string][char]11}
            default{if([int]$value -gt 255){throw 'Invalid Lua string escape.'};return [string][char][int]$value}
        }
    })
}
function Test-WowDataName([string]$Name) {
    return $Name -cmatch '\A[\p{L}\p{M}]{1,24}(?: [\p{L}\p{M}]{1,24})?\z'
}

function ConvertFrom-WowCharacterRecord([string]$Text) {
    # Parse only our flat data table. SavedVariables are never executed.
    if ($Text.Length -gt 16MB) {return $null}
    try {
        # Character settings share this file. Reuse the literal reader to locate
        # the unique top-level snapshot without matching nested or quoted data.
        $tables=Read-WowLuaData $Text
        if (-not $tables.ContainsKey('wowToolsCharacterRecord')) {return $null}
        $snapshot=$tables['wowToolsCharacterRecord']
        if ($snapshot.Kind -cne 'table' -or $snapshot.End-$snapshot.Start -gt 64KB) {return $null}
        $text=$Text.Substring($snapshot.Start,$snapshot.End-$snapshot.Start)
    } catch {return $null}
    $table=[regex]::Match($text,'\A\{(?<body>[^{}]*)\}\z')
    if (-not $table.Success) {return $null}
    $body=$table.Groups['body'].Value;$position=0;$values=@{}
    $field='\G\s*(?:\["(?<key>[A-Za-z]\w*)"\]|(?<key>[A-Za-z]\w*))\s*=\s*(?:"(?<text>(?:[^"\\\r\n]|\\(?:["\\nrt]|\d{1,3}))*)"|(?<number>-?\d+))\s*(?:,|\z)'
    $reader=[regex]::new($field,[Text.RegularExpressions.RegexOptions]::None,[timespan]::FromSeconds(1))
    try {
        while ($position -lt $body.Length -and $body.Substring($position).Trim()) {
            $match=$reader.Match($body,$position)
            if (-not $match.Success -or $match.Index -ne $position) {return $null}
            $key=$match.Groups['key'].Value
            if ($key -cnotin @('version','name','realm','level','freeBagSlots','recordedAt','professions','secondarySkills','bindLocation','maxLevel','classId') -or $values.ContainsKey($key)) {return $null}
            if ($key -cin @('name','realm','professions','secondarySkills','bindLocation')) {
                if (-not $match.Groups['text'].Success) {return $null}
                $values[$key]=ConvertFrom-WowLuaString $match.Groups['text'].Value
            } else {
                $number=0L
                if (-not $match.Groups['number'].Success -or -not [long]::TryParse($match.Groups['number'].Value,[ref]$number)) {return $null}
                $values[$key]=$number
            }
            $position=$match.Index+$match.Length
        }
        $expected=@('version','name','realm','level','freeBagSlots','recordedAt')
        if($values.version -in @(2,3,4,5,6)){$expected+=@('professions','secondarySkills')}
        if($values.version -in @(3,4,5,6)){$expected+='bindLocation'}
        if($values.version -eq 6){$expected+='classId'}
        if($values.version -eq 4){$expected+='maxLevel'}
        if ($values.Count -ne $expected.Count -or @($expected | Where-Object {-not $values.ContainsKey($_)}).Count -or $values.version -notin @(1,2,3,4,5,6) -or -not (Test-WowDataName $values.name) -or
            -not $values.realm -or $values.realm.Length -gt 128 -or $values.realm -match '[\p{C}\\/]' -or
            $values.level -lt 0 -or $values.level -gt 1000 -or $values.freeBagSlots -lt -1 -or $values.freeBagSlots -gt 11000 -or
            $values.recordedAt -lt 1 -or $values.recordedAt -gt 253402300799) {return $null}
        if($values.version -in @(3,4,5,6) -and ([string]::IsNullOrWhiteSpace($values.bindLocation) -or $values.bindLocation.Length -gt 256 -or
            $values.bindLocation -match '[{}\p{C}]')){return $null}
        if($values.version -eq 4 -and ($values.maxLevel -lt 0 -or $values.maxLevel -gt 1000)){return $null}
        if($values.version -eq 6 -and $values.classId -notin @(0,1,2,3,4,5,6,7,8,9,11)){return $null}
        return [pscustomobject]@{Name=$values.name;Realm=$values.realm;
            ClassId=$(if($values.version -eq 6 -and $values.classId -gt 0){[int]$values.classId}else{$null});
            EncodedProfessions=$values.professions;EncodedSecondarySkills=$values.secondarySkills;
            Level=$(if ($values.level -gt 0) {$values.level} else {$null});
            FreeBagSlots=$(if ($values.freeBagSlots -ge 0) {$values.freeBagSlots} else {$null});RecordedAt=$values.recordedAt;
            Professions=$(if($values.version -in @(2,3,4,5,6)){ConvertFrom-WowSkillRecord $values.professions 'primary'}else{$null});
            SecondarySkills=$(if($values.version -in @(2,3,4,5,6)){ConvertFrom-WowSkillRecord $values.secondarySkills 'secondary'}else{$null});
            BindLocation=$(if($values.version -in @(3,4,5,6) -and $values.bindLocation -cne '?'){$values.bindLocation}else{$null})}
    } catch {return $null}
}
function Read-WowCharacterRecord([string]$CharacterDirectory,[string]$Name,[string]$Realm,[switch]$ConnectedRealm) {
    try {
        $saved=Join-Path $CharacterDirectory 'SavedVariables';$path=Join-Path $saved 'wow_tools.lua'
        foreach ($itemPath in @($saved,$path)) {
            $item=Get-Item -LiteralPath $itemPath -Force -ErrorAction Stop
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {return $null}
        }
        if ($item.Length -gt 16MB) {return $null}
        $text=[IO.File]::ReadAllText($path)
        $record=ConvertFrom-WowCharacterRecord $text
        if (-not $record -or $record.Name -cne $Name -or (-not $ConnectedRealm -and $record.Realm -cne $Realm)) {return $null}
        return $record
    } catch {return $null}
}

function Get-WowDataDirectories([string]$Path) {
    if (-not [IO.Directory]::Exists($Path)) { return }
    $directory = Get-Item -LiteralPath $Path -Force
    if ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    Get-ChildItem -LiteralPath $Path -Directory | Where-Object {
        $_.Name -cne 'SavedVariables' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
    } | Sort-Object Name
}

function Get-WowCharacterDirectories([string]$AccountPath) {
    foreach ($realm in Get-WowDataDirectories $AccountPath) {
        foreach ($directory in Get-WowDataDirectories $realm.FullName) {
            $name = $directory.Name
            $displayRealm = $realm.Name
            $connected = $realm.Name -cmatch '^[1-9]\d{0,9}$' -and
                $name -cmatch '^(?<name>[^-]+)-(?<realm>[^\p{C}\\/]{1,128})$'
            if ($connected) {
                $name = $Matches['name']
                $displayRealm = $Matches['realm']
            }
            if (Test-WowDataName $name) {
                [pscustomobject]@{ Path=$directory.FullName; Name=$name; Realm=$realm.Name
                    DisplayRealm=$displayRealm; Connected=$connected }
            }
        }
    }
}

function Read-WowDataFile([string]$SavedPath) {
    $path = Join-Path $SavedPath 'wow_tools.lua'
    if (-not [IO.File]::Exists($path)) { return }
    foreach ($itemPath in @($SavedPath, $path)) {
        $item = Get-Item -LiteralPath $itemPath -Force -ErrorAction Stop
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'SavedVariables path is linked.' }
    }
    if ($item.Length -gt 16MB) { throw 'SavedVariables file exceeds the size limit.' }
    return [IO.File]::ReadAllText($path)
}

function Get-WowDataField($Table, [string]$Key) {
    if ($Table.Kind -ceq 'table') { return $Table.Fields[$Key] }
}

function Get-WowDataString([string]$Text, $Table, [string]$Key, [int]$Maximum) {
    $field = Get-WowDataField $Table $Key
    if ($field.Kind -cne 'string' -or $field.End - $field.Start -gt $Maximum * 4 + 2) { return }
    try { $value = ConvertFrom-WowLuaString $Text.Substring($field.Start + 1, $field.End - $field.Start - 2) }
    catch { return }
    if ($value.Length -le $Maximum -and $value -cnotmatch '\p{Cc}') { return [string]$value }
}

function Get-WowDataInteger([string]$Text, $Table, [string]$Key, [long]$Minimum, [long]$Maximum) {
    $field = Get-WowDataField $Table $Key
    if ($field.Kind -cne 'number' -or $field.End - $field.Start -gt 20) { return }
    $value = 0L
    if ([long]::TryParse($Text.Substring($field.Start, $field.End - $field.Start), [ref]$value) -and
        $value -ge $Minimum -and $value -le $Maximum) { return $value }
}

function Test-WowDataRealm([string]$Realm) {
    return -not [string]::IsNullOrWhiteSpace($Realm) -and $Realm.Length -le 128 -and $Realm -cnotmatch '[\p{Cc}\\/]'
}

function Read-WowDataRealmLevels([string]$Text, $Table) {
    $levels = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    if ($Table.Kind -ceq 'table') {
        foreach ($key in $Table.Fields.Keys) {
            try { $realm = ConvertFrom-WowLuaString $key } catch { continue }
            if (-not (Test-WowDataRealm $realm)) { continue }
            $entry = $Table.Fields[$key]
            $level = Get-WowDataInteger $Text $entry 'maxLevel' 1 1000
            $stamp = Get-WowDataInteger $Text $entry 'recordedAt' 1 253402300799
            if ($level -and $stamp) { $levels[$realm] = [pscustomobject]@{MaxLevel=$level; RecordedAt=$stamp} }
        }
    }
    return ,$levels
}

function ConvertFrom-WowPanelSkills([string]$Text, $Table, [string]$Key, [string]$Group) {
    $value = Get-WowDataString $Text $Table $Key 4096
    if ($null -eq $value) { return $null }
    try { return ,(ConvertFrom-WowSkillRecord $value $Group) }
    catch { return $null }
}

function Read-WowAccountCharacterData([string]$AccountPath) {
    try {
        $text = Read-WowDataFile (Join-Path $AccountPath 'SavedVariables')
        if (-not $text) { return }
        $database = (Read-WowLuaData $text)['wowToolsCharacterInfoDB']
    } catch { return }
    $roles = [Collections.Generic.List[object]]::new()
    $characters = Get-WowDataField $database 'characters'
    if ($characters.Kind -ceq 'table') {
        foreach ($key in $characters.Fields.Keys) {
            $role = $characters.Fields[$key]
            $name = Get-WowDataString $text $role 'name' 49
            $realm = Get-WowDataString $text $role 'realm' 128
            if (-not (Test-WowDataName $name) -or -not (Test-WowDataRealm $realm) -or
                $key -cne "$name@$($realm.Replace(' ', ''))") { continue }
            $alias = Get-WowDataString $text $role 'displayRealm' 128
            if (-not (Test-WowDataRealm $alias)) { $alias = $realm }
            $classId = Get-WowDataInteger $text $role 'classId' 1 11
            if ($classId -notin @(1,2,3,4,5,6,7,8,9,11)) { $classId = $null }
            $roles.Add([pscustomobject]@{ Name=$name; Realm=$realm; DisplayRealm=$alias; ClassId=$classId
                Level=(Get-WowDataInteger $text $role 'level' 1 1000)
                FreeBagSlots=(Get-WowDataInteger $text $role 'freeBagSlots' 0 11000)
                RecordedAt=(Get-WowDataInteger $text $role 'recordedAt' 1 253402300799)
                Professions=(ConvertFrom-WowPanelSkills $text $role 'professions' 'primary')
                SecondarySkills=(ConvertFrom-WowPanelSkills $text $role 'secondarySkills' 'secondary')
                BindLocation=(Get-WowDataString $text $role 'bindLocation' 256) })
        }
    }
    $aliases = @(Get-WowCharacterDirectories $AccountPath | Where-Object Connected)
    foreach ($group in $roles | Group-Object -Property Name -CaseSensitive) {
        foreach ($role in $group.Group) {
            if ($group.Count -eq 1 -and $role.Realm -ceq $role.DisplayRealm) {
                $labels = @($aliases | Where-Object Name -ceq $role.Name | Select-Object -ExpandProperty DisplayRealm -Unique)
                if ($labels.Count -eq 1) { $role.DisplayRealm = $labels[0] }
            }
            $role | Add-Member NoteProperty FullName "$($role.Name)-$($role.DisplayRealm)"
        }
    }
    $levels = Read-WowDataRealmLevels $text (Get-WowDataField $database 'realmLevels')
    return [pscustomobject]@{ Characters=$roles.ToArray(); RealmLevels=$levels }
}
