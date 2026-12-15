[CmdletBinding()]
param()

$root = Split-Path -Parent $PSScriptRoot
$sourceExtensions = @('.pas','.dpr')
$designExtensions = @('.sql','.ini','.dof','.dfm')
$files = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\_previous-scaffold\\' }

$source = @($files | Where-Object { $sourceExtensions -contains $_.Extension -and $_.Extension -ne '.dfm' })
$design = @($files | Where-Object { $designExtensions -contains $_.Extension })

function Measure-Set($items) {
    $physical = 0
    $meaningful = 0
    $blockComment = $false
    foreach ($item in $items) {
        foreach ($line in [IO.File]::ReadAllLines($item.FullName)) {
            $physical++
            $trim = $line.Trim()
            if ($trim -eq '') { continue }
            if ($trim.StartsWith('/*')) { $blockComment = $true }
            if (-not $blockComment -and -not $trim.StartsWith('//') -and -not $trim.StartsWith('{')) {
                $meaningful++
            }
            if ($trim.EndsWith('*/') -or $trim.EndsWith('}')) { $blockComment = $false }
        }
    }
    [PSCustomObject]@{Physical=$physical; Meaningful=$meaningful}
}

$sourceMeasure = Measure-Set $source
$designMeasure = Measure-Set $design
Write-Output ("app_and_test_source_physical={0}" -f $sourceMeasure.Physical)
Write-Output ("app_and_test_source_meaningful={0}" -f $sourceMeasure.Meaningful)
Write-Output ("design_markup_physical={0}" -f $designMeasure.Physical)
Write-Output ("design_markup_meaningful={0}" -f $designMeasure.Meaningful)
Write-Output ("measured_at_utc={0}" -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))
