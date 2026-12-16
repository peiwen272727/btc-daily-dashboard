# BTC 每日仪表盘数据采集与打分脚本
# 用法:
#   powershell -ExecutionPolicy Bypass -File collect.ps1                       # 采集今天（最近一根已收盘日线）
#   powershell -ExecutionPolicy Bypass -File collect.ps1 -EtfFlowM 418 -EtfDate 2026-12-15 -EtfSource "The Block"
#   powershell -ExecutionPolicy Bypass -File collect.ps1 -Backfill 90          # 回填历史（ETF 留空）
# 输出: data\history.json  ({rows, meta})，按日期升序，每天一行；同一天重跑会覆盖该行。
# 只读取公开行情接口，不登录、不下单。

param(
  [int]$Backfill = 0,
  [Nullable[double]]$EtfFlowM = $null,
  [string]$EtfDate = '',
  [string]$EtfSource = ''
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$dataDir = Join-Path $root 'data'
if (-not (Test-Path $dataDir)) { New-Item -ItemType Directory -Path $dataDir | Out-Null }
$histPath = Join-Path $dataDir 'history.json'
$inv = [Globalization.CultureInfo]::InvariantCulture

function Get-Json($url) { Invoke-RestMethod -Uri $url -TimeoutSec 30 }
function Get-UtcDate([double]$ms) { [DateTimeOffset]::FromUnixTimeMilliseconds([long]$ms).UtcDateTime.ToString('yyyy-MM-dd') }
function Round-N($v, $n) { if ($null -eq $v) { $null } else { [Math]::Round([double]$v, $n) } }

# ---------- 1. 日线 K 线（Binance 现货 BTCUSDT，UTC 0 点收盘） ----------
$kl = Get-Json 'https://api.binance.com/api/v3/klines?symbol=BTCUSDT&interval=1d&limit=1000'
$todayUtc = [DateTime]::UtcNow.ToString('yyyy-MM-dd')
$candles = @()
foreach ($k in $kl) {
  $d = Get-UtcDate $k[0]
  if ($d -eq $todayUtc) { continue }   # 丢弃未收盘的当日 K 线
  $candles += [pscustomobject]@{ date = $d; close = [double]::Parse($k[4], $inv); vol = [double]::Parse($k[5], $inv); qvol = [double]::Parse($k[7], $inv) }
}
$idxByDate = @{}; for ($i = 0; $i -lt $candles.Count; $i++) { $idxByDate[$candles[$i].date] = $i }

function Get-SMA($i, $n) { if ($i - $n + 1 -lt 0) { return $null }; $s = 0.0; for ($j = $i - $n + 1; $j -le $i; $j++) { $s += $candles[$j].close }; $s / $n }
# STH 成本近似：155 日成交量加权均价（真实 STH 成本价需链上数据，这里是代理指标）
function Get-VWAP($i, $n) { if ($i - $n + 1 -lt 0) { return $null }; $q = 0.0; $v = 0.0; for ($j = $i - $n + 1; $j -le $i; $j++) { $q += $candles[$j].qvol; $v += $candles[$j].vol }; if ($v -eq 0) { $null } else { $q / $v } }

# ---------- 2. 资金费率（Binance USDT 永续，每 8 小时一次） ----------
$fr = Get-Json 'https://fapi.binance.com/fapi/v1/fundingRate?symbol=BTCUSDT&limit=1000'
$fundByDate = @{}
foreach ($f in $fr) { $d = Get-UtcDate $f.fundingTime; if (-not $fundByDate.ContainsKey($d)) { $fundByDate[$d] = @() }; $fundByDate[$d] += [double]::Parse($f.fundingRate, $inv) }
# 某日的费率 = 该 UTC 日内结算的费率均值（百分比）
function Get-Funding($d) { if (-not $fundByDate.ContainsKey($d)) { return $null }; (($fundByDate[$d] | Measure-Object -Average).Average) * 100 }

# ---------- 3. 未平仓量（Binance，仅保留最近 30 天） ----------
$oiByDate = @{}
try {
  $oi = Get-Json 'https://fapi.binance.com/futures/data/openInterestHist?symbol=BTCUSDT&period=1d&limit=30'
  # 时间戳为当日 00:00 UTC 的快照，等于前一日收盘时的 OI
  foreach ($o in $oi) { $d = ([DateTimeOffset]::FromUnixTimeMilliseconds([long]$o.timestamp).UtcDateTime.AddDays(-1)).ToString('yyyy-MM-dd'); $oiByDate[$d] = [double]::Parse($o.sumOpenInterest, $inv) }
} catch { Write-Warning "OI 获取失败: $($_.Exception.Message)" }

# ---------- 4. 恐惧贪婪指数 ----------
$fngByDate = @{}
$fng = Get-Json 'https://api.alternative.me/fng/?limit=400'
# 00:00 UTC 发布的指数反映前一日的市场，归到前一日的日线
foreach ($g in $fng.data) { $fngByDate[([DateTimeOffset]::FromUnixTimeSeconds([long]$g.timestamp).UtcDateTime.AddDays(-1)).ToString('yyyy-MM-dd')] = [int]$g.value }

# ---------- 5. 宏观：美元指数与纳指（Yahoo，美股收盘） ----------
function Get-YahooSeries($sym) {
  $map = [ordered]@{}
  try {
    $y = Get-Json "https://query1.finance.yahoo.com/v8/finance/chart/$sym`?range=2y&interval=1d"
    $r = $y.chart.result[0]; $ts = $r.timestamp; $cl = $r.indicators.quote[0].close
    for ($i = 0; $i -lt $ts.Count; $i++) { if ($null -ne $cl[$i]) { $map[[DateTimeOffset]::FromUnixTimeSeconds([long]$ts[$i]).UtcDateTime.ToString('yyyy-MM-dd')] = [double]$cl[$i] } }
  } catch { Write-Warning "$sym 获取失败: $($_.Exception.Message)" }
  $map
}
$dxy = Get-YahooSeries 'DX-Y.NYB'
$ixic = Get-YahooSeries '%5EIXIC'
# 取不晚于给定日期的最近两个交易日收盘，算涨跌幅
function Get-LastChange($map, $d) {
  $keys = @($map.Keys | Where-Object { $_ -le $d })
  if ($keys.Count -lt 2) { return $null }
  $a = $map[$keys[$keys.Count - 2]]; $b = $map[$keys[$keys.Count - 1]]
  [pscustomobject]@{ date = $keys[$keys.Count - 1]; close = $b; pct = ($b / $a - 1) * 100 }
}

# ---------- 历史记录 ----------
$rows = @()
if (Test-Path $histPath) { $rows = @((Get-Content $histPath -Raw -Encoding UTF8 | ConvertFrom-Json).rows) }
$rowByDate = @{}; foreach ($r in $rows) { $rowByDate[$r.date] = $r }

# ---------- 打分 ----------
function Build-Row($d) {
  $i = $idxByDate[$d]
  $c = $candles[$i]; $prev = $candles[$i - 1]
  $ma200 = Get-SMA $i 200; $ma200_20 = Get-SMA ($i - 20) 200; $ma50 = Get-SMA $i 50
  $sth = Get-VWAP $i 155; $sthPrev = Get-VWAP ($i - 1) 155; $ma200Prev = Get-SMA ($i - 1) 200
  $chg = ($c.close / $prev.close - 1) * 100
  $fund = Get-Funding $d
  $oiChg = $null; if ($oiByDate.ContainsKey($d) -and $oiByDate.ContainsKey($prev.date)) { $oiChg = ($oiByDate[$d] / $oiByDate[$prev.date] - 1) * 100 }
  $fg = $null; if ($fngByDate.ContainsKey($d)) { $fg = $fngByDate[$d] }
  $dx = Get-LastChange $dxy $d; $nq = Get-LastChange $ixic $d

  # ETF：仅当前跑的这天使用传入值；否则保留已有记录里的值
  $etf = $null; $etfDate = $null; $etfSrc = $null
  if ($rowByDate.ContainsKey($d)) { $etf = $rowByDate[$d].etf_flow_musd; $etfDate = $rowByDate[$d].etf_date; $etfSrc = $rowByDate[$d].etf_source }

  # 1 价格 vs 200 日均线
  $s1 = 0
  if ($null -ne $ma200) {
    $dist = ($c.close / $ma200 - 1) * 100; $up = ($null -ne $ma200_20) -and ($ma200 -gt $ma200_20)
    if ($dist -gt 2 -and $up) { $s1 = 1 } elseif ($dist -lt -2 -and -not $up) { $s1 = -1 }
  }
  # 2 价格 vs STH 成本（近似）
  $s2 = 0; if ($null -ne $sth) { $r2 = $c.close / $sth; if ($r2 -gt 1.03) { $s2 = 1 } elseif ($r2 -lt 0.97) { $s2 = -1 } }
  # 4 资金费率（百分比，每 8 小时）
  $s4 = 0; if ($null -ne $fund) { if ($fund -ge 0 -and $fund -le 0.01) { $s4 = 1 } elseif ($fund -gt 0.05 -or $fund -lt -0.01) { $s4 = -1 } }
  # 5 OI 变化
  $s5 = 0; if ($null -ne $oiChg) { if ([Math]::Abs($chg) -lt 2 -and $oiChg -gt 10) { $s5 = -1 } elseif ($chg -gt 0 -and $oiChg -ge 2 -and $oiChg -le 10) { $s5 = 1 } }
  # 6 恐惧贪婪（反向）
  $s6 = 0; if ($null -ne $fg) { if ($fg -lt 25) { $s6 = 1 } elseif ($fg -gt 75) { $s6 = -1 } }
  # 7 宏观
  $s7 = 0; if ($dx -and $nq) { if ($dx.pct -lt 0 -and $nq.pct -gt 0) { $s7 = 1 } elseif ($dx.pct -gt 0 -and $nq.pct -lt -1) { $s7 = -1 } }

  [pscustomobject][ordered]@{
    date = $d; close = Round-N $c.close 2; change_pct = Round-N $chg 2
    ma50 = Round-N $ma50 2; ma200 = Round-N $ma200 2; ma200_dist_pct = $(if ($ma200) { Round-N (($c.close / $ma200 - 1) * 100) 2 } else { $null })
    sth_cost_proxy = Round-N $sth 2; sth_dist_pct = $(if ($sth) { Round-N (($c.close / $sth - 1) * 100) 2 } else { $null })
    etf_flow_musd = $etf; etf_date = $etfDate; etf_source = $etfSrc
    funding_pct = Round-N $fund 4; oi_btc = $(if ($oiByDate.ContainsKey($d)) { Round-N $oiByDate[$d] 0 } else { $null }); oi_change_pct = Round-N $oiChg 2
    fng = $fg; dxy = $(if ($dx) { Round-N $dx.close 2 } else { $null }); dxy_change_pct = $(if ($dx) { Round-N $dx.pct 2 } else { $null })
    nasdaq = $(if ($nq) { Round-N $nq.close 2 } else { $null }); nasdaq_change_pct = $(if ($nq) { Round-N $nq.pct 2 } else { $null }); macro_date = $(if ($nq) { $nq.date } else { $null })
    s_ma200 = $s1; s_sth = $s2; s_etf = 0; s_funding = $s4; s_oi = $s5; s_fng = $s6; s_macro = $s7
    score = 0; action = ''; overheat = $false; triggers = ''
    crossed_ma200 = ($null -ne $ma200Prev -and $null -ne $ma200 -and (($prev.close -lt $ma200Prev) -ne ($c.close -lt $ma200)))
    crossed_sth = ($null -ne $sthPrev -and $null -ne $sth -and (($prev.close -lt $sthPrev) -ne ($c.close -lt $sth)))
  }
}

function Finish-Row($row, $history) {
  # 3 ETF 净流入（百万美元）
  $row.s_etf = 0
  if ($null -ne $row.etf_flow_musd) { if ($row.etf_flow_musd -gt 200) { $row.s_etf = 1 } elseif ($row.etf_flow_musd -lt -200) { $row.s_etf = -1 } }
  $row.score = $row.s_ma200 + $row.s_sth + $row.s_etf + $row.s_funding + $row.s_oi + $row.s_fng + $row.s_macro
  $row.overheat = ($null -ne $row.funding_pct -and $row.funding_pct -gt 0.05 -and $null -ne $row.fng -and $row.fng -gt 80)
  if ($row.overheat) { $row.action = '暂停加码，按计划分批止盈' }
  elseif ($row.score -le -3 -and $null -ne $row.fng -and $row.fng -lt 20) { $row.action = '可执行预设加码（定投额 1–2 倍）' }
  elseif ($row.score -ge 4) { $row.action = '正常定投，不追加' }
  else { $row.action = '正常定投' }

  $t = @()
  if ([Math]::Abs($row.change_pct) -gt 8) { $t += "单日波动 $($row.change_pct)%" }
  if ($row.crossed_ma200) { $t += '穿越 200 日均线' }
  if ($row.crossed_sth) { $t += '穿越 STH 成本（近似）' }
  if ($null -ne $row.fng -and ($row.fng -lt 15 -or $row.fng -gt 85)) { $t += "恐贪指数极端（$($row.fng)）" }
  $recent = @($history | Where-Object { $_.date -le $row.date -and $null -ne $_.etf_flow_musd } | Sort-Object date | Select-Object -Last 5)
  if ($recent.Count -eq 5) {
    if (@($recent | Where-Object { $_.etf_flow_musd -gt 0 }).Count -eq 5) { $t += 'ETF 连续 5 次净流入' }
    if (@($recent | Where-Object { $_.etf_flow_musd -lt 0 }).Count -eq 5) { $t += 'ETF 连续 5 次净流出' }
  }
  $row.triggers = ($t -join '；')
  $row
}

$latest = $candles[$candles.Count - 1].date
$dates = @($latest)
if ($Backfill -gt 0) { $dates = @($candles | Select-Object -Last $Backfill | ForEach-Object { $_.date }) }

foreach ($d in $dates) {
  $row = Build-Row $d
  if ($d -eq $latest -and $null -ne $EtfFlowM) { $row.etf_flow_musd = [double]$EtfFlowM; $row.etf_date = $EtfDate; $row.etf_source = $EtfSource }
  $rowByDate[$d] = $row
}
$all = @($rowByDate.Values | Sort-Object date)
$final = @(); foreach ($r in $all) { $final += (Finish-Row $r $all) }

$scriptText = [IO.File]::ReadAllText($MyInvocation.MyCommand.Path, [Text.Encoding]::UTF8)
$out = [ordered]@{
  rows = $final
  meta = @(
    @{ label = 'collect.ps1'; value = $scriptText; type = 'code'; lang = 'powershell' },
    @{ label = '数据源'; value = 'Binance 现货日线/永续资金费率/OI；alternative.me 恐惧贪婪；Yahoo Finance 美元指数与纳指；ETF 净流入由每日 agent 联网检索后填入' },
    @{ label = '生成时间'; value = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
  )
}
$json = $out | ConvertTo-Json -Depth 6 -Compress
[IO.File]::WriteAllText($histPath, $json, (New-Object Text.UTF8Encoding($false)))

$last = $final[$final.Count - 1]
Write-Output ("最新: {0} 收盘 {1} 总分 {2} 动作: {3} 触发: {4} ETF: {5}" -f $last.date, $last.close, $last.score, $last.action, $(if ($last.triggers) { $last.triggers } else { '无' }), $(if ($null -ne $last.etf_flow_musd) { $last.etf_flow_musd } else { '未填' }))
Write-Output "行数: $($final.Count)  文件: $histPath"
