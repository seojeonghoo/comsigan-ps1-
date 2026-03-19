param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('search', 'timetable')]
    [string]$Command,

    [Parameter(Position = 1)]
    [string]$Query,

    [string]$School,
    [int]$SchoolCode,
    [int]$Grade = 1,
    [int]$Class = 1,
    [int]$Week,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$BaseUrl = 'http://comci.net:4082'
$SchoolPrefix = '73629_'
$EucKr = [System.Text.Encoding]::GetEncoding(51949)
$Utf8 = [System.Text.Encoding]::UTF8

function Join-Codes {
    param(
        [Parameter(Mandatory = $true)]
        [int[]]$Codes
    )

    return (-join ($Codes | ForEach-Object { [char]$_ }))
}

$DefaultSchoolName = Join-Codes @(0xD55C, 0xAD6D, 0xB514, 0xC9C0, 0xD138, 0xBBF8, 0xB514, 0xC5B4, 0xACE0)
$DefaultSchoolArea = Join-Codes @(0xC548, 0xC0B0)
$DefaultSchoolCode = 29175

$Prop = @{
    SchoolSearch       = (Join-Codes @(0xD559, 0xAD50, 0xAC80, 0xC0C9))
    SyncGroup          = (Join-Codes @(0xB3D9, 0xC2DC, 0xADF8, 0xB8F9))
    Split              = (Join-Codes @(0xBD84, 0xB9AC))
    CurrentData        = ((Join-Codes @(0xC790, 0xB8CC)) + '147')
    BaseData           = ((Join-Codes @(0xC790, 0xB8CC)) + '481')
    RoomData           = ((Join-Codes @(0xC790, 0xB8CC)) + '245')
    UseRoom            = (Join-Codes @(0xAC15, 0xC758, 0xC2E4))
    Subjects           = ((Join-Codes @(0xC790, 0xB8CC)) + '492')
    Teachers           = ((Join-Codes @(0xC790, 0xB8CC)) + '446')
    ClassCounts        = (Join-Codes @(0xD559, 0xAE09, 0xC218))
    VirtualClassCounts = (Join-Codes @(0xAC00, 0xC0C1, 0xD559, 0xAE09, 0xC218))
    TodayWeek          = ((Join-Codes @(0xC624, 0xB298)) + 'r')
    WeekRanges         = (Join-Codes @(0xC77C, 0xC790, 0xC790, 0xB8CC))
    SchoolName         = (Join-Codes @(0xD559, 0xAD50, 0xBA85))
    RegionName         = (Join-Codes @(0xC9C0, 0xC5ED, 0xBA85))
    UpdatedAt          = ((Join-Codes @(0xC790, 0xB8CC)) + '244')
    PeriodTimes        = (Join-Codes @(0xC77C, 0xACFC, 0xC2DC, 0xAC04))
}

function Get-Prop {
    param(
        [Parameter(Mandatory = $true)]
        $Object,
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }

    Write-Output -NoEnumerate $property.Value
}

function Has-Prop {
    param(
        [Parameter(Mandatory = $true)]
        $Object,
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return $null -ne $Object.PSObject.Properties[$Name]
}

function Get-ArrayValue {
    param(
        [Parameter(Mandatory = $true)]
        $Array,
        [Parameter(Mandatory = $true)]
        [int[]]$Indexes
    )

    $current = $Array
    foreach ($index in $Indexes) {
        if ($null -eq $current) {
            return $null
        }

        if ($current -isnot [System.Collections.IList]) {
            return $null
        }

        if ($index -lt 0 -or $index -ge $current.Count) {
            return $null
        }

        $current = $current[$index]
    }

    return $current
}

function Get-ArrayIntValue {
    param(
        [Parameter(Mandatory = $true)]
        $Array,
        [Parameter(Mandatory = $true)]
        [int[]]$Indexes,
        [int]$Default = 0
    )

    $value = Get-ArrayValue -Array $Array -Indexes $Indexes
    if ($null -eq $value) {
        return $Default
    }

    return [int]$value
}

function ConvertTo-EucKrPercentEncoded {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    $bytes = $EucKr.GetBytes($Text)
    return (($bytes | ForEach-Object { '%' + $_.ToString('X2') }) -join '')
}

function Invoke-ComciRequest {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url
    )

    $client = New-Object System.Net.WebClient
    try {
        $bytes = $client.DownloadData($Url)
        return $Utf8.GetString($bytes)
    }
    finally {
        $client.Dispose()
    }
}

function ConvertFrom-ComciRawJson {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RawText
    )

    $lastBrace = $RawText.LastIndexOf('}')
    if ($lastBrace -lt 0) {
        throw 'Invalid response: missing JSON terminator.'
    }

    $json = $RawText.Substring(0, $lastBrace + 1)
    return $json | ConvertFrom-Json
}

function Search-ComciSchool {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Keyword
    )

    $encoded = ConvertTo-EucKrPercentEncoded -Text $Keyword
    $raw = Invoke-ComciRequest -Url "$BaseUrl/36179?17384l$encoded"
    $data = ConvertFrom-ComciRawJson -RawText $raw

    $rows = Get-Prop -Object $data -Name $Prop.SchoolSearch
    $results = @()
    foreach ($row in $rows) {
        if ([int]$row[0] -eq 0) {
            continue
        }

        $results += [PSCustomObject]@{
            Region     = [string]$row[1]
            SchoolName = [string]$row[2]
            SchoolCode = [int]$row[3]
        }
    }

    return $results
}

function Resolve-ComciSchool {
    param(
        [string]$Name,
        [int]$Code
    )

    if ($Code -gt 0) {
        return [PSCustomObject]@{
            Region     = ''
            SchoolName = ''
            SchoolCode = $Code
        }
    }

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return [PSCustomObject]@{
            Region     = $DefaultSchoolArea
            SchoolName = $DefaultSchoolName
            SchoolCode = $DefaultSchoolCode
        }
    }

    $matches = @(Search-ComciSchool -Keyword $Name)
    if ($matches.Count -eq 0) {
        throw ("No school matched '{0}'. Run '.\comtime.ps1 search ""{0}""' first." -f $Name)
    }

    $exact = @($matches | Where-Object { $_.SchoolName -eq $Name })
    if ($exact.Count -eq 1) {
        return $exact[0]
    }

    if ($matches.Count -eq 1) {
        return $matches[0]
    }

    $preview = ($matches | Select-Object -First 10 | ForEach-Object {
        '{0} [{1}]' -f $_.SchoolName, $_.SchoolCode
    }) -join ', '
    throw ("Multiple schools matched '{0}'. Use -SchoolCode. Matches: {1}" -f $Name, $preview)
}

function Get-ComciTimetableData {
    param(
        [Parameter(Mandatory = $true)]
        [int]$Code,
        [int]$Range = 1
    )

    $payload = '{0}{1}_0_{2}' -f $SchoolPrefix, $Code, $Range
    $base64 = [Convert]::ToBase64String([System.Text.Encoding]::ASCII.GetBytes($payload))
    $raw = Invoke-ComciRequest -Url "$BaseUrl/36179?$base64"
    return ConvertFrom-ComciRawJson -RawText $raw
}

function Get-ComciTeacherIndex {
    param(
        [int]$Value,
        [int]$Split
    )

    if ($Split -eq 100) {
        return [math]::Floor($Value / $Split)
    }

    return $Value % $Split
}

function Get-ComciSubjectBucket {
    param(
        [int]$Value,
        [int]$Split
    )

    if ($Split -eq 100) {
        return $Value % $Split
    }

    return [math]::Floor($Value / $Split)
}

function Get-ComciTimePrefix {
    param(
        [int]$Bucket,
        [int]$Split
    )

    if ($Split -eq 100) {
        return ''
    }

    $prefixCode = [math]::Floor($Bucket / $Split)
    if ($prefixCode -ge 1 -and $prefixCode -le 26) {
        return ([string][char]($prefixCode + 64)) + '_'
    }

    return ''
}

function Get-ComciSyncGroupCode {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$Grade,
        [int]$ClassNumber,
        [int]$SubjectIndex,
        [int]$Day,
        [int]$Period
    )

    if (-not (Has-Prop -Object $Data -Name $Prop.SyncGroup)) {
        return ''
    }

    $syncGroups = Get-Prop -Object $Data -Name $Prop.SyncGroup
    if ($null -eq $syncGroups) {
        return ''
    }

    $splitValue = Get-Prop -Object $Data -Name $Prop.Split
    $split = if ($null -eq $splitValue) { 100 } else { [int]$splitValue }
    $currentData = Get-Prop -Object $Data -Name $Prop.CurrentData

    for ($i = 1; $i -le [int]$syncGroups[0][0]; $i++) {
        for ($k = 1; $k -le 2; $k++) {
            $matched = $false
            for ($j = 1; $j -le [int]$syncGroups[$i][0]; $j++) {
                $item = [int]$syncGroups[$i][$j]
                $subject4 = [math]::Floor($item / 1000)
                $group2 = [math]::Floor($subject4 / 1000)
                $subject2 = $subject4 - ($group2 * 1000)
                $teacher = [math]::Floor($group2 / 100)
                $group = $group2 - ($teacher * 100)
                $classValue = $item - ($subject4 * 1000)
                $grade2 = [math]::Floor($classValue / 100)
                $class2 = $classValue - ($grade2 * 100)
                $lessonValue = Get-ArrayIntValue -Array $currentData -Indexes @($grade2, $class2, $Day, $Period)
                $subject3 = [math]::Floor($lessonValue / $split)
                $teacher2 = $lessonValue - ($subject3 * $split)

                if ($k -eq 1) {
                    if (-not ($subject2 -eq $subject3 -and $teacher -eq $teacher2)) {
                        $matched = $false
                        break
                    }

                    if ($Grade -eq $grade2 -and $ClassNumber -eq $class2 -and $SubjectIndex -eq $subject2 -and $teacher -eq $teacher2 -and $group -gt 0) {
                        $matched = $true
                    }
                }
                else {
                    if (-not ($subject2 -eq $subject3)) {
                        $matched = $false
                        break
                    }

                    if ($Grade -eq $grade2 -and $ClassNumber -eq $class2 -and $SubjectIndex -eq $subject2 -and $group -gt 0) {
                        $matched = $true
                    }
                }
            }

            if ($matched) {
                return ([string][char]($group + 64)) + '_'
            }
        }
    }

    return ''
}

function Get-ComciRoomLabel {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$Grade,
        [int]$ClassNumber,
        [int]$Day,
        [int]$Period
    )

    $useRoom = Get-Prop -Object $Data -Name $Prop.UseRoom
    if ($null -eq $useRoom -or [int]$useRoom -ne 1) {
        return ''
    }

    if (-not (Has-Prop -Object $Data -Name $Prop.RoomData)) {
        return ''
    }

    $roomData = Get-Prop -Object $Data -Name $Prop.RoomData
    $value = Get-ArrayValue -Array $roomData -Indexes @($Grade, $ClassNumber, $Day, $Period)
    if ($null -eq $value) {
        return ''
    }

    $text = [string]$value
    if ([string]::IsNullOrWhiteSpace($text) -or -not $text.Contains('_')) {
        return ''
    }

    $parts = $text.Split('_', 2)
    if ($parts.Count -lt 2) {
        return ''
    }

    if ([int]$parts[0] -gt 0) {
        return $parts[1]
    }

    return ''
}

function Convert-ComciSlot {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$Grade,
        [int]$ClassNumber,
        [int]$Day,
        [int]$Period
    )

    $currentData = Get-Prop -Object $Data -Name $Prop.CurrentData
    $baseData = Get-Prop -Object $Data -Name $Prop.BaseData
    $current = Get-ArrayIntValue -Array $currentData -Indexes @($Grade, $ClassNumber, $Day, $Period)
    $original = Get-ArrayIntValue -Array $baseData -Indexes @($Grade, $ClassNumber, $Day, $Period)
    if ($current -le 100) {
        return [PSCustomObject]@{
            Text    = ''
            Subject = ''
            Teacher = ''
            Room    = ''
            Changed = $false
        }
    }

    $splitValue = Get-Prop -Object $Data -Name $Prop.Split
    $split = if ($null -eq $splitValue) { 100 } else { [int]$splitValue }
    $subjects = Get-Prop -Object $Data -Name $Prop.Subjects
    $teachers = Get-Prop -Object $Data -Name $Prop.Teachers

    $teacherIndex = Get-ComciTeacherIndex -Value $current -Split $split
    $bucket = Get-ComciSubjectBucket -Value $current -Split $split
    $prefix = Get-ComciTimePrefix -Bucket $bucket -Split $split
    $subjectIndex = $bucket % $split
    if ([string]::IsNullOrWhiteSpace($prefix)) {
        $prefix = Get-ComciSyncGroupCode -Data $Data -Grade $Grade -ClassNumber $ClassNumber -SubjectIndex $subjectIndex -Day $Day -Period $Period
    }

    $subject = [string]$subjects[$subjectIndex]
    $teacher = ''
    if ($teacherIndex -gt 0 -and $teacherIndex -lt $teachers.Count) {
        $teacherText = [string]$teachers[$teacherIndex]
        $teacher = $teacherText.Substring(0, [Math]::Min(2, $teacherText.Length))
    }

    $room = Get-ComciRoomLabel -Data $Data -Grade $Grade -ClassNumber $ClassNumber -Day $Day -Period $Period
    $parts = @()
    $parts += ($prefix + $subject)
    if (-not [string]::IsNullOrWhiteSpace($teacher)) {
        $parts += $teacher
    }
    if (-not [string]::IsNullOrWhiteSpace($room)) {
        $parts += "[{0}]" -f $room
    }

    return [PSCustomObject]@{
        Text    = ($parts -join ' ')
        Subject = $subject
        Teacher = $teacher
        Room    = $room
        Changed = ($original -ne $current)
    }
}

function Get-ComciClassCount {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$Grade
    )

    $classCounts = Get-Prop -Object $Data -Name $Prop.ClassCounts
    $virtualClassCounts = Get-Prop -Object $Data -Name $Prop.VirtualClassCounts
    return ([int]$classCounts[$Grade]) - ([int]$virtualClassCounts[$Grade])
}

function Convert-ComciClassTimetable {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$Grade,
        [int]$ClassNumber
    )

    $periodTimes = Get-Prop -Object $Data -Name $Prop.PeriodTimes
    $dayNames = @('Mon', 'Tue', 'Wed', 'Thu', 'Fri')
    $rows = @()

    for ($period = 1; $period -le 8; $period++) {
        $row = [ordered]@{
            Period = [string]$periodTimes[$period - 1]
        }

        for ($day = 1; $day -le 5; $day++) {
            $slot = Convert-ComciSlot -Data $Data -Grade $Grade -ClassNumber $ClassNumber -Day $day -Period $period
            $text = $slot.Text
            if ($slot.Changed -and -not [string]::IsNullOrWhiteSpace($text)) {
                $text = '* ' + $text
            }

            $row[$dayNames[$day - 1]] = $text
        }

        $rows += [PSCustomObject]$row
    }

    return $rows
}

function Get-ResolvedWeekData {
    param(
        [Parameter(Mandatory = $true)]
        [int]$SchoolCode,
        [int]$RequestedWeek
    )

    if ($RequestedWeek -gt 0) {
        return Get-ComciTimetableData -Code $SchoolCode -Range $RequestedWeek
    }

    $initial = Get-ComciTimetableData -Code $SchoolCode -Range 1
    $todayWeekValue = Get-Prop -Object $initial -Name $Prop.TodayWeek
    $todayWeek = if ($null -eq $todayWeekValue) { 1 } else { [int]$todayWeekValue }
    if ($todayWeek -gt 1) {
        return Get-ComciTimetableData -Code $SchoolCode -Range $todayWeek
    }

    return $initial
}

function Get-WeekLabel {
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        [int]$WeekNumber
    )

    $weekRanges = Get-Prop -Object $Data -Name $Prop.WeekRanges
    foreach ($range in $weekRanges) {
        if ([int]$range[0] -eq $WeekNumber) {
            return [string]$range[1]
        }
    }

    return ''
}

switch ($Command) {
    'search' {
        if ([string]::IsNullOrWhiteSpace($Query)) {
            $Query = $DefaultSchoolName
        }

        $results = @(Search-ComciSchool -Keyword $Query)
        if ($Json) {
            $results | ConvertTo-Json -Depth 10
            break
        }

        if ($results.Count -eq 0) {
            Write-Output ("No schools found for '{0}'." -f $Query)
            break
        }

        $results | Format-Table -AutoSize
        break
    }

    'timetable' {
        $schoolInfo = Resolve-ComciSchool -Name $School -Code $SchoolCode
        $data = Get-ResolvedWeekData -SchoolCode $schoolInfo.SchoolCode -RequestedWeek $Week

        $classCount = Get-ComciClassCount -Data $data -Grade $Grade
        if ($classCount -lt 1) {
            throw ("Grade {0} is not available for this school." -f $Grade)
        }

        if ($Class -lt 1 -or $Class -gt $classCount) {
            throw ("Class must be between 1 and {0} for grade {1}." -f $classCount, $Grade)
        }

        $timetable = Convert-ComciClassTimetable -Data $data -Grade $Grade -ClassNumber $Class
        $apiSchoolName = [string](Get-Prop -Object $data -Name $Prop.SchoolName)
        $apiRegionName = [string](Get-Prop -Object $data -Name $Prop.RegionName)
        $updatedAt = [string](Get-Prop -Object $data -Name $Prop.UpdatedAt)
        $schoolName = if ([string]::IsNullOrWhiteSpace($schoolInfo.SchoolName)) { $apiSchoolName } else { $schoolInfo.SchoolName }
        $regionName = if ([string]::IsNullOrWhiteSpace($schoolInfo.Region)) { $apiRegionName } else { $schoolInfo.Region }
        $todayWeekValue = Get-Prop -Object $data -Name $Prop.TodayWeek
        $selectedWeek = if ($Week -gt 0) { $Week } elseif ($null -eq $todayWeekValue) { 1 } else { [int]$todayWeekValue }
        $weekLabel = Get-WeekLabel -Data $data -WeekNumber $selectedWeek

        if ($Json) {
            [PSCustomObject]@{
                SchoolName = $schoolName
                Region     = $regionName
                SchoolCode = $schoolInfo.SchoolCode
                UpdatedAt  = $updatedAt
                Week       = $selectedWeek
                WeekLabel  = $weekLabel
                Grade      = $Grade
                Class      = $Class
                Timetable  = $timetable
            } | ConvertTo-Json -Depth 20
            break
        }

        Write-Output ('School : {0} ({1}) [{2}]' -f $schoolName, $regionName, $schoolInfo.SchoolCode)
        if (-not [string]::IsNullOrWhiteSpace($weekLabel)) {
            Write-Output ('Week   : {0}' -f $weekLabel)
        }
        Write-Output ('Class  : {0}-{1}' -f $Grade, $Class)
        Write-Output ('Update : {0}' -f $updatedAt)
        Write-Output ''
        $timetable | Format-Table -Wrap -AutoSize
        Write-Output ''
        Write-Output '* changed period'
        break
    }
}
