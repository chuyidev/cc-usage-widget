# Group selection applies to the widget's balance query.
$script:activeSince = 0
$script:recentCost = $null
$script:scalePct = if ($prefs.scalePct -ge 70 -and $prefs.scalePct -le 140) { [int]$prefs.scalePct } else { 90 }
$script:digits = if ($null -ne $prefs.digits -and $prefs.digits -ge 0 -and $prefs.digits -le 8) { [int]$prefs.digits } else { 4 }
$script:displayDigits = $script:digits

function Resize-Widget([int]$percent) {
    $script:renderScale = $percent
    $window.Width = [math]::Round([double]$WidgetLayout.Width * $percent / 100) + 22
    $window.Height = [math]::Round([double]$WidgetLayout.Height * $percent / 100) + 22
}
function Set-RateBadge($value,$source,$model) {
    $tip = $script:provider.label + "`n点击切换同一应用的组别"
    if ($value -gt 0 -and $source -ne 'pending') {
        $Rate.Text = '×' + ([double]$value).ToString('0.######',[cultureinfo]::InvariantCulture)
        $kind = switch ($source) {
            'auto' { '自动估算' }
            'channel' { 'CC Switch 设置' }
            default { '已保存倍率' }
        }
        $tip += "`n$kind $($Rate.Text)  $model"
    } elseif ($script:provider.enabled -and $script:provider.app -eq 'codex') {
        $Rate.Text = '待测'
        $tip += "`n该组在 CC Switch 实际使用时，可根据单次任务前后的余额变化估算"
    } else { $Rate.Text = '' }
    $GroupPicker.ToolTip = $tip
}
function Use-Group($choice) {
    Stop-Query
    Stop-Monitor
    $script:provider = $choice
    $script:activeSince = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $script:recentCost = $null
    $Balance.Text = '—'
    $Currency.Text = ''
    Set-Channel
    Start-Monitor
    Start-Query
    Save-Preferences
}
function Show-Groups {

    $list = @(Get-Providers | Where-Object { $_.app -eq $script:provider.app })
    $menu = [Windows.Controls.ContextMenu]::new()
    $menu.PlacementTarget = $GroupPicker
    $menu.Placement = 'Bottom'
    $menu.HorizontalOffset = -14
    $menu.VerticalOffset = -4
    foreach ($entry in $list) {
        $item = [Windows.Controls.MenuItem]::new()
        $suffix = if ($entry.rate.value) { "    ×$($entry.rate.value)" } else { '' }
        $item.Header = $entry.name + $suffix
        $item.Tag = $entry
        if ($entry.id -eq $script:provider.id) {
            $item.Icon = '✓'
            $item.Foreground = '#5948DC'
        }
        $item.ToolTip = "查看用量 · $($entry.label)"
        $item.Add_Click({ if ($this.Tag.id -ne $script:provider.id) { Use-Group $this.Tag } else { Start-Query } })
        [void]$menu.Items.Add($item)
    }
    if (!$list.Count) {
        $menu.Items.Clear()
        $item = [Windows.Controls.MenuItem]::new()
        $item.Header = '选择用量渠道…'
        $item.Add_Click({ Show-Settings })
        [void]$menu.Items.Add($item)
    }
    $menu.IsOpen = $true
}
$GroupPicker.Add_Click({ Show-Groups })
Resize-Widget $script:scalePct

