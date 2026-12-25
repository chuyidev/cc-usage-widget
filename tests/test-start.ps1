$ErrorActionPreference='Stop'
$src=(Resolve-Path "$PSScriptRoot\..\src\widget").Path
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('cc-widget-startup-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
Copy-Item -Path "$src\*.xaml","$src\*.ico","$src\Groups.ps1","$src\启动.vbs" -Destination $fixture -Force
$script=[IO.File]::ReadAllText("$src\Window.ps1")
$probe={
    if (!$script:job -and $script:provider -and !$script:taskRefreshAt) {
        if ($Balance.Text -ne '12.34' -or $Currency.Text -ne 'USD' -or $script:interval -ne 20) { throw 'Query state failed' }
        if ($Channel.Text -ne '样例' -or !$window.Topmost -or $Card.ContextMenu.Items.Count -ne 4) { throw 'Widget state failed' }
        if ($window.IsVisible -eq [bool]$StartInTray) { throw 'Tray state failed' }
        if (!$script:refreshTest) {
            $script:auto=$false
            Show-MeterEvent ([pscustomobject]@{taskEnded=$true})
            if (!$script:taskRefreshAt) { throw 'No refresh scheduled' }
            $script:taskRefreshAt = (Get-Date).AddSeconds(-1)
            $script:refreshTest=$true
            return
        }
        if ($script:taskRefreshAt) { throw 'Refresh was never consumed' }
        "ok visible=$($window.IsVisible) balance=$($Balance.Text) interval=$script:interval" | Set-Content (Join-Path $root 'result.txt')
        $script:quitting=$true
        $app.Shutdown()
    }
}
$script=$script.Replace('Local\CCUsageWidget.','Local\CCUsageWidget.Fixture.').Replace('    Update-Status',("    Update-Status"+[Environment]::NewLine+$probe.ToString()))
$script=$script.Replace('$script:interval = if ($minutes -gt 0) { $minutes } else { 30 }','$script:interval = if ($minutes -gt 0) { $script:interval } else { 30 }')
$script | Set-Content "$fixture\Window.ps1" -Encoding UTF8
'{"id":"mock","app":"fixture","pin":true,"left":80,"top":80,"auto":true,"fade":30,"refreshInterval":20}' | Set-Content "$fixture\preferences.json" -Encoding UTF8
'console.log(JSON.stringify({ok:true,result:process.argv[2]==="list"?[{id:"mock",app:"fixture",current:false,enabled:true,name:"样例"}]:{data:[{remaining:12.34,unit:"USD"}],interval:20}}))' |Set-Content "$fixture\query.cjs" -Encoding UTF8
'process.stdin.resume(); process.stdin.on("end",()=>process.exit(0));' | Set-Content "$fixture\task-cost.cjs" -Encoding UTF8
foreach ($flag in @('--tray','')) {
    'pending' | Set-Content "$fixture\result.txt"
    $p=Start-Process -FilePath 'wscript.exe' -ArgumentList ('"'+$fixture+'\启动.vbs" '+$flag) -WindowStyle Hidden -PassThru
    if (!$p.WaitForExit(5000)) { throw 'launcher did not finish' }
    for ($n=0;$n -lt 40 -and (Get-Content "$fixture\result.txt") -eq 'pending'; $n++){Start-Sleep -Milliseconds 250}
    $result=Get-Content "$fixture\result.txt"
    if ($result -notmatch 'ok visible=' -or ($flag -eq '--tray') -ne ($result -match 'visible=False')) { throw "Unexpected state for $flag ($result)" }
    $result
    Start-Sleep -Milliseconds 450
}
