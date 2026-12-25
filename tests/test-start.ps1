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
        $settingsProbe = Read-Xaml Settings
        Apply-Language $settingsProbe
        $tabsProbe = $settingsProbe.FindName('SettingsTabs')
        if (!$tabsProbe -or $tabsProbe.Items.Count -ne 4 -or !$settingsProbe.FindName('Language')) { throw 'Settings tabs/language missing' }
        foreach ($name in 'Language','Appearance','Provider') {
            $comboProbe=$settingsProbe.FindName($name)
            if (!$comboProbe.Style -or !$comboProbe.TryFindResource('SettingCombo')) { throw "Settings combo style missing: $name" }
        }
        $script:languagePreference='en'
        $script:language='en'
        Apply-Language $settingsProbe
        Update-SettingsValues $settingsProbe
        if (($tabsProbe.Items | ForEach-Object Header) -join ',' -ne 'General,Display,Tasks,Balance') { throw 'English tabs translation failed' }
        if ($settingsProbe.Title -ne 'Float Settings') { throw 'English settings title did not translate' }
        if ($settingsProbe.FindName('SettingsTitle').Text -ne 'Float Settings') { throw 'English settings heading did not translate' }
        if ($settingsProbe.FindName('Language').SelectedItem.key -ne 'en') { throw 'English effective language was not selected' }
        if ($settingsProbe.FindName('Pin').Content -ne 'Keep on top' -or $settingsProbe.FindName('Auto').Content -ne 'Refresh balance automatically') { throw 'English settings toggle labels did not translate' }
        if ($settingsProbe.FindName('ScaleLabel').Text -ne 'Widget size') { throw 'Unselected display tab did not translate' }
        if ($settingsProbe.FindName('IntervalValue').Text -ne '20 sec') { throw 'English settings values did not translate' }
        if ($settingsProbe.FindName('Language').SelectedItem.label -ne 'English') { throw 'Language selector label missing' }
        $script:languagePreference='system'
        $script:language='zh'
        Apply-Language $settingsProbe
        Update-SettingsValues $settingsProbe
        if (($tabsProbe.Items | ForEach-Object Header) -join ',' -ne '常规,显示,任务队列,余额') { throw ('Chinese tabs translation failed: ' + (($tabsProbe.Items | ForEach-Object Header) -join ',')) }
        if ($settingsProbe.Title -ne '浮窗设置') { throw 'Chinese settings title did not translate' }
        if ($settingsProbe.FindName('SettingsTitle').Text -ne '浮窗设置') { throw 'Chinese settings heading did not translate' }
        if ($settingsProbe.FindName('Language').SelectedItem.key -ne 'zh' -or $script:languagePreference -ne 'system') { throw 'Effective Chinese language should be selected without changing the system preference' }
        if ($settingsProbe.FindName('Pin').Content -ne '窗口置顶' -or $settingsProbe.FindName('Auto').Content -ne '自动刷新余额') { throw 'Chinese settings toggle labels did not translate' }
        if ($settingsProbe.FindName('ScaleLabel').Text -ne '浮窗大小') { throw 'Unselected display tab did not restore Chinese' }
        if ($settingsProbe.FindName('IntervalValue').Text -ne '20 秒') { throw 'Chinese settings values did not restore' }
        $script:language='en'
        Apply-Language $settingsProbe
        Apply-Language $window
        Apply-Language $ActivityPopup
        if ($settingsProbe.FindName('IntervalLabel').Text -ne 'Refresh interval') { throw 'Repeated English translation drifted' }
        if (!$Refresh.ToolTip.StartsWith('Refresh balance')) { throw "Widget tooltip did not translate: $($Refresh.ToolTip)" }
        if ($script:language -eq 'en' -and (T '余额更新于 12:34:56') -ne 'Balance updated at 12:34:56') { throw 'Dynamic balance status did not translate' }
        $script:language='zh'
        Apply-Language $settingsProbe
        Apply-Language $window
        Apply-Language $ActivityPopup
        if ($settingsProbe.FindName('IntervalLabel').Text -ne '刷新间隔') { throw 'Repeated Chinese translation drifted' }
        if (!$Refresh.ToolTip.StartsWith('刷新余额')) { throw "Widget tooltip did not restore Chinese: $($Refresh.ToolTip)" }
        [void](Set-AppTheme 'codex-dark' $settingsProbe)
        $darkText=[Windows.Media.SolidColorBrush]$app.Resources['ThemeText']
        if ($darkText.Color.ToString() -ne '#FFF0F1F2') { throw "Dark theme text resource mismatch: $($darkText.Color)" }
        if ($settingsProbe.FindName('ManualRateField').Background.Color.ToString() -ne '#FF303233') { throw 'Dark theme manual rate field did not update' }
        if ($tabsProbe.Items[1].Foreground.Color.ToString() -ne '#FFF0F1F2') { throw 'Inactive tab text did not update in dark theme' }
        if ($settingsProbe.FindName('ScaleLabel').Foreground.Color.ToString() -ne '#FFA8ADB1') { throw "Dark theme settings label contrast failed: $($settingsProbe.FindName('ScaleLabel').Foreground.Color)" }
        if (([Windows.Media.SolidColorBrush]$app.Resources['ThemeTabSelectedText']).Color.ToString() -ne '#FF171819') { throw 'Dark theme selected tab text contrast failed' }
        [void](Set-AppTheme 'codex-light' $settingsProbe)
        if (([Windows.Media.SolidColorBrush]$app.Resources['ThemeText']).Color.ToString() -ne '#FF252A2F') { throw 'Light theme did not restore text color' }
        if ($tabsProbe.Items[1].Foreground.Color.ToString() -ne '#FF252A2F') { throw 'Inactive tab text did not restore in light theme' }
        if ($settingsProbe.FindName('ScaleLabel').Foreground.Color.ToString() -ne '#FF656C73') { throw 'Light theme settings label contrast failed' }
        if (!$StartInTray) {
            $settingsProbe.Owner = $window
            $settingsProbe.Show()
            $tabsProbe.SelectedIndex = 1
            $settingsProbe.FindName('ScaleSlider').Value = 90
            $settingsProbe.FindName('Fade').Value = 15
            $settingsProbe.FindName('DigitsSlider').Value = 4
            $settingsProbe.FindName('Pin').IsChecked = $true
            $settingsProbe.FindName('ScaleValue').Text = '90%'
            $settingsProbe.FindName('Percent').Text = '15%'
            $settingsProbe.FindName('DigitsValue').Text = '4 位'
            $settingsProbe.UpdateLayout()
            $settingsProbe.Measure([Windows.Size]::new($settingsProbe.Width,$settingsProbe.Height))
            $settingsProbe.Arrange([Windows.Rect]::new(0,0,$settingsProbe.Width,$settingsProbe.Height))
            $settingsProbe.UpdateLayout()
            $preview=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$settingsProbe.ActualWidth,[int]$settingsProbe.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
            $preview.Render($settingsProbe)
            $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
            $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($preview))
            $stream=[IO.File]::Create((Join-Path $root 'settings-preview.png'))
            try { $encoder.Save($stream) } finally { $stream.Dispose() }
            $settingsProbe.Close()
        }
        $taskTip=New-TaskTooltip ([pscustomobject]@{record=[pscustomobject]@{cost=.02;unit='USD';title='fixture';channel='sample';requests=1;models=@([pscustomobject]@{model='m';multiplier=.5;source='local';input=100;cached=0;output=20;written=0})}}) 0
        if (($taskTip.Children | ForEach-Object Text) -join "`n" -notmatch '倍率 ×0.5') { throw 'Task tooltip is missing the multiplier' }
        Show-MeterEvent ([pscustomobject]@{kind='settled';record=[pscustomobject]@{provider='mock';cost=.01;unit='USD';models=@([pscustomobject]@{model='m';multiplier=.178;source='auto'})}})
        if ($Rate.Text -ne '×0.18') { throw "Settled provider multiplier was not refreshed: $($Rate.Text)" }
        if ($script:rateDigits -ne 2 -or (Format-Multiplier 0.5) -ne '0.50') { throw 'Default multiplier precision failed' }
        $script:rateDigits = 4
        if ((Format-Multiplier 0.123456) -ne '0.1235') { throw 'Custom multiplier precision failed' }
        $script:rateDigits = 2
        if (!$settingsProbe.FindName('RateDigitsSlider') -or $settingsProbe.FindName('RateDigitsLabel').Text -ne '倍率小数位数') { throw 'Multiplier precision setting missing' }
        $stale=[pscustomobject]@{key='stale';ended=$true;stale=$true;release=[DateTime]::UtcNow.AddSeconds(-1)}
        [void]$script:feeQueue.Add($stale)
        Step-FeeQueue
        if ($script:feeQueue.Contains($stale)) { throw 'Stale task was retained after expiration' }
        if ($window.IsVisible -eq [bool]$StartInTray) { throw 'Tray state failed' }
        if (!$StartInTray) {
            Set-ActivityBubble '正在统计'
            if (!$ActivityPopup.IsVisible -or $ActivityPopup.Owner -ne $window -or $ActivityPopup.Topmost -ne $window.Topmost) { throw 'Activity cloud is not owned by the widget' }
            $cloudTopLeft=$ActivityPopup.PointToScreen([Windows.Point]::new(0,0))
            $cloudBottomRight=$ActivityPopup.PointToScreen([Windows.Point]::new($ActivityPopup.ActualWidth,$ActivityPopup.ActualHeight))
            $cardTopLeft=$Card.PointToScreen([Windows.Point]::new(0,0))
            $cardBottomRight=$Card.PointToScreen([Windows.Point]::new($Card.ActualWidth,$Card.ActualHeight))
            if ($cloudBottomRight.Y -gt $cardTopLeft.Y -and $cloudTopLeft.Y -lt $cardBottomRight.Y) { throw 'Activity cloud overlaps the widget card' }
            Set-ActivityBubble $null
        }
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
'console.log(JSON.stringify({ok:true,result:process.argv[2]==="list"?[{id:"mock",app:"fixture",current:false,enabled:true,name:"样例",rate:{value:0.178,source:"auto",model:"m"}}]:{data:[{remaining:12.34,unit:"USD"}],interval:20}}))' |Set-Content "$fixture\query.cjs" -Encoding UTF8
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
