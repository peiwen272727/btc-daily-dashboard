# 生成每日简报并发送到企业微信群机器人。
# Build the daily brief and send it to a WeCom (企业微信) group bot.
# 用法 / Usage:
#   $env:WECOM_WEBHOOK_URL = '<群机器人 Webhook 地址>'   # 不设置时只打印简报（试运行）
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\notify-wecom.ps1 -HistoryPath docs\data\history.json
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\notify-wecom.ps1 -Failure "采集失败：..."   # 发送失败告警

param(
  [string]$HistoryPath = 'docs\data\history.json',
  [string]$DashboardUrl = 'https://peiwen272727.github.io/btc-daily-dashboard/',
  [string]$Failure = '',
  [string]$RunUrl = ''
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$path = if ([IO.Path]::IsPathRooted($HistoryPath)) { $HistoryPath } else { Join-Path $root $HistoryPath }

function Format-Signed($v, $digits, $suffix) { if ($null -eq $v) { return '—' }; $s = ([double]$v).ToString("F$digits", [Globalization.CultureInfo]::InvariantCulture); if ($v -gt 0) { $s = '+' + $s }; $s + $suffix }
function Format-Score($v) { if ($v -gt 0) { "<font color=`"info`">+$v</font>" } elseif ($v -lt 0) { "<font color=`"warning`">$v</font>" } else { "$v" } }

if ($Failure) {
  $content = "### ⚠️ 比特币每日简报：运行失败`n> $Failure"
  if ($RunUrl) { $content += "`n> [查看运行日志]($RunUrl)" }
} else {
  $j = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $r = @($j.rows | Sort-Object date)[-1]
  $close = '$' + ([double]$r.close).ToString('N0', [Globalization.CultureInfo]::InvariantCulture)
  $chg = Format-Signed $r.change_pct 2 '%'
  $chgColored = if ($r.change_pct -ge 0) { "<font color=`"info`">$chg</font>" } else { "<font color=`"warning`">$chg</font>" }
  $etf = if ($null -ne $r.etf_flow_musd) { (Format-Signed $r.etf_flow_musd 1 ' 百万美元') + "（$($r.etf_source)）" } else { '未获取' }
  $triggers = if ($r.triggers) { "<font color=`"warning`">$($r.triggers)</font>" } else { '无' }
  $src = if ($r.market_source) { $r.market_source } else { 'Binance' }

  $lines = @(
    "### 比特币每日简报 $($r.date)",
    "> 日线收盘：**$close**（$chgColored）",
    "> 每日总分：**$(Format-Score $r.score)**（范围 −7 到 +7）",
    "> 今日动作：**$($r.action)**",
    "> 升级触发：$triggers",
    "",
    "**7 项得分**",
    "200日均线 $(Format-Score $r.s_ma200)（距均线 $(Format-Signed $r.ma200_dist_pct 1 '%')）",
    "STH成本(近似) $(Format-Score $r.s_sth)（距成本 $(Format-Signed $r.sth_dist_pct 1 '%')）",
    "ETF净流入 $(Format-Score $r.s_etf)（$etf）",
    "资金费率 $(Format-Score $r.s_funding)（$(if ($null -ne $r.funding_pct) { ([double]$r.funding_pct).ToString('F4', [Globalization.CultureInfo]::InvariantCulture) + '%' } else { '—' })）",
    "OI变化 $(Format-Score $r.s_oi)（$(Format-Signed $r.oi_change_pct 2 '%')）",
    "恐惧贪婪 $(Format-Score $r.s_fng)（$(if ($null -ne $r.fng) { $r.fng } else { '—' })）",
    "宏观 $(Format-Score $r.s_macro)（美元指数 $(Format-Signed $r.dxy_change_pct 2 '%')，纳指 $(Format-Signed $r.nasdaq_change_pct 2 '%')）",
    "",
    "[打开仪表盘]($DashboardUrl)",
    "<font color=`"comment`">行情：$src · 情绪：alternative.me · 宏观：Yahoo Finance。规则化提醒，仅供参考，不构成投资建议。</font>"
  )
  if ($r.overheat) { $lines = $lines[0..4] + '> <font color="warning">资金费率过热且恐贪指数高于 80：暂停加码，按计划分批止盈</font>' + $lines[5..($lines.Count - 1)] }
  $content = $lines -join "`n"
}

$bytes = [Text.Encoding]::UTF8.GetByteCount($content)
if ($bytes -gt 4000) { throw "简报超过企业微信 4096 字节上限（$bytes 字节）" }

$hook = $env:WECOM_WEBHOOK_URL
if (-not $hook) {
  Write-Output '未设置 WECOM_WEBHOOK_URL，只打印简报（试运行）：'
  Write-Output $content
  exit 0
}
if ($hook -notmatch '^https://qyapi\.weixin\.qq\.com/cgi-bin/webhook/send\?key=') { throw 'WECOM_WEBHOOK_URL 不是企业微信群机器人地址' }

$body = @{ msgtype = 'markdown'; markdown = @{ content = $content } } | ConvertTo-Json -Depth 4 -Compress
$resp = Invoke-RestMethod -Uri $hook -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 30
if ($resp.errcode -ne 0) { throw "企业微信返回错误：$($resp.errcode) $($resp.errmsg)" }
Write-Output '已发送到企业微信群'
