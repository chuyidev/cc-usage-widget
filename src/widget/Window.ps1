param([switch]$StartInTray)

$ErrorActionPreference = 'Stop'
$showSettingsOnStart = $args -contains '--settings'
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$root = $PSScriptRoot
$activationName = 'Local\CCUsageWidget.' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$first = $false
$activation = [Threading.EventWaitHandle]::new($false, 'AutoReset', $activationName, [ref]$first)
if (!$first) {
    if (!$StartInTray) { [void]$activation.Set() }
    $activation.Dispose()
    return
}
$node = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
if (!$node) {
    $node = Get-AppxPackage -Name 'OpenAI.CodexPrimaryRuntime*' | Sort-Object Version -Descending |
        ForEach-Object { Join-Path $_.InstallLocation 'dependencies\node\bin\node.exe' } |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (!$node) { [Windows.MessageBox]::Show('需要 Node.js 22.13 或以上版本。'); exit }
$prefsFile = Join-Path $root 'preferences.json'
$historyFile = Join-Path $env:USERPROFILE '.cc-switch\cc-usage-task-history.json'
try { $prefs = Get-Content $prefsFile -Raw -Encoding UTF8 | ConvertFrom-Json }
catch { $prefs = [pscustomobject]@{} }
$script:language = if ($prefs.language -in @('en','zh','system')) { [string]$prefs.language } else { 'system' }
$script:languagePreference = $script:language
if ($script:language -eq 'system') { $script:language = if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'zh') { 'zh' } else { 'en' } }
$script:strings = @{
    '浮窗设置'='Float Settings'
    '任务费用'='Task Costs'
    '任务费用历史'='Task Cost History'
    '外观'='Appearance'
    '浮窗组别'='Provider'
    '组别手动倍率'='Manual group multiplier'
    '留空使用自动倍率 输入后离开输入框即保存'='Leave empty for automatic. Changes save when focus leaves the field.'
    '已保存 对该组所有模型生效 新任务使用此倍率'='Saved for this provider. Applies to new tasks.'
    '已恢复模型配置或自动倍率 新任务生效'='Automatic or model rates restored for new tasks.'
    '显示'='Display'
    '浮窗大小'='Widget size'
    '背景透明度'='Background opacity'
    '费用小数位数'='Cost decimal places'
    '倍率小数位数'='Multiplier decimal places'
    '最多显示任务数'='Visible tasks'
    '已结束任务停留时长'='Finished task hold time'
    '余额更新'='Balance'
    '自动刷新余额'='Refresh balance automatically'
    '刷新间隔'='Refresh interval'
    '窗口置顶'='Keep on top'
    '时间'='Time'
    '组别'='Provider'
    '任务'='Task'
    '模型'='Model'
    '倍率'='Rate'
    '请求'='Requests'
    '估算费用'='Estimated cost'
    '任务后余额'='Balance after'
    '清空历史'='Clear history'
    '确认清空'='Clear history'
    '取消'='Cancel'
    '清空后无法恢复'='This cannot be undone'
    '暂无任务费用'='No task costs'
    '任务结算后，费用会显示在这里'='Settled tasks will appear here'
    '新任务'='New task'
    '暂无用量'='No usage'
    '任务完成'='Task complete'
    '已中断'='Interrupted'
    '未记录任务内容'='No task text recorded'
    '正在统计'='Tracking'
    '统计中'='Tracking'
    '正在结算'='Settling'
    '结算中'='Settling'
    '倍率正在计算'='Calculating rate'
    '计算中'='Calculating'
    '余额与任务状态'='Balance and task status'
    '费用历史'='Cost history'
    '查看任务费用历史'='View task cost history'
    '刷新余额'='Refresh balance'
    '更多操作'='More actions'
    '选择浮窗组别'='Select provider'
    '显示浮窗'='Show widget'
    '收起到托盘'='Hide to tray'
    '退出'='Exit'
    '未缓存输入'='Input'
    '缓存命中'='Cached'
    '输出'='Output'
    '缓存写入'='Cache write'
    '按用量估算'='Usage estimate'
    '余额减少'='Balance decrease'
    '与估算一致'='Matches estimate'
    '与估算有差异'='Differs from estimate'
    '暂用组别倍率'='Provider rate'
    '渠道倍率'='Provider rate'
    '已保存倍率'='Saved rate'
    '旧版记录'='Legacy record'
    '缺少逐次请求明细，未重新计费'='Per-request details unavailable'
    '中断'='Aborted'
    '次请求'='requests'
    '秒'='sec'
    '条'='tasks'
    '位'='digits'
    '白天'='Light'
    '黑夜'='Dark'
    '未记录任务后余额'='No balance snapshot'
    '此记录未保存倍率'='No saved rate'
    '用量不完整'='Usage incomplete'
    '用量异常'='Invalid usage'
    '渠道已变更'='Provider changed'
    '缺少费率'='Missing rate'
    '任务中'='Task running'
    '进行中'='In progress'
    '排队中'='Queued'
    '任务已结束，正在更新余额和费用'='Task ended. Updating balance and cost.'
    '任务完成，正在结算用量并刷新余额'='Settling usage and refreshing balance.'
    '暂时无法读取历史'='Unable to read history'
    '保存失败 请确认程序目录可写'='Save failed. Check folder permissions.'
    '请输入大于 0 且不超过 1000 的数字 未保存'='Enter a number above 0 and up to 1000.'
    '历史保存失败'='Unable to save history'
    '任务监测未启动，点击查看历史'='Task monitor unavailable'
    '任务监测已停止，点击查看历史'='Task monitor stopped'
    '中文'='Chinese'
    '输入'='Input'
    '界面主题'='Appearance'
    '界面语言'='Language'
    '用量与倍率明细'='Usage and rate details'
    '当前'='Current'
    '费用'='Cost'
    '结束时间'='Finished'
    '任务已中断'='Task interrupted'
    '费率正在计算'='Calculating rate'
    '无效用量'='Invalid usage'
    '跟随系统'='Follow system'
    '暂估'='Provisional'
    '设置'='Settings'
    '常规'='General'
    '任务队列'='Tasks'
    '语言'='Language'
    '用量渠道'='Usage provider'
    '刷新余额间隔'='Balance refresh interval'
    '关闭'='Close'
    '可用余额'='Available balance'
    '移除此任务'='Remove this task'
    '移除已结束任务'='Remove finished task'
    '选择用量渠道'='Select provider'
    '点击切换同一应用的组别'='Click to switch providers for this app'
    '查看用量'='View usage'
    '选择用量渠道…'='Select a usage provider…'
    '该组在 CC Switch 实际使用时，可根据单次任务前后的余额变化估算'='A rate can be estimated from the balance change after this provider is used.'
    '自动估算'='Estimated automatically'
    'CC Switch 设置'='CC Switch setting'
    '最近'='Latest'
    '旧版'='Legacy'
    '清空失败，请重试'='Clear failed. Try again.'
    'Codex'='Codex'
    'Claude'='Claude'
    '浮窗'='Widget'
    '设置失败'='Settings could not be saved'
    '任务监测'='Task monitor'
    '单次任务倍率'='Task multiplier'
    '组倍率'='Provider multiplier'
    '费用详情'='Cost details'
    '余额刷新间隔'='Refresh interval'
    '单次任务'='Single task'
    '余额'='Balance'
    'CC 用量'='CC Usage'
    '余额更新于'='Balance updated at'
    '余额查询失败，点击重试'='Balance query failed. Click to retry.'
    '请在 CC Switch 中启用用量查询'='Enable usage queries in CC Switch.'
    '仅在选择当前使用且已启用查询的 Codex 渠道时记录任务费用'='Task costs require the current Codex provider with usage queries enabled.'
    '余额查询失败'='Balance query failed'
    '无法启动查询，请重试'='Could not start the query. Try again.'
    '正在查询余额'='Checking balance'
    '任务记录读取失败'='Unable to read task records'
    '历史倍率更新失败'='Unable to update historical multipliers'
    '启用'='Enabled'
    '未启用'='Not enabled'
    '待测'='Pending'
    '样本'='samples'
    '查看历史'='View history'
    '余额变化'='balance change'
    '更新中'='Refreshing'
    '未更新'='Not updated'
    '个任务等待显示'=' tasks waiting'
    '例如 0.5 表示 ×0.5，留空恢复自动倍率'='For example, 0.5 means x0.5. Leave empty for automatic.'
}
function T([string]$text) {
    if ($script:language -eq 'zh') { return $text }
    if ($script:strings.ContainsKey($text)) { return $script:strings[$text] }
    if ($text.StartsWith('余额更新于 ')) { return "$(T '余额更新于') $($text.Substring(6))" }
    return $text
}
function Get-LanguageDefault($element,[string]$property,[string]$current) {
    if (!$script:languageDefaults.ContainsKey($element)) { $script:languageDefaults[$element] = @{} }
    $defaults = $script:languageDefaults[$element]
    if (!$defaults.ContainsKey($property) -and $script:strings.ContainsKey($current)) { $defaults[$property] = $current }
    if ($defaults.ContainsKey($property)) { return [string]$defaults[$property] }
    return $current
}
function Apply-Language($sheet=$null) {
    if (!$sheet) { $sheet = $window }
    if ($sheet.FindName('Card')) { $sheet.Title = T 'CC 用量' }
    elseif ($sheet.FindName('SettingsTabs')) { $sheet.Title = T '浮窗设置' }
    elseif ($sheet.FindName('Rows')) { $sheet.Title = T '任务费用历史' }
    $targets = @($sheet)
    $tabs = $sheet.FindName('SettingsTabs')
    $selectedTab = if ($tabs) { $tabs.SelectedIndex } else { -1 }
    if ($tabs) {
        for ($i=0; $i -lt $tabs.Items.Count; $i++) {
            $tabs.SelectedIndex = $i
            $tabs.UpdateLayout()
            $targets += $tabs.Items[$i].Content
        }
        $tabs.SelectedIndex = $selectedTab
    }
    foreach ($target in $targets) {
      if (!$target) { continue }
      $stack = [Collections.Generic.Stack[Windows.DependencyObject]]::new()
      $stack.Push($target)
      while ($stack.Count) {
        $node = $stack.Pop()
        if ($node -is [Windows.Controls.TextBlock]) {
            $node.Text = T (Get-LanguageDefault $node 'Text' $node.Text)
        } elseif ($node -is [Windows.Controls.CheckBox]) {
            $node.Content = T (Get-LanguageDefault $node 'Content' ([string]$node.Content))
        } elseif ($node -is [Windows.Controls.Button] -and $node.Content -is [string]) {
            $node.Content = T (Get-LanguageDefault $node 'Content' $node.Content)
        }
        if ($node -is [Windows.FrameworkElement] -and $node.ToolTip -is [string]) {
            $node.ToolTip = T (Get-LanguageDefault $node 'ToolTip' $node.ToolTip)
        }
        $automationName = [Windows.Automation.AutomationProperties]::GetName($node)
        if ($automationName -and $script:strings.ContainsKey($automationName)) {
            $automationName = Get-LanguageDefault $node 'AutomationName' $automationName
            [Windows.Automation.AutomationProperties]::SetName($node,(T $automationName))
        }
        for ($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($node);$i++) { $stack.Push([Windows.Media.VisualTreeHelper]::GetChild($node,$i)) }
      }
    }
    if ($tabs) {
        $tabZh = @('常规','显示','任务队列','余额')
        $tabEn = @('General','Display','Tasks','Balance')
        for ($i=0; $i -lt $tabs.Items.Count; $i++) { $tabs.Items[$i].Header = if ($script:language -eq 'zh') { $tabZh[$i] } else { $tabEn[$i] } }
    }
    $languageControl = $sheet.FindName('Language')
    if ($languageControl) {
        $script:updatingLanguageSelection = $true
        try {
            $languageControl.ItemsSource = @([pscustomobject]@{key='system';label=(T '跟随系统')},[pscustomobject]@{key='zh';label=(T '中文')},[pscustomobject]@{key='en';label='English'})
            $languageControl.SelectedItem = $languageControl.Items | Where-Object key -eq $script:language | Select-Object -First 1
        } finally { $script:updatingLanguageSelection = $false }
    }
    foreach ($pair in @(@('界面语言','LanguageLabel'),@('界面主题','AppearanceLabel'),@('浮窗组别','ProviderLabel'),@('组别手动倍率','ManualRateLabel'),@('留空使用自动倍率 输入后离开输入框即保存','ManualRateHint'))) {
        $text = $sheet.FindName($pair[1])
        if ($text) { $text.Text = T $pair[0] }
    }
    $namedText = @{
      SettingsTitle='浮窗设置'; ScaleLabel='浮窗大小'; FadeLabel='背景透明度'; DigitsLabel='费用小数位数'; RateDigitsLabel='倍率小数位数'; LimitLabel='最多显示任务数'; HoldLabel='已结束任务停留时长'; IntervalLabel='刷新间隔'
    }
    foreach ($pair in $namedText.GetEnumerator()) { $control=$sheet.FindName($pair.Key); if ($control) { $control.Text=T $pair.Value } }
    $namedContent = @{ Pin='窗口置顶'; Auto='自动刷新余额' }
    foreach ($pair in $namedContent.GetEnumerator()) { $control=$sheet.FindName($pair.Key); if ($control) { $control.Content=T $pair.Value } }
    $manualRate = $sheet.FindName('ManualRate')
    if ($manualRate) { $manualRate.ToolTip = T '例如 0.5 表示 ×0.5，留空恢复自动倍率' }
    if ($sheet.FindName('Card') -and $script:lastQueryMessage) {
        Set-QueryState $script:lastQueryMessage $script:balanceStatusColor $script:lastQueryTip
    }
}

function Update-SettingsValues($sheet) {
    $sheet.FindName('HoldValue').Text = if ($script:language -eq 'zh') { "$script:holdSeconds 秒" } else { "$script:holdSeconds sec" }
    $sheet.FindName('LimitValue').Text = if ($script:language -eq 'zh') { "$script:rowLimit 条" } else { "$script:rowLimit tasks" }
    $sheet.FindName('IntervalValue').Text = if ($script:language -eq 'zh') { "$script:interval 秒" } else { "$script:interval sec" }
    $sheet.FindName('DigitsValue').Text = if ($script:language -eq 'zh') { "$script:digits 位" } else { "$script:digits digits" }
    $sheet.FindName('RateDigitsValue').Text = if ($script:language -eq 'zh') { "$script:rateDigits 位" } else { "$script:rateDigits digits" }
}

function Read-Xaml($name) {
    [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $root "$name.xaml")))
}

$app = [Windows.Application]::new()
$app.ShutdownMode = 'OnExplicitShutdown'
$app.Resources = Read-Xaml Theme
$script:languageDefaults = [Collections.Generic.Dictionary[object,hashtable]]::new()
$window = Read-Xaml Widget
$ActivityPopup = Read-Xaml Cloud
foreach ($name in 'WidgetLayout','Mark0','Mark1','Mark2','Mark3','Card','Shadow','Channel','GroupPicker','Rate','Balance','Currency','Status','Dot','Refresh','More','FeeStack','FeeClip') {
    Set-Variable -Name $name -Value $window.FindName($name)
}
foreach ($name in 'BubbleLabel','BubbleText','BubbleEllipsis','CloudShape','CloudDotLarge','CloudDotSmall') {
    Set-Variable -Name $name -Value $ActivityPopup.FindName($name)
}
Apply-Language $window
$window.Title = T 'CC 用量'
$window.Title = 'CC Usage'
$script:feeQueue = [Collections.ArrayList]::new()
$script:rowLimit = if ($prefs.rowLimit -in 1..6) { [int]$prefs.rowLimit } else { 3 }
$script:sliding = $null
$script:holdSeconds = if ($prefs.holdSeconds -in 1..120) { [int]$prefs.holdSeconds } else { 15 }
$script:ratePending = $false
$QueueBadge = $window.FindName('QueueBadge')
$QueueBadgeText = $window.FindName('QueueBadgeText')

function Update-FeeRing($ring) {
    $prop = [Windows.Shapes.Shape]::StrokeDashOffsetProperty
    $ring.BeginAnimation($prop,$null)
    $ring.StrokeDashArray = $null
    $palette = $script:palette
    $ring.Stroke = $palette.accent
    if (!$ring.Tag.release -or $ring.ActualWidth -le 0 -or $ring.ActualHeight -lt 26) { return }
    $stroke = $ring.StrokeThickness
    $length = (2*($ring.ActualWidth+$ring.ActualHeight-2*$stroke-52)+26*[Math]::PI)/$stroke
    $ring.StrokeDashArray = [Windows.Media.DoubleCollection]::new([double[]]@($length,($length+2)))
    $remaining = [Math]::Max(0.001,($ring.Tag.release-[DateTime]::UtcNow).TotalSeconds)
    $duration = [Windows.Duration]::new([TimeSpan]::FromSeconds($remaining))
    $progress = [Math]::Max(0.0,1.0-$remaining/$script:holdSeconds)
    $brush = [Windows.Media.LinearGradientBrush]::new([Windows.Media.Color]$palette.accent,[Windows.Media.Color]$palette.light,0.0)
    $spin = [Windows.Media.RotateTransform]::new((360*$progress),0.5,0.5)
    $brush.RelativeTransform = $spin
    $spin.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty,[Windows.Media.Animation.DoubleAnimation]::new($spin.Angle,360.0,$duration))
    $brush.BeginAnimation([Windows.Media.Brush]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new((1-0.65*$progress),0.35,$duration))
    $ring.Stroke = $brush
    $ring.BeginAnimation($prop,[Windows.Media.Animation.DoubleAnimation]::new((-$length*$progress),(-$length),$duration))
}

function New-FeeButton {
    $row = $FeeClip.Resources['FeeTemplate'].LoadContent()
    $button = $row.Children[0]
    $button.Add_Click({ Show-History })
    $row.Children[1].Add_SizeChanged({ Update-FeeRing $this })
    $row.Add_MouseEnter({ if ($this.Tag.ended) { $this.Children[2].Visibility = 'Visible' } })
    $row.Add_MouseLeave({ $this.Children[2].Visibility = 'Collapsed' })
    $row.Children[2].Add_Click({ Remove-FeeRow $this.Parent.Tag })
    [void]$FeeStack.Children.Add($row)
    return $button
}
$History = New-FeeButton
$TaskCost = $History.Content.FindName('TaskCost')

function Reset-FeeQueue {
    if ($script:sliding) { $script:sliding.BeginAnimation([Windows.FrameworkElement]::HeightProperty,$null) }
    $script:sliding = $null
    $script:feeQueue.Clear()
}

function Receive-FeeChange($change) {
    if (!$change.key) { return }
    $q = $script:feeQueue
    $entry = $q | Where-Object { $_.key -eq $change.key } | Select-Object -First 1
    if (!$entry) {
        if ($change.kind -in 'settled','repriced') { return }
        $entry = @{key=$change.key; started=$change.started; ended=$false; stale=$false; release=$null}
        $index = $q.Count
        while (!$script:sliding -and $index -gt 0 -and $q[$index-1].started -gt $entry.started) { $index-- }
        $q.Insert($index,$entry)
    }
    if ($change.record) { $entry.record = $change.record }
    if ($change.title) { $entry.title = $change.title }
    if ($change.stale) { $entry.stale = $true }
    if ($change.text) { $entry.text = $change.text }
    if ($change.kind -eq 'finish' -and !$entry.ended) {
        $entry.ended = $true
        $entry.finishedAt = [Diagnostics.Stopwatch]::GetTimestamp()
    }
}

function New-TaskTooltip($entry,$index) {
    $panel = [Windows.Controls.StackPanel]::new()
    $panel.MinWidth = 260
    $cost = if ($entry.record) { Format-Cost $entry.record } else { T $entry.text }
    $heading = [Windows.Controls.TextBlock]::new()
    $heading.Text = "$(T '任务') $($index+1) · $cost"
    $heading.FontSize = 14
    $heading.FontWeight = 'SemiBold'
    $heading.Margin = '0,0,0,3'
    [void]$panel.Children.Add($heading)
    $titleText = if ($entry.record.title) { $entry.record.title } elseif ($entry.title) { $entry.title } else { T '未记录任务内容' }
    $title = [Windows.Controls.TextBlock]::new()
    $title.Text = $titleText
    $title.TextWrapping = 'Wrap'
    $title.MaxWidth = 360
    $title.Foreground = '#D9E1E5'
    [void]$panel.Children.Add($title)
    if ($entry.record) {
        $meta = [Windows.Controls.TextBlock]::new()
        $meta.Text = "$($entry.record.channel) · $($entry.record.requests) $(T '次请求')"
        $meta.Foreground = '#AEB9BF'
        $meta.Margin = '0,4,0,7'
        [void]$panel.Children.Add($meta)
        foreach ($model in $entry.record.models) {
            $rateKind = switch ($model.source) {
                'pending' { T '暂估' }
                'auto' { T '自动估算' }
                'channel' { T '渠道倍率' }
                default { T '已保存倍率' }
            }
            $rateLine = [Windows.Controls.TextBlock]::new()
            $rateLine.Text = "$($model.model) · $(T '倍率') ×$(Format-Multiplier $model.multiplier) · $rateKind"
            $rateLine.FontWeight = 'SemiBold'
            $rateLine.Foreground = '#FFFFFF'
            $rateLine.TextWrapping = 'Wrap'
            $rateLine.Margin = '0,5,0,1'
            [void]$panel.Children.Add($rateLine)
            $line = [Windows.Controls.TextBlock]::new()
            $line.Text = "$($model.model) · $(T '输入') $($model.input) · $(T '缓存命中') $($model.cached) · $(T '输出') $($model.output)"
            $line.TextWrapping = 'Wrap'
            $line.Margin = '0,1,0,0'
            [void]$panel.Children.Add($line)
        }
    }
    return $panel
}

function Show-FeeRows {
    $q = $script:feeQueue
    $count = [Math]::Max(1,[Math]::Min($q.Count,$script:rowLimit))
    $waiting = [Math]::Max(0,$q.Count-$script:rowLimit)
    $QueueBadge.Visibility = if ($waiting) { 'Visible' } else { 'Collapsed' }
    $QueueBadgeText.Text = "$waiting"
    $QueueBadge.ToolTip = if ($script:language -eq 'zh') { "$waiting $(T '个任务等待显示')" } else { "$waiting$(T '个任务等待显示')" }
    $rows = $count
    if ($script:sliding -and $waiting) { $rows++ }
    while ($FeeStack.Children.Count -gt $rows) { $FeeStack.Children.RemoveAt($FeeStack.Children.Count-1) }
    while ($FeeStack.Children.Count -lt $rows) { [void](New-FeeButton) }
    if ($FeeClip.Height -ne 31*$count) {
        $FeeClip.Height = 31*$count
        $WidgetLayout.Height = 76 + 31*($count-1)
        Resize-Widget $script:renderScale
    }
    if (!$script:sliding) {
        $timed = @()
        if ($waiting) {
            $timed = @($q[0..($count-1)] | Where-Object { $_.ended } | Select-Object -First 1)
        }
        foreach ($item in $q) {
            if ($item.release) { continue }
            if ($item -notin $timed) { $item.release = $null }
            elseif (!$item.release) { $item.release = [DateTime]::UtcNow.AddSeconds($script:holdSeconds) }
        }
        foreach ($item in $q | Where-Object { $_.stale -and !$_.release }) {
            $item.release = [DateTime]::UtcNow.AddSeconds([Math]::Min(30,$script:holdSeconds))
        }
    }
    for ($i=0; $i -lt $rows; $i++) {
        $entry = if ($q.Count) { $q[$i] } else { $null }
        $row = $FeeStack.Children[$i]
        $row.Tag = $entry
        $ring = $row.Children[1]
        $ring.Tag = $entry
        $ring.Visibility = if ($entry.ended) { 'Visible' } else { 'Hidden' }

        Update-FeeRing $ring
        $row.Children[2].Visibility = if ($entry.ended -and $row.IsMouseOver) { 'Visible' } else { 'Collapsed' }
        if (!$entry) { return }
        $button = $row.Children[0]
        $button.Background = $History.Background
        $button.Foreground = $History.Foreground
        $label = if ($entry.record) { Format-Cost $entry.record }
            elseif ($entry.text -and $entry.text -ne '任务中') { T $entry.text }
            elseif ($entry.ended) { T '暂无用量' } else { T '新任务' }
        $rowTaskCost = $button.Content.FindName('TaskCost')
        $rowTaskCost.Text = $label
        $button.ToolTip = New-TaskTooltip $entry $i
        [Windows.Automation.AutomationProperties]::SetName($button,"$(T '任务') $($i+1) · $label · $(T '查看任务费用历史')")
    }
}

function Remove-FeeRow($entry) {
    if (!$entry.ended -or $script:sliding) { return }
    $index = $script:feeQueue.IndexOf($entry)
    if ($index -lt 0 -or $index -ge $script:rowLimit) { return }
    $script:sliding = $FeeStack.Children[$index]
    Show-FeeRows
    $motion = [Windows.Media.Animation.DoubleAnimation]::new(31,0,[Windows.Duration]::new([TimeSpan]::FromMilliseconds(310)))
    $motion.EasingFunction = [Windows.Media.Animation.CubicEase]::new()
    $motion.EasingFunction.EasingMode = 'EaseInOut'
    $motion.Add_Completed({
        if (!$script:sliding) { return }
        $script:feeQueue.Remove($script:sliding.Tag)
        $script:sliding.BeginAnimation([Windows.FrameworkElement]::HeightProperty,$null)
        $script:sliding = $null
        if (!$script:feeQueue.Count) { $script:recentCost = $null }
        Update-FeeDisplay
    })
    $script:sliding.BeginAnimation([Windows.FrameworkElement]::HeightProperty,$motion)
}

function Step-FeeQueue {
    if ($script:sliding) { return }
    foreach ($entry in $script:feeQueue) {
        if ($entry.release -and [DateTime]::UtcNow -ge $entry.release) {
            $index = $script:feeQueue.IndexOf($entry)
            if ($entry.stale -and $index -ge 0) {
                $script:feeQueue.RemoveAt($index)
                Update-FeeDisplay
            } elseif ($entry.ended -and $index -lt $script:rowLimit) { Remove-FeeRow $entry }
            return
        }
    }
}
$script:provider = $null
$script:job = $null
$script:taskRefreshAt = $null
$script:monitor = $null
$script:dialog = $null
$script:interval = if ($prefs.refreshInterval -ge 3 -and $prefs.refreshInterval -le 60) { [int]$prefs.refreshInterval } else { 3 }
$script:auto = if ($null -ne $prefs.auto) { [bool]$prefs.auto } else { $true }
$script:themeKey = if ($prefs.themeKey -in @('codex-light','codex-dark','claude-light','claude-dark')) { [string]$prefs.themeKey } else { 'codex-light' }
$script:palette = $null
$script:fade = if ($null -ne $prefs.fade) { [math]::Max(0.0,[math]::Min([double]$prefs.fade,100.0)) } else { 15 }
$script:lastAuto = Get-Date
$script:dragOrigin = $null
$script:quitting = $false

. (Join-Path $root 'Groups.ps1')

function Save-Preferences {
    @{ id=$script:provider.id; app=$script:provider.app; pin=$window.Topmost; auto=$script:auto
       left=($window.Left+11); top=($window.Top+9); fade=$script:fade; scalePct=$script:scalePct; digits=$script:digits
       rowLimit=$script:rowLimit; rateDigits=$script:rateDigits
       holdSeconds=$script:holdSeconds; themeKey=$script:themeKey; refreshInterval=$script:interval; language=$script:languagePreference } |
        ConvertTo-Json | Set-Content $prefsFile -Encoding UTF8
}

function Set-Fade([double]$value) {
    $brush = $Shadow.Background.Clone()
    $brush.Opacity = 1 - $value / 100
    $Shadow.Background = $brush
    if ($value -ge 70) {
        $glow = [Windows.Media.Effects.DropShadowEffect]::new()
        $glow.Color = 'White'
        $glow.BlurRadius = 3
        $glow.ShadowDepth = 0
        $glow.Opacity = [math]::Min(0.85,($value-60)/45)
        $Card.Child.Effect = $glow
    } else { $Card.Child.Effect = $null }
}

function Apply-Theme([string]$key) {
    $script:themeKey = $key
    [void]($script:nightMode = [bool]$key.EndsWith('-dark'))
    switch ($key) {
        'codex-dark' { $p = @{left='#171819'; mid='#222425'; right='#2C2E2F'; ink='#F0F1F2'; muted='#A8ADB1'; chip='#303233'; accent='#E1E4E6'; light='#565B5F'; deep='#CED2D5'; cloudStart='#252728'; brand='codex'} }
        'claude-light' { $p = @{left='#FBF9F6'; mid='#F4F0EA'; right='#ECE6DE'; ink='#2C2926'; muted='#77716A'; chip='#EAE4DC'; accent='#B9572A'; light='#D8CBBE'; deep='#594B40'; cloudStart='#FFFEFC'; brand='claude'} }
        'claude-dark' { $p = @{left='#191817'; mid='#24211F'; right='#302B27'; ink='#F3EEE8'; muted='#B5ABA0'; chip='#332D28'; accent='#E28A59'; light='#65564B'; deep='#DED1C5'; cloudStart='#292521'; brand='claude'} }
        default { $p = @{left='#FEFFFF'; mid='#FEFFFF'; right='#FEFFFF'; ink='#252A2F'; muted='#656C73'; chip='#F5F7F8'; accent='#59636B'; light='#CFD5D9'; deep='#34444F'; cloudStart='#FEFFFF'; brand='codex'} }
    }
    $themeResources = if ($script:nightMode) {
        @{
            ThemeText='#F0F1F2'; ThemeSurface='#242526'; ThemeSurfaceBorder='#383A3B'
            ThemeField='#303233'; ThemeFieldBorder='#484B4D'; ThemePopup='#27292A'; ThemePopupBorder='#484B4D'
            ThemeHover='#383D40'; ThemeSlider='#829AA5'; ThemeSliderTrack='#424648'; ThemeToggleOff='#596064'
            ThemeTabSelected='#829AA5'; ThemeTabSelectedText='#171819'
            Muted=$p.muted; Iris='#829AA5'
        }
    } else {
        @{
            ThemeText='#252A2F'; ThemeSurface='#FDFBFB'; ThemeSurfaceBorder='#E1E4E6'
            ThemeField='#F3F4F5'; ThemeFieldBorder='#D7DDE0'; ThemePopup='#FFFFFF'; ThemePopupBorder='#E1E4E6'
            ThemeHover='#E9EDEF'; ThemeSlider='#65727A'; ThemeSliderTrack='#E4E7E9'; ThemeToggleOff='#B8BEC3'
            ThemeTabSelected='#59636B'; ThemeTabSelectedText='#FFFFFF'
            Muted=$p.muted; Iris=$p.accent
        }
    }
    foreach ($resourceName in $themeResources.Keys) {
        $app.Resources[$resourceName] = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]$themeResources[$resourceName])
    }
    $script:palette = $p
    $surface = [Windows.Media.LinearGradientBrush]::new()
    $surface.StartPoint = [Windows.Point]::new(0,0)
    $surface.EndPoint = [Windows.Point]::new(1,0.5)
    [void]$surface.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.left,0))
    [void]$surface.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.mid,0.54))
    [void]$surface.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.right,1))
    $surface.Opacity = 1
    $Shadow.Background = $surface
    $Card.BorderBrush = if ($script:nightMode) { '#28FFFFFF' } elseif ($p.brand -eq 'codex') { '#E9EAEC' } else { '#C9FFFFFF' }
    if ($p.brand -eq 'codex' -and !$script:nightMode) {
        $Shadow.Effect = [Windows.Media.Effects.DropShadowEffect]@{
            Color='#20262B'; BlurRadius=24; ShadowDepth=5; Direction=270; Opacity=0.09
        }
    } else { $Shadow.Effect = $null }
    $Card.CornerRadius = if ($p.brand -eq 'claude') { 13 } else { 17 }
    $GroupPicker.Foreground = $Balance.Foreground = $p.ink
    $Refresh.Foreground = $More.Foreground = $Currency.Foreground = $Mark3.Stroke = $p.muted
    $Mark0.Fill = $p.light
    $Mark1.Fill = $Mark2.Fill = $Rate.Foreground = $History.Foreground = $p.accent
    $Mark2.Opacity = 0.72
    foreach ($row in $FeeStack.Children) {
        $row.Children[0].Background = $p.chip
        $row.Children[0].Foreground = $p.accent
        $row.Children[0].ApplyTemplate()
        $pill = $row.Children[0].Template.FindName('Chip',$row.Children[0])
        if ($pill) { $pill.CornerRadius = if ($p.brand -eq 'claude') { 9 } else { 15 } }
        Update-FeeRing $row.Children[1]
    }
    $Channel.FontFamily = if ($p.brand -eq 'claude') { 'Consolas' } else { 'Segoe UI, Microsoft YaHei UI' }
    $wash = [Windows.Media.LinearGradientBrush]::new()
    $wash.StartPoint = [Windows.Point]::new(0,0)
    $wash.EndPoint = [Windows.Point]::new(0.85,1)
    [void]$wash.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.cloudStart,0))
    [void]$wash.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.mid,0.56))
    [void]$wash.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.Color]$p.right,1))
    $CloudShape.Fill = $wash
    $CloudShape.Stroke = if ($script:nightMode) { '#FFF1F3F4' } else { '#FF68747C' }
    $CloudShape.StrokeThickness = 2.4
    $CloudDotLarge.Fill = $p.light
    $CloudDotSmall.Fill = $p.muted
    $CloudDotSmall.Opacity = 0.65
    $BubbleText.Foreground = if ($script:nightMode) { $p.ink } else { '#22272B' }
    foreach ($dot in $BubbleEllipsis.Children) { $dot.Fill = $BubbleText.Foreground }
    $BubbleLabel.Background = 'Transparent'
    $BubbleLabel.BorderThickness = 0

    Set-Fade $script:fade
}
[void](Apply-Theme $script:themeKey)

function Set-ActivityBubble([string]$message) {
    if (!$window.IsVisible -or !$message) {
        foreach ($dot in $BubbleEllipsis.Children) { $dot.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$null) }
        $script:activityMessage = $null
        $ActivityPopup.Hide()
        return
    }
    if (!$ActivityPopup.Owner) {
        $ActivityPopup.Owner = $window
        $ActivityPopup.WindowStartupLocation = 'Manual'
    }
    $ActivityPopup.Topmost = $window.Topmost
    $messageText = switch ($message) {
        '正在统计' { '统计中' }
        '倍率正在计算' { '计算中' }
        '正在结算' { '结算中' }
        default { $message }
    }
    $BubbleText.Text = T $messageText
    $script:activityMessage = $message

    $cardTopLeft = $Card.PointToScreen([Windows.Point]::new(0,0))
    $cardBottomRight = $Card.PointToScreen([Windows.Point]::new($Card.ActualWidth,$Card.ActualHeight))
    $screenBounds = [Windows.Forms.Screen]::FromPoint([Drawing.Point]::new([int]$cardTopLeft.X,[int]$cardTopLeft.Y)).WorkingArea
    $cardTopLocal = $window.PointFromScreen($cardTopLeft)
    $cardBottomLocal = $window.PointFromScreen($cardBottomRight)
    $workTopLocal = $window.PointFromScreen([Windows.Point]::new($screenBounds.Left,$screenBounds.Top))
    $workBottomLocal = $window.PointFromScreen([Windows.Point]::new($screenBounds.Right,$screenBounds.Bottom))
    $gap = 8.0
    $above = $cardTopLocal.Y - $workTopLocal.Y
    $below = $workBottomLocal.Y - $cardBottomLocal.Y
    if ($above -ge ($ActivityPopup.Height + $gap)) {
        $top = $cardTopLocal.Y - $ActivityPopup.Height - $gap
    } elseif ($below -ge ($ActivityPopup.Height + $gap)) {
        $top = $cardBottomLocal.Y + $gap
    } else {
        $ActivityPopup.Hide()
        return
    }
    $left = $cardTopLocal.X + ($cardBottomLocal.X - $cardTopLocal.X - $ActivityPopup.Width) / 2
    $left = [Math]::Max($workTopLocal.X,[Math]::Min($left,$workBottomLocal.X-$ActivityPopup.Width))
    $ActivityPopup.Left = $window.Left + $left
    $ActivityPopup.Top = $window.Top + $top

    if (!$ActivityPopup.IsVisible) {
        for ($i=0; $i -lt 3; $i++) {
            $bounce = [Windows.Media.Animation.DoubleAnimationUsingKeyFrames]::new()
            $bounce.Duration = [Windows.Duration]::new([TimeSpan]::FromMilliseconds(1050))
            $bounce.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
            foreach ($pair in @(@(0,0),@(120,-3.5),@(240,0),@(1050,0))) {
                $frame = [Windows.Media.Animation.EasingDoubleKeyFrame]::new()
                $frame.Value = $pair[1]
                $frame.KeyTime = [Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds($pair[0]))
                $bounce.KeyFrames.Add($frame)
            }
            $bounce.BeginTime = [TimeSpan]::FromMilliseconds($i*130)
            $BubbleEllipsis.Children[$i].RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$bounce)
        }
    }
    $CloudShape.Visibility = 'Visible'
    $CloudDotLarge.Visibility = 'Visible'
    $CloudDotSmall.Visibility = 'Visible'
    if (!$ActivityPopup.IsVisible) { $ActivityPopup.Show() }
}

function Get-Providers {
    $previousEncoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [Text.Encoding]::UTF8
        $list = (& $node --disable-warning=ExperimentalWarning (Join-Path $root 'query.cjs') list | ConvertFrom-Json).result
        foreach ($item in $list) {
            $appName = if ($item.app -eq 'codex') { 'Codex' } elseif ($item.app -eq 'claude') { 'Claude Code' } else { (Get-Culture).TextInfo.ToTitleCase($item.app) }
            $label = $appName + '  /  ' + $item.name
            if ($item.current) { $label += '   ·  ' + (T '当前') }
            $item | Add-Member NoteProperty label $label -PassThru
        }
    } catch { return }
    finally { [Console]::OutputEncoding = $previousEncoding }
}

function Set-Channel {
    # Refresh the selected row so the startup badge uses the same rate data as the group menu.
    if ($script:provider) {
        $fresh = @(Get-Providers) | Where-Object { $_.id -eq $script:provider.id -and $_.app -eq $script:provider.app } | Select-Object -First 1
        if ($fresh) { $script:provider = $fresh }
    }
    $Channel.Text = if ($script:provider) { $script:provider.name } else { 'CC 用量' }
    Set-RateBadge $script:provider.rate.value $script:provider.rate.source $script:provider.rate.model
}

function Set-QueryState($message,$color,$tip) {
    $script:lastQueryMessage = $message
    $script:lastQueryTip = $tip
    $script:balanceStatusColor = $color
    $script:balanceStatusTip = T $tip
    Update-FeeDisplay
    $Refresh.ToolTip = "$(T '刷新余额') · $(T $message)`n$(T $tip)"
}

function Show-Balance($amount,$unit) {
    $Balance.Text = '{0:N2}' -f [double]$amount
    $Currency.Text = [string]$unit
    $now = Get-Date
    Set-QueryState $now.ToString('HH:mm') '#159A79' ('余额更新于 ' + $now.ToString('HH:mm:ss'))
}

function Set-Busy($busy) {
    $rotation = $Refresh.Content.RenderTransform
    $spin = $null
    if ($busy -and [Windows.SystemParameters]::ClientAreaAnimation) {
        $spin = [Windows.Media.Animation.DoubleAnimation]::new(0,360,[Windows.Duration]::new([TimeSpan]::FromMilliseconds(850)))
        $spin.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    }
    $rotation.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $spin)
    $Refresh.IsEnabled = !$busy
}

function Start-Query {
    if ($script:job) { return }
    $script:lastAuto = Get-Date
    if (!$script:provider -or !$script:provider.enabled) {
        Set-QueryState '未启用' '#DA852A' '请在 CC Switch 中启用用量查询'
        return
    }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $node
    $info.Arguments = '--disable-warning=ExperimentalWarning "' + (Join-Path $root 'query.cjs') + '" "' + $script:provider.id + '" "' + $script:provider.app + '"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    try {
        $script:job = [Diagnostics.Process]::Start($info)
        $script:outputTask = $script:job.StandardOutput.ReadToEndAsync()
        [void]$script:job.StandardError.ReadToEndAsync()
        Set-QueryState '更新中' '#8273E7' '正在查询余额'
        Set-Busy $true
    } catch { Set-QueryState '未更新' '#DA852A' '无法启动查询，请重试' }
}

function Stop-Query {
    if ($script:job) {
        if (!$script:job.HasExited) { $script:job.Kill() }
        $script:job.Dispose()
        $script:job = $null
        Set-Busy $false
    }
}

function Receive-Query {
    if (!$script:job -or !$script:job.HasExited -or !$script:outputTask.IsCompleted) { return }
    try {
        $response = $script:outputTask.Result | ConvertFrom-Json
        $data = @($response.result.data) | Select-Object -First 1
        if (!$response.ok -or $null -eq $data.remaining -or $data.isValid -eq $false) { throw 'Unavailable' }
        Show-Balance $data.remaining $data.unit
    } catch {
        Set-QueryState '未更新' '#DA852A' '余额查询失败，点击重试'
    } finally {
        Stop-Query
        $script:taskRefreshRunning = $false
        Update-FeeDisplay
    }
}

function Stop-Monitor {
    if ($script:monitor) {
        if (!$script:monitor.HasExited) {
            $script:monitor.StandardInput.Close()
            if (!$script:monitor.WaitForExit(300)) { $script:monitor.Kill() }
        }
        $script:monitor.Dispose()
        $script:monitor = $null
    }
}

function Start-Monitor {
    Reset-FeeQueue
    $script:recentCost = $null
    Stop-Monitor
    $script:taskRefreshAt = $null
    $script:taskRefreshRunning = $false
    $script:meterSettling = $false
    $script:activeTasks = 0
    $script:feeText = '任务费用'
    $script:feeTip = T '查看任务费用历史'
    Update-FeeDisplay
    if (!$script:provider -or !$script:provider.enabled) { return }
    if ($script:provider.app -ne 'codex' -or !$script:provider.current) {
        $script:feeText = '费用历史'
        $script:feeTip = T '仅在选择当前使用且已启用查询的 Codex 渠道时记录任务费用'
        Update-FeeDisplay
    }
    $meterProvider = if ($script:provider.app -eq 'codex' -and $script:provider.enabled) { $script:provider.id } else { '--balance-only' }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $node
    $info.Arguments = '--disable-warning=ExperimentalWarning "' + (Join-Path $root 'task-cost.cjs') + '" "' + $meterProvider + '"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.Arguments += ' ' + $script:activeSince
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    try {
        $script:monitor = [Diagnostics.Process]::Start($info)
        $script:nextStatus = $script:monitor.StandardOutput.ReadLineAsync()
    } catch { $History.ToolTip = T '任务监测未启动，点击查看历史' }
}

function Format-Cost($record) {
    $value = [double]$record.cost
    $price = $value.ToString("F$script:displayDigits",[CultureInfo]::InvariantCulture)
    if ($value -gt 0 -and [double]$price -eq 0) {
        $threshold = [Math]::Pow(10,-$script:displayDigits).ToString("F$script:displayDigits",[CultureInfo]::InvariantCulture)
        $price = "< $threshold"
    }
    "$price $($record.unit)"
}

function Get-CostTip($record) {
    if ($record.source -ne 'tokens') { return "$(T '旧版记录') · $(T $record.label)`n$(T '缺少逐次请求明细，未重新计费')" }
    $lines = @("$($record.channel) · $(T $record.label) · $($record.requests) $(T '次请求')")
    foreach ($m in $record.models) {
        $basis = switch ($m.source) {
            'pending' { T '暂用组别倍率' }
            'auto' { "$(T '自动估算') ($($m.samples) $(T '样本'))" }
            'channel' { T '渠道倍率' }
            default { T '已保存倍率' }
        }
        $lines += "$($m.model) · $(T $basis) ×$(Format-Multiplier $m.multiplier)"
        $lines += ("$(T '未缓存输入') {0:N0} · $(T '缓存命中') {1:N0} · $(T '输出') {2:N0}" -f $m.input,$m.cached,$m.output)
        if ($m.written) { $lines += ("$(T '缓存写入') {0:N0}" -f $m.written) }
    }
    $lines += "$(T '按用量估算') ≈ $(Format-Cost $record)"
    if ($null -ne $record.balanceDelta) {
        $compare = if ($record.learningSample) { T '本次用于估算倍率' } elseif ($record.matches) { T '与估算一致' } else { T '与估算有差异' }
        $lines += ("$(T '余额减少') {0:0.00######} USD · {1}" -f $record.balanceDelta,$compare)
    }
    return ($lines -join "`n")
}

function Update-FeeDisplay {
    $bubbleMessage = $null
    if ($script:activeTasks -gt 0) {
        $Status.ToolTip = if ($script:ratePending) { T '倍率正在计算' } else { "$(T '正在统计') $($script:activeTasks) $(T '任务')" }
        $Dot.Fill = '#DE9B32'
        $bubbleMessage = if ($script:ratePending) { '倍率正在计算' } else { '正在统计' }
    } elseif ($script:taskRefreshAt -or $script:taskRefreshRunning -or $script:meterSettling) {
        $Status.ToolTip = T '任务完成，正在结算用量并刷新余额'
        $Dot.Fill = '#8273E7'
        $bubbleMessage = '正在结算'
    } else {
        $Status.ToolTip = if ($script:balanceStatusTip) { $script:balanceStatusTip } else { T '余额与任务状态' }
        $Dot.Fill = if ($script:balanceStatusColor) { $script:balanceStatusColor } else { '#9188DB' }
    }
    Set-ActivityBubble $bubbleMessage
    Show-FeeRows
    if ($script:feeQueue.Count) { return }
    $tip = if ($script:recentCost) { Get-CostTip $script:recentCost } else { $script:feeTip }
    if ($script:activeTasks -gt 0) {
        $tip = "$(T '正在统计') $($script:activeTasks) $(T '任务')" + [Environment]::NewLine + $tip
    } elseif ($script:taskRefreshAt -or $script:taskRefreshRunning -or $script:meterSettling) {
        $tip = (T '任务已结束，正在更新余额和费用') + [Environment]::NewLine + $tip
    }
    $label = if ($script:recentCost) { Format-Cost $script:recentCost }
        elseif ($script:feeText -eq '费用历史') { T '费用历史' }
        elseif ($Currency.Text) { '— ' + $Currency.Text }
        else { '—' }
    $TaskCost.Text = $label
    $History.ToolTip = $tip
    [Windows.Automation.AutomationProperties]::SetName($History, "$label · 查看任务费用历史")
}

function Show-MeterEvent($eventData) {
    Receive-FeeChange $eventData
    if ($eventData.kind -in 'repriced','settled' -and $eventData.record) {
        $record = $eventData.record
        if ($eventData.kind -eq 'settled' -and $record.provider -eq $script:provider.id -and
            $script:provider.app -eq 'codex' -and @($record.models | Where-Object source -eq 'auto').Count) {
            Set-Channel
        }
        $historyRows = if ($script:dialog) { $script:dialog.FindName('Rows') }
        if ($historyRows) {
            try { $historyRows.ItemsSource = @(Get-HistoryRows) } catch { }
        }
    }
    if ($eventData.kind -eq 'repriced') {
        Update-FeeDisplay
        return
    }
    if ($null -ne $eventData.active) { $script:activeTasks = [int]$eventData.active }
    if ($eventData.kind -eq 'start' -and $script:provider.app -eq 'codex') {
        $script:ratePending = $null -eq $script:provider.rate.value
    }
    if ($null -ne $eventData.settling) { $script:meterSettling = [bool]$eventData.settling }
    if ($eventData.taskEnded -and $script:provider.enabled) {
        # Let the provider post its debit and keep a refresh pending if a query is already running.
        $script:taskRefreshAt = (Get-Date).AddMilliseconds(2500)
    }
    if ($null -ne $eventData.balance) { Show-Balance $eventData.balance $eventData.unit }
    if ($null -ne $eventData.record.cost) {
        $record = $eventData.record
        if (!$eventData.key) { $script:recentCost = $record }
        $script:ratePending = @($record.models | Where-Object source -eq 'pending').Count -gt 0
    } elseif ($eventData.text) {
        $script:feeText = $eventData.text
        $script:feeTip = "$(T $eventData.text) · $(T '查看历史')"
    }
    if ($script:activeTasks -le 0 -and !$script:meterSettling) { $script:ratePending = $false }
    Update-FeeDisplay
}

function Update-Status {
    if (!$script:monitor) { return }
    try {
        for ($i=0; $i -lt 32 -and $script:nextStatus.IsCompleted; $i++) {
            $line = $script:nextStatus.Result
            if ($null -eq $line) { throw 'Stopped' }
            $script:nextStatus = $script:monitor.StandardOutput.ReadLineAsync()
            Show-MeterEvent ($line | ConvertFrom-Json)
        }
    } catch {
        Stop-Monitor
        Reset-FeeQueue
        $script:activeTasks = 0
        $script:meterSettling = $false
        $script:feeText = '任务费用'
        $script:feeTip = '任务监测已停止，点击查看历史'
        Update-FeeDisplay
    }
}

function Open-Sheet($sheet) {
    if ($script:dialog) { [void]$script:dialog.Activate(); return }
    $script:dialog = $sheet
    $sheet.WindowStartupLocation = 'CenterScreen'
    if ($window.IsVisible) { $sheet.Owner = $window }
    $sheet.Icon = $window.Icon
    $sheet.Topmost = $window.Topmost
    $sheet.Add_Loaded({ Set-AppTheme $script:themeKey $this })
    $sheet.FindName('TitleBar').Add_MouseLeftButtonDown({
        if ($_.LeftButton -eq 'Pressed') { $script:dialog.DragMove() }
    })
    try { [void]$sheet.ShowDialog() }
    finally { $script:dialog = $null }
}

function Set-AppTheme([string]$key,$sheet=$null) {
    [void](Apply-Theme $key)
    if ($sheet) {
        $surface = $sheet.FindName('SettingsSurface')
        if (!$surface) { $surface = $sheet.FindName('HistorySurface') }
        if ($surface) {
            $surface.Background = $app.Resources['ThemeSurface']
            $surface.BorderBrush = $app.Resources['ThemeSurfaceBorder']
        }
        $sheet.Foreground = $app.Resources['ThemeText']
        $historyHeader = $sheet.FindName('HistoryHeader')
        if ($historyHeader) { $historyHeader.Background = $app.Resources['ThemeHover'] }

    }
}

function Read-ManualRates {
    $path = Join-Path $root 'cost-rates.json'
    $map = @{}
    if (Test-Path $path) {
        $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $data.PSObject.Properties) {
            $models = @{}
            foreach ($model in $property.Value.PSObject.Properties) { $models[$model.Name] = $model.Value }
            $map[$property.Name] = $models
        }
    }
    return $map
}
function Update-ManualRateField {
    $manualRate.Tag = $null
    $manualRate.Text = ''
    if ($script:provider) {
        $map = Read-ManualRates
        if ($map.ContainsKey($script:provider.id) -and $map[$script:provider.id].ContainsKey('*')) {
            $manualRate.Text = ([double]$map[$script:provider.id]['*']).ToString('0.######',[cultureinfo]::InvariantCulture)
        }
        $manualRate.Tag = $script:provider.id
    }
    $manualRateHint.Text = T '留空使用自动倍率 输入后离开输入框即保存'
}
function Save-ManualRateField {
    if (!$manualRate.Tag -or $manualRate.Tag -ne $script:provider.id) { return }
    $value = 0.0
    $text = $manualRate.Text.Trim()
    if ($text -and (![double]::TryParse($text,[Globalization.NumberStyles]::Float,[cultureinfo]::InvariantCulture,[ref]$value) -or [double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -le 0 -or $value -gt 1000)) {
        $manualRateHint.Text = T '请输入大于 0 且不超过 1000 的数字 未保存'
        return
    }
    try {
        $map = Read-ManualRates
        $id = [string]$manualRate.Tag
        if (!$text -and (!$map.ContainsKey($id) -or !$map[$id].ContainsKey('*'))) { return }
        if (!$map.ContainsKey($id)) { $map[$id] = @{} }
        if ($text) { $map[$id]['*'] = $value } else { $map[$id].Remove('*') }
        $path = Join-Path $root 'cost-rates.json'
        $temp = $path + '.tmp'
        [IO.File]::WriteAllText($temp,($map | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $temp -Destination $path -Force
        Set-Channel
        $manualRateHint.Text = if ($text) { T '已保存 对该组所有模型生效 新任务使用此倍率' } else { T '已恢复模型配置或自动倍率 新任务生效' }
    } catch { $manualRateHint.Text = T '保存失败 请确认程序目录可写' }
}

function Show-Settings {
    $settings = Read-Xaml Settings
    Apply-Language $settings
    Update-SettingsValues $settings
    $holdSlider = $settings.FindName('HoldSlider')
    $holdValue = $settings.FindName('HoldValue')
    $holdSlider.Value = $script:holdSeconds
    $holdValue.Text = if ($script:language -eq 'zh') { "$script:holdSeconds 秒" } else { "$script:holdSeconds sec" }
    $limitSlider = $settings.FindName('LimitSlider')
    $limitSlider.Value = $script:rowLimit
    $settings.FindName('LimitValue').Text = if ($script:language -eq 'zh') { "$script:rowLimit 条" } else { "$script:rowLimit tasks" }
    $manualRate = $settings.FindName('ManualRate')
    $manualRateHint = $settings.FindName('ManualRateHint')
    Update-ManualRateField
    $manualRate.Add_LostKeyboardFocus({ Save-ManualRateField })
    $settings.Add_Closing({ Save-ManualRateField })
    $box = $settings.FindName('Provider')
    $opacitySlider = $settings.FindName('Fade')
    $percent = $settings.FindName('Percent')
    $pin = $settings.FindName('Pin')
    $automatic = $settings.FindName('Auto')
    $appearance = $settings.FindName('Appearance')
    $languageControl = $settings.FindName('Language')
    $languageControl.Add_SelectionChanged({
        if (!$script:updatingLanguageSelection -and $languageControl.SelectedItem -and $script:languagePreference -ne $languageControl.SelectedItem.key) {
            $selectedLanguage = $languageControl.SelectedItem.key
            $script:language = if ($selectedLanguage -eq 'system') {
                if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'zh') { 'zh' } else { 'en' }
            } else { $selectedLanguage }
            $script:languagePreference = $selectedLanguage
            Save-Preferences
            $themes = @(
                [pscustomobject]@{key='codex-light';label="Codex · $(T '白天')"},
                [pscustomobject]@{key='codex-dark';label="Codex · $(T '黑夜')"},
                [pscustomobject]@{key='claude-light';label="Claude Code · $(T '白天')"},
                [pscustomobject]@{key='claude-dark';label="Claude Code · $(T '黑夜')"}
            )
            $appearance.ItemsSource = $themes
            $appearance.SelectedItem = $themes | Where-Object key -eq $script:themeKey | Select-Object -First 1
            Apply-Language $settings
            Update-SettingsValues $settings
            Apply-Language $window
            Apply-Language $ActivityPopup
            $window.Title = T 'CC 用量'
            if ($Card.ContextMenu) { $Card.ContextMenu = New-WidgetMenu }
            if ($trayPopup) { $trayPopup = New-WidgetMenu -TrayMenu; $trayPopup.Placement = 'MousePoint' }
            if ($tray) { $tray.Text = T 'CC 用量' }
            if ($script:lastQueryMessage) { Set-QueryState $script:lastQueryMessage $script:balanceStatusColor $script:lastQueryTip }
            Set-Channel
            Update-FeeDisplay
        }
    })
    $themes = @(
        [pscustomobject]@{key='codex-light';label="Codex · $(T '白天')"},
        [pscustomobject]@{key='codex-dark';label="Codex · $(T '黑夜')"},
        [pscustomobject]@{key='claude-light';label="Claude Code · $(T '白天')"},
        [pscustomobject]@{key='claude-dark';label="Claude Code · $(T '黑夜')"}
    )
    $appearance.ItemsSource = $themes
    $appearance.SelectedItem = $themes | Where-Object key -eq $script:themeKey | Select-Object -First 1
    $appearance.Add_SelectionChanged({
        if ($appearance.SelectedItem) { [void](Set-AppTheme $appearance.SelectedItem.key $settings) }
    })
    $box.ItemsSource = @(Get-Providers)
    $box.SelectedItem = $box.Items | Where-Object { $_.id -eq $script:provider.id -and $_.app -eq $script:provider.app } | Select-Object -First 1
    if ($box.SelectedIndex -lt 0 -and $box.Items.Count) { $box.SelectedIndex = 0 }
    $sizeControl = $settings.FindName('ScaleSlider')
    $precisionControl = $settings.FindName('DigitsSlider')
    $ratePrecisionControl = $settings.FindName('RateDigitsSlider')
    $intervalSlider = $settings.FindName('IntervalSlider')
    $intervalPanel = $settings.FindName('IntervalPanel')
    $intervalValue = $settings.FindName('IntervalValue')
    $sizeControl.Value = $script:scalePct
    $precisionControl.Value = $script:digits
    $ratePrecisionControl.Value = $script:rateDigits
    $intervalSlider.Value = $script:interval
    $intervalValue.Text = if ($script:language -eq 'zh') { "$($script:interval) 秒" } else { "$($script:interval) sec" }
    $intervalPanel.IsEnabled = $script:auto
    $settings.FindName('ScaleValue').Text = "$($script:scalePct)%"
    $settings.FindName('DigitsValue').Text = if ($script:language -eq 'zh') { "$($script:digits) 位" } else { "$($script:digits) digits" }
    $sizeControl.Add_ValueChanged({
        $script:scalePct = [int]$sizeControl.Value
        $settings.FindName('ScaleValue').Text = "$($script:scalePct)%"
        Resize-Widget $script:scalePct
        Save-Preferences
    })
    $precisionControl.Add_ValueChanged({
        $script:displayDigits = [int]$precisionControl.Value
        $settings.FindName('DigitsValue').Text = if ($script:language -eq 'zh') { "$($script:displayDigits) 位" } else { "$($script:displayDigits) digits" }
        $script:digits = $script:displayDigits
        Update-FeeDisplay
        Save-Preferences
    })
    $ratePrecisionControl.Add_ValueChanged({
        $script:rateDigits = [int]$ratePrecisionControl.Value
        $settings.FindName('RateDigitsValue').Text = if ($script:language -eq 'zh') { "$script:rateDigits 位" } else { "$script:rateDigits digits" }
        Set-RateBadge $script:badgeValue $script:badgeSource $script:badgeModel
        Update-FeeDisplay
        Save-Preferences
    })
    $opacitySlider.Value = $script:fade
    $percent.Text = "$($script:fade)%"
    $pin.IsChecked = $window.Topmost
    $automatic.IsChecked = $script:auto
    $holdSlider.Add_ValueChanged({
        $script:holdSeconds = [int]$holdSlider.Value
        $holdValue.Text = if ($script:language -eq 'zh') { "$script:holdSeconds 秒" } else { "$script:holdSeconds sec" }
        foreach ($entry in $script:feeQueue) { $entry.release = $null }
        Show-FeeRows
        Save-Preferences
    })
    $limitSlider.Add_ValueChanged({
        $script:rowLimit = [int]$limitSlider.Value
        $settings.FindName('LimitValue').Text = if ($script:language -eq 'zh') { "$($script:rowLimit) 条" } else { "$($script:rowLimit) tasks" }
        Show-FeeRows
        Save-Preferences
    })
    $opacitySlider.Add_ValueChanged({
        $script:fade = [double]$opacitySlider.Value
        $percent.Text = "$([int]$script:fade)%"
        Set-Fade $script:fade
        Save-Preferences
    })
    $appearance.Add_SelectionChanged({
        if ($appearance.SelectedItem) {
            [void](Set-AppTheme $appearance.SelectedItem.key $settings)
            Save-Preferences
        }
    })
    $automatic.Add_Click({
        $script:auto = [bool]$automatic.IsChecked
        $intervalPanel.IsEnabled = $script:auto
        $script:lastAuto = Get-Date
        Save-Preferences
    })
    $intervalSlider.Add_ValueChanged({
        $script:interval = [int]$intervalSlider.Value
        $intervalValue.Text = if ($script:language -eq 'zh') { "$($script:interval) 秒" } else { "$($script:interval) sec" }
        $script:lastAuto = Get-Date
        Save-Preferences
    })
    $pin.Add_Click({
        $window.Topmost = [bool]$pin.IsChecked
        $ActivityPopup.Topmost = $window.Topmost
        Save-Preferences
    })
    $box.Add_SelectionChanged({
        $choice = $box.SelectedItem
        if ($choice -and ($choice.id -ne $script:provider.id -or $choice.app -ne $script:provider.app)) {
            Use-Group $choice
            Update-ManualRateField
        }
    })
    Open-Sheet $settings
}

function Format-HistoryMultiplier($model) {
    if ($model.multiplier -le 0) { return '—' }
    $value = '×' + (Format-Multiplier $model.multiplier)
    if ($model.source -eq 'pending') { return "$value $(T '暂估')" }
    return $value
}

function Get-HistoryRows {
    if (!(Test-Path -LiteralPath $historyFile)) { return }
    $records = Get-Content -LiteralPath $historyFile -Encoding UTF8 -Raw | ConvertFrom-Json
    $records | Where-Object { $null -ne $_.cost } | Select-Object -Last 100 | Sort-Object time -Descending | ForEach-Object {
        $date = [DateTimeOffset]::Parse($_.time).LocalDateTime
        [pscustomobject]@{
            time = $date.ToString('MM/dd    HH:mm')
            fullTime = $date.ToString('yyyy-MM-dd HH:mm:ss')
            task = if ($_.title) { $_.title } else { '—' }
            group = if ($_.channel) { $_.channel } else { '—' }
            models = if ($_.models) { (@($_.models | ForEach-Object { $_.model }) -join ', ') } else { '—' }
            multipliers = if ($_.models) {
                (@($_.models | ForEach-Object { Format-HistoryMultiplier $_ }) -join ', ')
            } else { '—' }
            multiplierTip = if ($_.models) {
                (@($_.models | ForEach-Object { "$($_.model)  $(Format-HistoryMultiplier $_)" }) -join "`n")
            } else { T '此记录未保存倍率' }
            balanceAfter = if ($null -ne $_.balanceAfter) {
                ([double]$_.balanceAfter).ToString("F$script:displayDigits",[CultureInfo]::InvariantCulture) + ' ' + $_.balanceUnit
            } else { '—' }
            balanceTip = if ($_.balanceTime) {
                (T '任务结束后查询于') + ' ' + ([DateTimeOffset]::Parse($_.balanceTime).LocalDateTime.ToString('yyyy-MM-dd HH:mm:ss'))
            } else { T '未记录任务后余额' }
            detail = if ($_.title) { "$($_.title)`n$(Get-CostTip $_)" } else { Get-CostTip $_ }
            label = if ($_.source -eq 'tokens') {
                $tag = if ($_.label -eq '已中断') { T '中断' } else { "$($_.requests) $(T '次请求')" }
                $tag
            } else { "$(T '旧版') · $(T $_.label)" }
            amount = Format-Cost $_
        }
    }
}

function Show-History {
    $historyWindow = Read-Xaml History
    Apply-Language $historyWindow
    foreach ($name in 'Rows','Clear','Hint','Footer','Confirm','Cancel','Delete','Empty') {
        Set-Variable -Name $name -Value $historyWindow.FindName($name)
    }
    function Refresh-Rows {
        try { $Rows.ItemsSource = @(Get-HistoryRows) }
        catch {
            $Hint.Text = T '暂时无法读取历史'
            $Clear.Visibility = 'Collapsed'
            $Empty.Visibility = 'Collapsed'
            return
        }
        $Empty.Visibility = if ($Rows.Items.Count) { 'Collapsed' } else { 'Visible' }
        $Clear.Visibility = if ($Rows.Items.Count) { 'Visible' } else { 'Collapsed' }
        $Hint.Text = if ($Rows.Items.Count) { if ($script:language -eq 'zh') { "最近 $($Rows.Items.Count) 条" } else { "Latest $($Rows.Items.Count)" } } else { '' }
    }
    $Clear.Add_Click({ $Footer.Visibility = 'Collapsed'; $Confirm.Visibility = 'Visible'; [void]$Cancel.Focus() })
    $Cancel.Add_Click({ $Footer.Visibility = 'Visible'; $Confirm.Visibility = 'Collapsed' })
    $Delete.Add_Click({
        $Footer.Visibility = 'Visible'
        $Confirm.Visibility = 'Collapsed'
        try {
            [IO.File]::WriteAllText($historyFile,'[]',[Text.UTF8Encoding]::new($false))
            Refresh-Rows
        } catch { $Hint.Text = if ($script:language -eq 'zh') { '清空失败，请重试' } else { 'Clear failed. Try again.' } }
    })
    Refresh-Rows
    Open-Sheet $historyWindow
}

function Show-Widget {
    if ($script:dialog) { [void]$script:dialog.Activate(); return }
    $window.Show()
    [void]$window.Activate()
}

function New-WidgetMenu([switch]$TrayMenu) {
    $menu = [Windows.Controls.ContextMenu]::new()
    function Add-Entry($label,$geometry,[scriptblock]$action) {
        $item = [Windows.Controls.MenuItem]::new()
        $item.Header = $label
        $path = [Windows.Shapes.Path]::new()
        $path.Data = [Windows.Media.Geometry]::Parse($geometry)
        $path.Stroke = '#666688'
        $path.StrokeStartLineCap = $path.StrokeEndLineCap = $path.StrokeLineJoin = 'Round'
        $path.StrokeThickness = 1.5
        $item.Icon = $path
        $item.Add_Click($action)
        [void]$menu.Items.Add($item)
    }
    if ($TrayMenu) {
    Add-Entry (T '显示浮窗') 'M1,3 H16 V14 H1 Z M1,7 H16' { Show-Widget }
    }
    Add-Entry (T '浮窗设置') 'M1,5 H4 M8,5 H16 M1,13 H9 M13,13 H16 M4,5 A2,2 0 1 1 8,5 A2,2 0 1 1 4,5 M9,13 A2,2 0 1 1 13,13 A2,2 0 1 1 9,13' { Show-Settings }
    Add-Entry (T '任务费用历史') 'M2,7 A7,7 0 1 1 2.5,12 M1,3 V7 H5 M9,5 V9 L12,11' { Show-History }
    Add-Entry (T '刷新余额') 'M15.4,7 A6.6,6.6 0 1 0 15,12 M15.4,2.8 V7 H11.2' { Start-Query }
    Add-Entry (T '收起到托盘') 'M2,11 V15 H16 V11 M9,1 V11 M5,7 L9,11 13,7' { $window.Hide(); Save-Preferences }
    if ($TrayMenu) {
        Add-Entry (T '退出') 'M5,3 A7,7 0 1 0 13,3 M9,1 V9' { $script:quitting = $true; $app.Shutdown() }
    }
    return $menu
}

$window.Topmost = [bool]$prefs.pin
$workArea = [Windows.SystemParameters]::WorkArea
$window.Left = $workArea.Right - $window.Width - 12
$window.Top = $workArea.Top + 16
if ($null -ne $prefs.left -and $null -ne $prefs.top) {
    $desktop = [Windows.Rect]::new([Windows.SystemParameters]::VirtualScreenLeft,[Windows.SystemParameters]::VirtualScreenTop,
        [Windows.SystemParameters]::VirtualScreenWidth,[Windows.SystemParameters]::VirtualScreenHeight)
    if ($desktop.Contains([double]$prefs.left + 159, [double]$prefs.top + 46)) {
        $window.Left = [double]$prefs.left - 11
        $window.Top = [double]$prefs.top - 9
    }
}
Set-Fade $script:fade
$Card.ContextMenu = New-WidgetMenu
$More.Add_Click({
    $popup = $Card.ContextMenu
    $popup.PlacementTarget = $More
    $popup.Placement = 'Bottom'
    $popup.HorizontalOffset = -125
    $popup.VerticalOffset = -5
    $popup.IsOpen = $true
})
$Card.Add_ContextMenuOpening({
    $Card.ContextMenu.Placement = 'MousePoint'
    $Card.ContextMenu.HorizontalOffset = -10
    $Card.ContextMenu.VerticalOffset = -7
})
$window.Add_IsVisibleChanged({ Update-FeeDisplay })
$window.Add_LocationChanged({
    if ($script:activityMessage) { Set-ActivityBubble $script:activityMessage }
})
$window.Add_SizeChanged({
    if ($script:activityMessage) { Set-ActivityBubble $script:activityMessage }
})
$Refresh.Add_Click({ Start-Query })

$Card.Add_MouseLeftButtonDown({
    $script:dragOrigin = $_.GetPosition($Card)
    [void]$Card.CaptureMouse()
})
$Card.Add_MouseMove({
    if (!$script:dragOrigin -or $_.LeftButton -ne 'Pressed') { return }
    $delta = $_.GetPosition($Card) - $script:dragOrigin
    if ($delta.Length -ge 4) {
        $script:dragOrigin = $null
        $Card.ReleaseMouseCapture()
        if ([Windows.Input.Mouse]::LeftButton -eq 'Pressed') { $window.DragMove() }
        Save-Preferences
    }
})
$Card.Add_MouseLeftButtonUp({
    if ($script:dragOrigin) {
        $Card.ReleaseMouseCapture()
        $script:dragOrigin = $null
        Start-Query
    }
})
$Card.Add_LostMouseCapture({ $script:dragOrigin = $null })
$window.Add_Closing({
    if (!$script:quitting) { $_.Cancel = $true; $window.Hide(); Save-Preferences }
})

$icon = Join-Path $root 'CC用量.ico'
$window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($icon))
$trayIcon = [Drawing.Icon]::new($icon,32,32)
$tray = [Windows.Forms.NotifyIcon]::new()
$tray.Icon = $trayIcon
$tray.Text = T 'CC 用量'
$trayPopup = New-WidgetMenu -TrayMenu
$trayPopup.Placement = 'MousePoint'
$tray.Add_MouseUp({
    if ($_.Button -eq 'Right') {
        if ($script:dialog) { [void]$script:dialog.Activate(); return }
        $trayPopup.Items[0].Visibility = if ($window.IsVisible) { 'Collapsed' } else { 'Visible' }
        $trayPopup.Items[4].Visibility = if ($window.IsVisible) { 'Visible' } else { 'Collapsed' }
        $trayPopup.IsOpen = $true
    }
})
$tray.Add_DoubleClick({ Show-Widget })

$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    if ($activation.WaitOne(0)) { Show-Widget }
    Receive-Query
    Update-Status
    Step-FeeQueue
    if ($script:taskRefreshAt -and !$script:job -and (Get-Date) -ge $script:taskRefreshAt) {
        $script:taskRefreshAt = $null
        Start-Query
        $script:taskRefreshRunning = $null -ne $script:job
        Update-FeeDisplay
    }
    if ($script:auto -and !$script:job -and (Get-Date) -gt $script:lastAuto.AddSeconds($script:interval)) { Start-Query }
})

try {
    $providers = @(Get-Providers)
    $script:provider = $providers | Where-Object { $_.id -eq $prefs.id -and $_.app -eq $prefs.app } | Select-Object -First 1
    if (!$script:provider) { $script:provider = $providers | Where-Object { $_.current -and $_.app -eq 'codex' } | Select-Object -First 1 }
    if (!$script:provider) { $script:provider = $providers | Select-Object -First 1 }
    Set-Channel
    $tray.Visible = $true
    Start-Monitor
    Start-Query
    $timer.Start()
    if (!$StartInTray) { $window.Show() }
    if ($showSettingsOnStart) { Show-Settings }
    [void]$app.Run()
} finally {
    $timer.Stop()
    Stop-Monitor
    Stop-Query
    $tray.Visible = $false
    $tray.Dispose()
    $trayIcon.Dispose()
    $ActivityPopup.Close()
    $activation.Dispose()
    Save-Preferences
}



