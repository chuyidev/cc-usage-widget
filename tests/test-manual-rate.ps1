$ErrorActionPreference = 'Stop'
$code = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../src/widget/Window.ps1'))
$start = $code.IndexOf('function Read-ManualRates {')
$end = $code.IndexOf('function Show-Settings {', $start)
function T([string]$text) { return $text }
Invoke-Expression $code.Substring($start, $end-$start)
$root = Join-Path ([IO.Path]::GetTempPath()) ('cc-rate-ui-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
$script:provider = [pscustomobject]@{id='demo'}
$manualRate = [pscustomobject]@{Tag=$null;Text=''}
$manualRateHint = [pscustomobject]@{Text=''}
function Set-Channel { $script:updated = $true }
try {
    [IO.File]::WriteAllText((Join-Path $root 'cost-rates.json'), '{"demo":{"model":0.8},"other":{"*":2}}')
    Update-ManualRateField
    $manualRate.Text = '0.5'
    Save-ManualRateField
    $map = Read-ManualRates
    if ($map.demo['*'] -ne 0.5 -or $map.demo.model -ne 0.8 -or $map.other['*'] -ne 2 -or !$script:updated) { throw 'save/preserve failed' }
    foreach ($bad in @('NaN','Infinity','0','-1','1001','abc')) {
        $manualRate.Text = $bad
        Save-ManualRateField
        if ((Read-ManualRates).demo['*'] -ne 0.5) { throw 'invalid value saved' }
    }
    $manualRate.Text = ''
    Save-ManualRateField
    if ((Read-ManualRates).demo.ContainsKey('*')) { throw 'clear failed' }
    $manualRate.Text = '0.7'
    $script:provider = [pscustomobject]@{id='other'}
    Save-ManualRateField
    if ((Read-ManualRates).other['*'] -ne 2) { throw 'cross-group write' }
    Update-ManualRateField
    if ($manualRate.Text -ne '2') { throw 'reload failed' }
    'PASS manual rate save, clear, validation, preservation and group isolation'
} finally { Remove-Item -LiteralPath $root -Recurse -Force }
