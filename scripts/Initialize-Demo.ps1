[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$DatabasePath,
    [string]$Isql = 'isql'
)

$root = Split-Path -Parent $PSScriptRoot
$dbFull = [IO.Path]::GetFullPath($DatabasePath)
if (Test-Path -LiteralPath $dbFull) {
    throw "Refusing to overwrite existing database: $dbFull"
}
if ($dbFull.StartsWith('\\')) {
    throw 'Network database paths are refused'
}
if ([IO.Path]::GetPathRoot($dbFull) -eq '') {
    throw 'Absolute database path required'
}

$drive = Split-Path -Qualifier $dbFull
if ($drive -and (Get-PSDrive -Name $drive.TrimEnd(':') -ErrorAction SilentlyContinue).DisplayRoot) {
    throw 'Mapped or network drives are refused'
}

$create = Join-Path ([IO.Path]::GetTempPath()) ("northstar-create-{0}.sql" -f [Guid]::NewGuid())
$text = "CREATE DATABASE '$dbFull' USER 'SYSDBA' PAGE_SIZE 8192 DEFAULT CHARACTER SET WIN1252;`nQUIT;`n"
[IO.File]::WriteAllText($create, $text)
try {
    & $Isql -q -b -user SYSDBA -i $create
    if ($LASTEXITCODE -ne 0) { throw "isql create failed with exit code $LASTEXITCODE" }
}
finally {
    Remove-Item -LiteralPath $create -ErrorAction SilentlyContinue
}

foreach ($sql in Get-ChildItem -LiteralPath (Join-Path $root 'database') -Filter '0*.sql' | Sort-Object Name) {
    & $Isql -q -b -user SYSDBA -i $sql.FullName $dbFull
    if ($LASTEXITCODE -ne 0) { throw "isql failed for $($sql.Name) with exit code $LASTEXITCODE" }
}
