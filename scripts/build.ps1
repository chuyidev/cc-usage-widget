$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$source = Join-Path $repo 'src/widget'
$dist = Join-Path $repo 'dist'
$stage = Join-Path $dist ('stage-' + [guid]::NewGuid().ToString('N'))
$bundle = Join-Path $stage 'CC-Usage-Widget'
[void][IO.Directory]::CreateDirectory($bundle)
# Explicit allowlist: never package preferences, learned rates or history.
$files = @('Window.ps1','Groups.ps1','Widget.xaml','Cloud.xaml','Settings.xaml','History.xaml','Theme.xaml',
    'query.cjs','task-cost.cjs','rates.cjs','cost-rates.json','CC用量.ico','启动.vbs','使用说明.txt')
foreach ($name in $files) {
    Copy-Item -LiteralPath (Join-Path $source $name) -Destination $bundle
}
# Release configuration always starts empty, even if the working copy was customized.
[IO.File]::WriteAllText((Join-Path $bundle 'cost-rates.json'), "{}`n", [Text.UTF8Encoding]::new($false))
Copy-Item -LiteralPath (Join-Path $repo 'README.md') -Destination $bundle
Copy-Item -LiteralPath (Join-Path $repo 'docs'),(Join-Path $repo 'examples') -Destination $bundle -Recurse
$version = (Get-Content (Join-Path $repo 'package.json') -Raw | ConvertFrom-Json).version
$archive = Join-Path $dist "cc-usage-widget-v$version-windows.zip"
Compress-Archive -LiteralPath $bundle -DestinationPath $archive -Force
Write-Output "Release: $archive"
