# 比特币每日分析 Agent + 仪表盘 · Bitcoin Daily Analysis Agent + Dashboard

[中文](#中文) · [English](#english)

> ⚠️ 本项目只做信息汇总与规则化提醒，不会登录交易所或下单，也不构成投资建议。
> This project only aggregates public data and applies fixed rules. It never logs in to an exchange or places orders, and it is not investment advice.

---

## 中文

每天自动采集比特币的 7 项关键指标，按一套写死的规则打分（−7 到 +7），得出当天的定投动作，并可选地刷新一个 Claude 仪表盘。

### 有两种用法

| 用法 | 需要什么 | 得到什么 |
|---|---|---|
| **A. 只用脚本** | Windows + PowerShell 5.1（系统自带） | 每天一行的 `data/history.json`：指标、得分、动作 |
| **B. 完整版** | 用法 A + Claude 桌面应用（需要支持 Artifacts 和定时任务的套餐） | 自动联网补 ETF 数据，并维护一个带图表的在线仪表盘 |

### 快速开始（用法 A：只用脚本）

1. 下载代码：点 GitHub 页面上的 **Code → Download ZIP** 并解压，或者：
   ```powershell
   git clone https://github.com/peiwen272727/btc-daily-dashboard.git
   cd btc-daily-dashboard
   ```
2. 回填最近 120 天的数据并查看结果：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -Backfill 120
   ```
   输出类似：`最新: 2026-12-15 收盘 44306.35 总分 0 动作: 正常定投 触发: 恐贪指数极端（6）`
3. 想每天自动运行，可以用 Windows 自带的任务计划程序（把路径换成你自己的）：
   ```powershell
   schtasks /Create /TN "BTC Daily" /SC DAILY /ST 08:15 /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\path\to\btc-daily-dashboard\collect.ps1"
   ```
   只用脚本时没有 ETF 数据，这一项会一直按 0 分计。需要的话可以手动补：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -EtfFlowM -357.6 -EtfDate 2026-12-15 -EtfSource "Farside"
   ```
   单位是百万美元，流出写负数。

### 完整版（用法 B：Claude 定时任务 + 仪表盘）

1. 先完成用法 A 的第 1、2 步。
2. **创建仪表盘**：在 Claude 桌面应用的 Code 标签里打开本仓库的文件夹，然后对 Claude 说：
   > 用 dashboard/index.html 和 dashboard/dataset.json 创建一个 Data 类型的仪表盘，上传 data/history.json 作为数据文件，然后告诉我仪表盘的 slug 和链接。
3. **创建定时任务**：在 Claude 桌面应用里打开 Scheduled，新建任务：
   - 提示词：复制 `agent/prompt.template.md`，把 `{{PROJECT_DIR}}`、`{{ARTIFACT_SLUG}}`、`{{ARTIFACT_URL}}` 换成你自己的值
   - 计划：每天 08:15（cron `15 8 * * *`，即比特币日线 UTC 0 点收盘之后；不在 UTC+8 时区请自行换算）
   - 定时任务只在应用开着、电脑醒着的时候运行，错过的会在下次打开应用时补跑

   也可以直接对 Claude 说："按 agent/prompt.template.md 帮我建一个每天 08:15 的定时任务，项目目录是 <路径>，仪表盘是 <链接>"。

### 7 项指标与打分

| # | 指标 | 数据源 | +1 | −1 |
|---|---|---|---|---|
| 1 | 价格 vs 200 日均线 | Binance 现货日线 | 高于均线 2% 以上且均线上行 | 低于均线 2% 以上且均线下行 |
| 2 | 价格 vs STH 成本（近似） | 155 日成交量加权均价 | 高于 3% 以上 | 低于 3% 以上 |
| 3 | 现货 ETF 净流入 | agent 联网检索 | > +2 亿美元 | < −2 亿美元 |
| 4 | 资金费率（日均，每 8 小时） | Binance 永续 | 0 到 0.01% | > 0.05% 或 < −0.01% |
| 5 | OI 24 小时变化 | Binance 永续 | 价格上涨且 OI 增加 2–10% | 价格横盘而 OI 增加超过 10% |
| 6 | 恐惧贪婪指数（反向） | alternative.me | < 25 | > 75 |
| 7 | 宏观 | Yahoo（美元指数、纳指） | 美元跌且纳指涨 | 美元涨且纳指跌超 1% |

**决策规则**
- 资金费率 > 0.05% 且恐贪指数 > 80 → 暂停加码，按计划分批止盈
- 总分 ≤ −3 且恐贪指数 < 20 → 可执行预设加码（定投额的 1–2 倍）
- 总分 ≥ +4 → 正常定投，不追加
- 其余 → 正常定投

**升级触发**（出现时当天做一次深度分析）：单日涨跌超过 ±8%、日线穿越 200 日均线或 STH 成本、恐贪指数低于 15 或高于 85、ETF 连续 5 次同向流动。

想改阈值或规则，直接改 `collect.ps1`。

### 项目结构

```
collect.ps1                 采集 + 打分脚本（PowerShell 5.1，无需 Python）
agent/prompt.template.md    Claude 定时任务的提示词模板
dashboard/index.html        仪表盘页面（Claude「Data」类型 artifact）
dashboard/dataset.json      仪表盘需要写入的文档结构
data/history.json           本地输出（已 gitignore）
```

### 已知局限

- **STH 成本是近似值**：真实的短期持有者成本需要链上数据（Glassnode、CryptoQuant 等），两者可能相差较大。
- **ETF 净流入经常缺失**：没有免费接口，只能靠搜索新闻，而且只采用写明日期的数字。
- **全网清算额没有纳入**：没有免费数据源。
- **OI 历史只有 30 天**：受 Binance 公开接口限制。
- **部分地区无法访问 Binance 接口**：需要自行改用其他交易所的接口。
- **中文乱码**：`collect.ps1` 必须保存为带 BOM 的 UTF-8，PowerShell 5.1 才能正确读取中文。

---

## English

Every day this collects 7 key Bitcoin indicators, scores them with fixed rules (−7 to +7), outputs the day's DCA action, and optionally refreshes a Claude dashboard. Output text in the data file is in Chinese.

### Two ways to use it

| Mode | Requirements | What you get |
|---|---|---|
| **A. Script only** | Windows + PowerShell 5.1 (built in) | `data/history.json`, one row per day with indicators, scores and action |
| **B. Full setup** | Mode A + Claude desktop app (a plan with Artifacts and scheduled tasks) | Daily web search for ETF flows, plus a hosted dashboard with charts |

### Quick start (mode A: script only)

1. Get the code: **Code → Download ZIP** on GitHub and unzip it, or:
   ```powershell
   git clone https://github.com/peiwen272727/btc-daily-dashboard.git
   cd btc-daily-dashboard
   ```
2. Backfill the last 120 days and see the result:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -Backfill 120
   ```
3. To run it daily, use Windows Task Scheduler (replace the path with yours):
   ```powershell
   schtasks /Create /TN "BTC Daily" /SC DAILY /ST 08:15 /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\path\to\btc-daily-dashboard\collect.ps1"
   ```
   In script-only mode there is no ETF data, so that indicator always scores 0. You can add a value by hand:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -EtfFlowM -357.6 -EtfDate 2026-12-15 -EtfSource "Farside"
   ```
   The unit is millions of USD; outflows are negative.

### Full setup (mode B: Claude scheduled task + dashboard)

1. Do steps 1 and 2 of mode A.
2. **Create the dashboard**: open this folder in the Claude desktop app's Code tab and ask Claude:
   > Create a Data-type dashboard from dashboard/index.html and dashboard/dataset.json, upload data/history.json as its data file, and tell me the dashboard's slug and link.
3. **Create the scheduled task**: in the Claude desktop app, open Scheduled and add a task:
   - Prompt: copy `agent/prompt.template.md` and replace `{{PROJECT_DIR}}`, `{{ARTIFACT_SLUG}}` and `{{ARTIFACT_URL}}` with your values
   - Schedule: daily at 08:15 (cron `15 8 * * *`, just after the 00:00 UTC daily close; adjust if you are not in UTC+8)
   - Scheduled tasks run only while the app is open and the computer is awake; a missed run happens the next time the app opens

### The 7 indicators

| # | Indicator | Source | +1 | −1 |
|---|---|---|---|---|
| 1 | Price vs 200-day MA | Binance spot daily | More than 2% above and MA rising | More than 2% below and MA falling |
| 2 | Price vs STH cost (proxy) | 155-day volume-weighted average price | More than 3% above | More than 3% below |
| 3 | Spot ETF net flow | Agent web search | > +$200M | < −$200M |
| 4 | Funding rate (daily average, per 8h) | Binance perpetual | 0 to 0.01% | > 0.05% or < −0.01% |
| 5 | 24h open interest change | Binance perpetual | Price up and OI +2–10% | Price flat (±2%) and OI > +10% |
| 6 | Fear & Greed Index (contrarian) | alternative.me | < 25 | > 75 |
| 7 | Macro | Yahoo (DXY, Nasdaq) | DXY down and Nasdaq up | DXY up and Nasdaq down more than 1% |

**Decision rules**
- Funding > 0.05% and Fear & Greed > 80 → pause extra buys, take profit in stages as planned
- Score ≤ −3 and Fear & Greed < 20 → extra buy allowed (1–2× the regular DCA amount)
- Score ≥ +4 → regular DCA, no extra buys
- Otherwise → regular DCA

**Escalation triggers** (do a deep review that day): daily move beyond ±8%, daily close crossing the 200-day MA or the STH cost proxy, Fear & Greed below 15 or above 85, ETF flows in the same direction 5 times in a row.

All thresholds live in `collect.ps1`.

### Project layout

```
collect.ps1                 Collection + scoring script (PowerShell 5.1, no Python)
agent/prompt.template.md    Prompt template for the Claude scheduled task
dashboard/index.html        Dashboard page (Claude "Data" artifact type)
dashboard/dataset.json      Documents the dashboard needs
data/history.json           Local output (gitignored)
```

### Known limitations

- **The STH cost is a proxy.** The real short-term holder cost basis needs on-chain data (Glassnode, CryptoQuant), and the two can differ a lot.
- **ETF flows are often missing.** There is no free API, so the agent relies on news search and only accepts figures with an explicit date.
- **Liquidations are not included.** No free source was found.
- **Open interest history covers only 30 days**, a limit of Binance's public API.
- **Binance's API is blocked in some regions.** Switch to another exchange's API if needed.
- **Garbled Chinese text**: `collect.ps1` must be saved as UTF-8 with BOM for PowerShell 5.1.

## 许可证 · License

[MIT](LICENSE)
