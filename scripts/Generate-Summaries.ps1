[CmdletBinding()]
param()

$root = Split-Path -Parent $PSScriptRoot
$docs = Join-Path $root 'docs'
$sourceExtensions = @('.pas','.dpr')
$designExtensions = @('.sql','.ini','.dof','.dfm')

$sourceFiles = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\_previous-scaffold\\' -and $sourceExtensions -contains $_.Extension } |
    ForEach-Object {
        $lines = [IO.File]::ReadAllLines($_.FullName)
        [PSCustomObject]@{
            Name = $_.FullName.Substring($root.Length + 1).Replace('\','/')
            Physical = $lines.Count
        }
    } | Sort-Object Physical -Descending

$designFiles = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\_previous-scaffold\\' -and $designExtensions -contains $_.Extension } |
    ForEach-Object {
        [PSCustomObject]@{
            Name = $_.FullName.Substring($root.Length + 1).Replace('\','/')
            Physical = ([IO.File]::ReadAllLines($_.FullName)).Count
        }
    } | Sort-Object Physical -Descending

$sourcePhysical = ($sourceFiles | Measure-Object -Property Physical -Sum).Sum
$designPhysical = ($designFiles | Measure-Object -Property Physical -Sum).Sum
$measured = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') + ' UTC'
$sourceRows = ($sourceFiles | Select-Object -First 12 | ForEach-Object {
    "<tr><td>$($_.Name)</td><td>$($_.Physical)</td></tr>"
}) -join "`n"
$designRows = ($designFiles | Select-Object -First 12 | ForEach-Object {
    "<tr><td>$($_.Name)</td><td>$($_.Physical)</td></tr>"
}) -join "`n"

$css = @"
body { margin:0; background:#e9e9e9; font-family:Arial,sans-serif; color:#222; }
.header { background:#6c5ce7; color:white; padding:24px; }
.header h1 { max-width:1000px; margin:0 auto; }
.main { max-width:1000px; margin:20px auto 40px; }
.card { background:white; border-radius:6px; padding:18px; margin:12px 0; }
.stats { display:flex; gap:12px; flex-wrap:wrap; }
.stat { background:#f6f6f6; border-left:4px solid #6c5ce7; padding:12px; min-width:180px; }
table { border-collapse:collapse; width:100%; }
th,td { border:1px solid #ddd; padding:8px; text-align:left; }
th { background:#f1f1f1; }
"@

$project = @"
<!doctype html>
<html><head><meta charset="utf-8"><title>Northstar Project Summary</title>
<style>$css</style></head><body>
<div class="header"><h1>Northstar Property Insurance - Project Summary</h1></div>
<div class="main">
<div class="card"><h2>At a glance</h2><div class="stats">
<div class="stat"><strong>Source physical lines</strong><br>$sourcePhysical</div>
<div class="stat"><strong>Design/SQL physical lines</strong><br>$designPhysical</div>
<div class="stat"><strong>Seed users</strong><br>11</div>
<div class="stat"><strong>Seed policies</strong><br>175</div>
</div><p>Measured by <code>scripts\Generate-Summaries.ps1</code> on $measured.
Source includes .pas and .dpr; the previous-scaffold archive is excluded.
Seed cards show executed Firebird 3.0.11 results, not targets.</p></div>
<div class="card"><h2>Technology stack</h2><table><tr><th>Layer</th><th>Technology</th><th>Notes</th></tr>
<tr><td>Desktop</td><td>Delphi 7 / VCL</td><td>Historical target; not locally installed</td></tr>
<tr><td>Data access</td><td>IBX / TIBDatabase</td><td>Direct two-tier database access</td></tr>
<tr><td>Database</td><td>Firebird 1.5.6 target</td><td>Firebird 3.0.11 compatibility execution only</td></tr>
<tr><td>Rules</td><td>Pascal units + stored procedures</td><td>Portable rules plus database trusted boundary</td></tr></table></div>
<div class="card"><h2>Source size and largest files</h2><table><tr><th>Application/test source file</th><th>Physical lines</th></tr>$sourceRows</table>
<h3>Design and markup files</h3><table><tr><th>Design/SQL/markup file</th><th>Physical lines</th></tr>$designRows</table></div>
<div class="card"><h2>Architecture</h2><p>VCL form -> TNsDatabase/IBX -> Firebird procedure -> constrained table/audit transaction</p>
<table><tr><th>Area</th><th>Responsibility</th></tr>
<tr><td>Customer/property/policy</td><td>Search, quote, bind, referral, endorsement, renewal, cancellation</td></tr>
<tr><td>Claims</td><td>FNOL, reserves, payments, status, fraud, recovery</td></tr>
<tr><td>Billing/reinsurance</td><td>Invoices, payments, refunds, commissions, treaties, cessions</td></tr>
<tr><td>Operations</td><td>Dashboard, reports, documents, tasks, audit, batch logs</td></tr></table></div>
<div class="card"><h2>Implemented surface and limitations</h2><p>Schema, procedures, seed, pure logic tests, VCL shell, IBX boundary,
batch entry point, configuration, scripts and documentation are present. Delphi 7,
IBX, VCL, Firebird 1.5, UI automation and Windows launch remain unverified.</p></div>
<div class="card"><h2>Verification status</h2><ul>
<li>Free Pascal 3.2.2 tests: <strong>157 checks passed</strong></li>
<li>Firebird 3.0.11 SQL apply: <strong>passed</strong></li>
<li>Isolated seed and restart/check: <strong>passed</strong></li>
<li>Delphi 7 / VCL / IBX: <strong>Not run</strong></li>
<li>Firebird 1.5.6: <strong>Not run</strong></li></ul></div>
</div></body></html>
"@
[IO.File]::WriteAllText((Join-Path $docs 'project-summary.html'), $project, [Text.UTF8Encoding]::new($false))

$tokenCss = $css.Replace('#6c5ce7','#2c7be5')
$token = @"
<!doctype html>
<html><head><meta charset="utf-8"><title>Northstar Token and Time Summary</title>
<style>$tokenCss</style></head><body>
<div class="header"><h1>Northstar Token and Time Summary</h1></div>
<div class="main">
<div class="card"><h2>Summary cards</h2><div class="stats">
<div class="stat"><strong>Transcript</strong><br>Not available</div>
<div class="stat"><strong>Token usage</strong><br>Not available</div>
<div class="stat"><strong>Wall-clock</strong><br>Not available</div>
</div><p>No Claude transcript directory or session JSONL was available to this run.
This page makes no usage or cost estimate. Measurement page generated on $measured.</p></div>
<div class="card"><h2>Tokens by type</h2><p>Not available - no transcript.</p></div>
<div class="card"><h2>By model</h2><p>Not available - no transcript.</p></div>
<div class="card"><h2>By phase</h2><p>The project phases were implementation, compatibility testing,
seed verification, documentation and summary generation; no tool-recorded token
counts were available.</p></div>
<div class="card"><h2>Timeline</h2><p>No transcript timestamps were available. UTC/local wall-clock
timeline is therefore <strong>not available</strong>, rather than estimated.</p></div>
<div class="card"><h2>What this does not show</h2><p>This page does not show hidden model
reasoning, request durations, cache details, cost, or an exact session timeline.</p></div>
<div class="card"><h2>How these numbers were produced</h2><p>No numbers were produced
from usage telemetry. Recorded source counts come from <code>scripts\Generate-Summaries.ps1</code>;
verification counts come from the executed test and seed commands documented in STATUS.md.</p></div>
</div></body></html>
"@
[IO.File]::WriteAllText((Join-Path $docs 'token-usage-and-time.html'), $token, [Text.UTF8Encoding]::new($false))
