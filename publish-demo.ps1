# 把最新的 data/history.json 发布到 GitHub Pages 演示页（docs/data/history.json），并提交推送。
# Publish the latest data/history.json to the GitHub Pages demo (docs/data/history.json), then commit and push.
# 用法 / Usage: powershell -NoProfile -ExecutionPolicy Bypass -File .\publish-demo.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

# 找到 git（定时任务的 shell 里可能不在 PATH 上）
$gitDir = 'C:\Program Files\Git\cmd'
if ((Test-Path $gitDir) -and ($env:PATH -notlike "*$gitDir*")) { $env:PATH = "$gitDir;$env:PATH" }

$src = Join-Path $root 'data\history.json'
if (-not (Test-Path $src)) { throw "找不到 $src，请先运行 collect.ps1" }
$dstDir = Join-Path $root 'docs\data'
if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir | Out-Null }
Copy-Item $src (Join-Path $dstDir 'history.json') -Force

$j = [IO.File]::ReadAllText($src, [Text.Encoding]::UTF8) | ConvertFrom-Json
$last = @($j.rows | Sort-Object date)[-1]

git pull --rebase --quiet
git add docs/data/history.json
git diff --cached --quiet
if ($LASTEXITCODE -eq 0) { Write-Output '演示数据没有变化，无需推送'; exit 0 }
git commit --quiet -m ("data: daily update " + $last.date)
git push --quiet
if ($LASTEXITCODE -ne 0) { throw 'git push 失败' }
Write-Output ("已推送演示数据：{0}，总分 {1}" -f $last.date, $last.score)
