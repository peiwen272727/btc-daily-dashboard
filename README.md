# 比特币每日分析 Agent · Bitcoin Daily Analysis Agent

[![Live demo](https://img.shields.io/badge/Live_demo-GitHub_Pages-2f6fdb)](https://peiwen272727.github.io/btc-daily-dashboard/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE)
![Claude agent](https://img.shields.io/badge/Agent-Claude-d97757)

**一个每天自动运行的 Claude agent：采集比特币 7 项指标 → 按固定规则打分 → 给出当日定投动作 → 发布到仪表盘。**
**A Claude agent that runs every morning: it collects 7 Bitcoin indicators, scores them with fixed rules, decides the day's DCA action, and publishes a dashboard.**

### 👉 在线演示 Live demo：https://peiwen272727.github.io/btc-daily-dashboard/

打开即可查看，不需要安装或登录。数据由 agent 每天推送更新。
No install or sign-in needed. The agent pushes fresh data every day.

[![Dashboard screenshot](docs/assets/screenshot.png)](https://peiwen272727.github.io/btc-daily-dashboard/)

> ⚠️ 只读公开数据、只做规则化提醒，不登录交易所、不下单，不构成投资建议。
> Read-only public data and rule-based alerts. It never logs in to an exchange or trades. Not investment advice.

---

## 给面试官的 2 分钟导览 · 2-minute tour for reviewers

| 想看什么 What | 去哪里 Where |
|---|---|
| 实际运行效果 Working result | [在线演示 Live demo](https://peiwen272727.github.io/btc-daily-dashboard/) |
| agent 怎么工作 How the agent works | [工作原理 How it works](#how-it-works) |
| 为什么这么设计 Design decisions | [设计取舍 Design decisions](#design-decisions) |
| agent 的指令 The agent's instructions | [agent/prompt.template.md](agent/prompt.template.md) |
| 采集与打分代码 Collection & scoring | [collect.ps1](collect.ps1) |
| 输出长什么样 Sample output | [examples/](examples/) — 每日简报 + 120 天数据 |
| 每天的运行记录 Daily run history | [提交记录 Commits](https://github.com/peiwen272727/btc-daily-dashboard/commits/main)（`data: daily update …`）|

<a id="how-it-works"></a>
## 工作原理 · How it works

```mermaid
flowchart LR
    A["⏰ Claude 定时任务<br/>Scheduled task<br/>每天 08:15 UTC+8"] --> B["🤖 Claude agent"]
    B -->|"① 运行 run"| C["collect.ps1<br/>确定性采集 + 打分<br/>deterministic collect + score"]
    C --> D[("Binance<br/>alternative.me<br/>Yahoo Finance")]
    B -->|"② 网页搜索 web search"| E["ETF 净流入<br/>spot ETF flows"]
    E -->|"写明日期才采用<br/>only dated figures"| C
    C --> F["data/history.json"]
    B -->|"③ 上传 upload"| G["Claude 仪表盘<br/>private dashboard"]
    B -->|"④ git push"| H["GitHub Pages<br/>公开演示页 live demo"]
```

1. **定时触发 Schedule**：Claude 桌面应用的定时任务每天 08:15（UTC+8）启动 agent，正好在比特币日线 UTC 0 点收盘之后。
2. **确定性采集 Collect**：agent 运行 [collect.ps1](collect.ps1)，从公开接口拉取行情，计算均线、资金费率、OI 变化，并按规则打分，结果写入一行 JSON。
3. **联网补数 Research**：现货 ETF 资金流没有免费接口，由 agent 用网页搜索查找。只有来源写明交易日和数字时才采用，否则留空并在页面上标注。
4. **发布 Publish**：agent 把数据上传到作者私有的 Claude 仪表盘，同时运行 [publish-demo.ps1](publish-demo.ps1) 推送到本仓库，更新公开演示页。

<a id="design-decisions"></a>
## 设计取舍 · Design decisions

- **计算交给代码，判断交给 agent。** 均线、打分、决策规则都写在脚本里，同样的输入永远得到同样的结果，方便复查和回测。agent 只负责调度、联网检索和发布这些需要灵活处理的环节。
  *Deterministic code does the math; the agent does what needs judgment (scheduling, web research, publishing). Same input, same score.*
- **防止"编造数据"。** 网页搜索的结果只有在写明日期和数字时才采用。找不到就留空，按 0 分计，并在页面和简报里如实说明，而不是猜一个数。
  *Search results are accepted only with an explicit date and figure. Otherwise the value stays empty and is labelled as missing.*
- **近似值明确标注。** 短期持有者（STH）成本需要付费链上数据，这里用 155 日成交量加权均价代替，并在页面上注明是近似值。
  *The STH cost basis is a clearly labelled 155-day VWAP proxy, since the real metric needs paid on-chain data.*
- **安全边界。** agent 只读公开接口，不登录交易所、不下单、不转账，这些限制写在 agent 指令里。
  *The agent only reads public APIs. No exchange login, orders or transfers; this is stated in its instructions.*
- **失败如实报告。** 任何一步失败，agent 都在简报里写明是哪一步、什么错误，不上传半成品数据。演示页超过 48 小时未更新会显示提醒。
  *Any failure is reported with the step and error, and no partial data is uploaded. The demo flags data older than 48 hours.*
- **零依赖。** 只用 Windows 自带的 PowerShell 5.1，不需要 Python 或 Node；演示页是单个 HTML 文件加 d3。
  *Only built-in Windows PowerShell 5.1; the demo is one HTML file plus d3.*

## 7 项指标与决策规则 · Indicators and rules

| # | 指标 Indicator | 数据源 Source | +1 | −1 |
|---|---|---|---|---|
| 1 | 价格 vs 200 日均线 Price vs 200D MA | Binance 现货日线 | 高于均线 2%+ 且均线上行 | 低于均线 2%+ 且均线下行 |
| 2 | 价格 vs STH 成本（近似） | 155 日 VWAP | 高于 3%+ | 低于 3%+ |
| 3 | 现货 ETF 净流入 Spot ETF flow | agent 网页搜索 | > +2 亿美元 | < −2 亿美元 |
| 4 | 资金费率 Funding（日均，每 8h） | Binance 永续 | 0 到 0.01% | > 0.05% 或 < −0.01% |
| 5 | OI 24 小时变化 | Binance 永续 | 价格涨且 OI +2–10% | 价格横盘而 OI > +10% |
| 6 | 恐惧贪婪指数 Fear & Greed（反向） | alternative.me | < 25 | > 75 |
| 7 | 宏观 Macro | Yahoo（DXY、纳指） | 美元跌且纳指涨 | 美元涨且纳指跌超 1% |

**决策规则 Decision rules**
- 资金费率 > 0.05% 且恐贪 > 80 → 暂停加码，按计划分批止盈 *(pause extra buys, take profit in stages)*
- 总分 ≤ −3 且恐贪 < 20 → 可执行预设加码，定投额的 1–2 倍 *(extra buy allowed, 1–2× DCA)*
- 总分 ≥ +4 → 正常定投，不追加 *(regular DCA, no extra)*
- 其余 → 正常定投 *(regular DCA)*

**升级触发 Escalation triggers**：单日涨跌超过 ±8%、日线穿越 200 日均线或 STH 成本、恐贪低于 15 或高于 85、ETF 连续 5 次同向流动。

## 自己运行 · Run it yourself

**A. 只用脚本 Script only**（Windows，无需安装 / no install）

```powershell
git clone https://github.com/peiwen272727/btc-daily-dashboard.git
cd btc-daily-dashboard
powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -Backfill 120
```

输出示例 Example：`最新: 2026-12-15 收盘 44306.35 总分 0 动作: 正常定投 触发: 恐贪指数极端（6）`。结果在 `data/history.json`。

- 每天自动运行 Daily run：`schtasks /Create /TN "BTC Daily" /SC DAILY /ST 08:15 /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\path\to\collect.ps1"`
- 手动补 ETF Add ETF flow by hand（百万美元，流出为负 / $M, outflow negative）：`.\collect.ps1 -EtfFlowM -357.6 -EtfDate 2026-12-15 -EtfSource "Farside"`

**B. 完整 agent 版 Full agent**（需要 Claude 桌面应用，套餐支持 Artifacts 和定时任务）

1. 在 Claude 桌面应用的 Code 标签里打开本文件夹，对 Claude 说：
   > 用 dashboard/index.html 和 dashboard/dataset.json 创建一个 Data 类型的仪表盘，上传 data/history.json 作为数据文件。
2. 在 Scheduled 里新建每天 08:15 的任务（cron `15 8 * * *`），提示词用 [agent/prompt.template.md](agent/prompt.template.md)，把 `{{PROJECT_DIR}}`、`{{ARTIFACT_SLUG}}`、`{{ARTIFACT_URL}}` 换成你的值。
3. 想同步公开演示页：fork 本仓库，在仓库设置里开启 GitHub Pages（Branch `main`，文件夹 `/docs`）。

*English: open this folder in the Claude desktop app's Code tab and ask Claude to create a Data-type dashboard from `dashboard/index.html` and `dashboard/dataset.json`; then add a daily scheduled task using the prompt template. For your own public demo, fork the repo and enable GitHub Pages from `main` / `docs`.*

## 项目结构 · Layout

```
collect.ps1                 采集 + 打分 · collect + score (PowerShell 5.1)
publish-demo.ps1            推送演示数据 · push data to the demo page
agent/prompt.template.md    agent 指令模板 · agent instructions (scheduled task prompt)
dashboard/                  Claude 仪表盘页面与数据结构 · Claude dashboard page + dataset
docs/                       GitHub Pages 公开演示页 · public demo (index.html + data/)
examples/                   示例简报与数据 · sample brief and data
```

## 已知局限 · Known limitations

- **STH 成本是近似值** — 真实值需要链上数据。 *STH cost is a proxy.*
- **ETF 净流入经常缺失** — 没有免费接口，只采用写明日期的报道。 *ETF flows are often missing.*
- **未纳入全网清算额** — 没有免费数据源。 *No liquidation data.*
- **OI 历史只有 30 天** — Binance 公开接口限制。 *OI history covers 30 days.*
- **部分地区无法访问 Binance 接口。** *Binance's API is blocked in some regions (including US cloud servers).*
- **演示页依赖作者电脑每天运行** — 电脑关机时数据会暂停更新，页面会显示提醒。 *The demo updates only when the author's computer runs the agent.*
- **中文乱码** — `collect.ps1` 必须是带 BOM 的 UTF-8。 *`collect.ps1` must be UTF-8 with BOM.*

## 许可证 · License

[MIT](LICENSE)
