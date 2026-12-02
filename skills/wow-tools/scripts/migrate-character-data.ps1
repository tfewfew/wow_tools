. (Join-Path $PSScriptRoot 'character-data.ps1')

function ConvertTo-WowDataString([string]$Value) {
    return '"' + $Value.Replace('\', '\\').Replace('"', '\"') + '"'
}

function ConvertTo-WowDataEntry([string]$Key, [string]$Literal) {
    return ('[{0}] = {1},' -f (ConvertTo-WowDataString $Key), $Literal)
}

function Add-WowDataTableFields($Edits, $Table, $Fields) {
    if (-not $Fields.Count) { return }
    $separator = if ($Table.NeedsSeparator) { ',' } else { '' }
    $Edits.Add([pscustomobject]@{Start=$Table.End-1; Length=0; Text=$separator + "`n" + ($Fields -join "`n") + "`n"})
}

function Get-WowLegacyAccountCharacters([string]$AccountPath) {
    $roles = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($directory in Get-WowCharacterDirectories $AccountPath) {
        $record = Read-WowCharacterRecord $directory.Path $directory.Name $directory.Realm -ConnectedRealm:$directory.Connected
        if (-not $record) { continue }
        $key = $record.Name + '@' + $record.Realm.Replace(' ', '')
        $previous = $roles[$key]
        if ($previous -and $previous.RecordedAt -ge $record.RecordedAt) { continue }
        $record | Add-Member NoteProperty DisplayRealm $directory.DisplayRealm
        $roles[$key] = $record
    }
    return ,$roles
}

function New-WowCharacterDataMigration([string]$AccountPath) {
    $saved = Join-Path $AccountPath 'SavedVariables'
    if ([IO.Directory]::Exists($saved) -and ((Get-Item -LiteralPath $saved).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Character database SavedVariables path is linked.'
    }
    $original = Read-WowDataFile $saved
    $hadTarget = $null -ne $original
    $original = [string]$original
    $globals = Read-WowLuaData $original
    $db = $globals['wowToolsCharacterInfoDB']
    if ((Get-WowDataInteger $original $db 'profileMigrationVersion' 1 1000) -ge 1) { return }
    $oldRealmLevels = Read-WowDataRealmLevels $original $globals['wowToolsRealmLevels']
    $oldRoles = Get-WowLegacyAccountCharacters $AccountPath
    if (-not $oldRoles.Count -and -not $oldRealmLevels.Count) { return }

    $edits = [Collections.Generic.List[object]]::new()
    $rootFields = [Collections.Generic.List[string]]::new()
    $newRoles = [Collections.Generic.List[string]]::new()
    $newLevels = [Collections.Generic.List[string]]::new()
    $characters = Get-WowDataField $db 'characters'
    $levels = Get-WowDataField $db 'realmLevels'
    $classFiles = @('', 'WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'DEATHKNIGHT', 'SHAMAN', 'MAGE', 'WARLOCK', '', 'DRUID')

    foreach ($key in $oldRoles.Keys) {
        $old = $oldRoles[$key]
        $escapedKey = (ConvertTo-WowDataString $key).Trim('"')
        $role = Get-WowDataField $characters $escapedKey
        if ($role -and $role.Kind -cne 'table') { throw 'Existing character record is not a literal table.' }
        $fields = [Collections.Generic.List[string]]::new()
        $values = [ordered]@{
            name=$old.Name; realm=$old.Realm; displayRealm=$old.DisplayRealm
            level=$old.Level; classId=$old.ClassId; freeBagSlots=$old.FreeBagSlots; recordedAt=$old.RecordedAt
            professions=$old.EncodedProfessions; secondarySkills=$old.EncodedSecondarySkills; bindLocation=$old.BindLocation
        }
        if ($old.ClassId -and -not (Get-WowDataField $role 'classId')) { $values['classFile'] = $classFiles[$old.ClassId] }
        foreach ($field in $values.Keys) {
            $value = $values[$field]
            if ($null -eq $value -or $value -ceq '?' -or (Get-WowDataField $role $field)) { continue }
            $literal = if ($value -is [string]) { ConvertTo-WowDataString $value } else { [string]$value }
            $fields.Add((ConvertTo-WowDataEntry $field $literal))
        }
        if ($role) { Add-WowDataTableFields $edits $role $fields }
        else { $newRoles.Add((ConvertTo-WowDataEntry $key ("{`n" + ($fields -join "`n") + "`n}"))) }
    }

    foreach ($realm in $oldRealmLevels.Keys) {
        $old = $oldRealmLevels[$realm]
        $key = (ConvertTo-WowDataString $realm).Trim('"')
        $existing = Get-WowDataField $levels $key
        $currentStamp = Get-WowDataInteger $original $existing 'recordedAt' 1 253402300799
        if ($currentStamp -and $currentStamp -ge $old.RecordedAt) { continue }
        $literal = '{ maxLevel = ' + $old.MaxLevel + ', recordedAt = ' + $old.RecordedAt + ' }'
        if ($existing) {
            $edits.Add([pscustomobject]@{Start=$existing.Start; Length=$existing.End-$existing.Start; Text=$literal})
        } else { $newLevels.Add((ConvertTo-WowDataEntry $realm $literal)) }
    }

    foreach ($group in @(@{Key='characters'; Table=$characters; Fields=$newRoles}, @{Key='realmLevels'; Table=$levels; Fields=$newLevels})) {
        if ($group.Table.Kind -ceq 'table') { Add-WowDataTableFields $edits $group.Table $group.Fields }
        else {
            if ($group.Table) { throw 'Existing character database section is not a literal table.' }
            $rootFields.Add((ConvertTo-WowDataEntry $group.Key ("{`n" + ($group.Fields -join "`n") + "`n}")))
        }
    }
    $rootFields.Add((ConvertTo-WowDataEntry 'profileMigrationVersion' '1'))
    if ($db.Kind -ceq 'table') { Add-WowDataTableFields $edits $db $rootFields }
    else {
        $literal = "{`n" + ($rootFields -join "`n") + "`n}"
        if ($db) {
            if ($original.Substring($db.Start, $db.End - $db.Start) -cne 'nil') { throw 'Existing character database is not a literal table.' }
            $edits.Add([pscustomobject]@{Start=$db.Start; Length=$db.End-$db.Start; Text=$literal})
        } else {
            $edits.Add([pscustomobject]@{Start=$original.Length; Length=0; Text="`nwowToolsCharacterInfoDB = $literal`n"})
        }
    }
    $merged = $original
    foreach ($edit in $edits | Sort-Object Start -Descending) {
        $merged = $merged.Remove($edit.Start, $edit.Length).Insert($edit.Start, $edit.Text)
    }
    return [pscustomobject]@{SavedPath=$saved; HadTarget=$hadTarget; Original=$original; Merged=$merged; AddedRoles=$newRoles.Count}
}

function Assert-WowCharacterMigrationClientClosed($Profile) {
    $exe = Join-Path $Profile.GameRoot $Profile.Executable
    $name = [IO.Path]::GetFileNameWithoutExtension($exe)
    $running = Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path -eq $exe }
    if ($running) { throw "Exit $($Profile.Flavor) normally before migrating its character database." }
}
