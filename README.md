# 比特币每日分析 Agent · Bitcoin Daily Analysis Agent

[![Live demo](https://img.shields.io/badge/Live_demo-GitHub_Pages-2f6fdb)](https://peiwen272727.github.io/btc-daily-dashboard/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE)
![Claude agent](https://img.shields.io/badge/Agent-Claude-d97757)

**一个每天自动运行的 Claude agent：采集比特币 7 项指标 → 按固定规则打分 → 给出当日定投动作 → 发布到仪表盘。**
**A Claude agent that runs every morning: it collects 7 Bitcoin indicators, scores them with fixed rules, decides the day's DCA action, and publishes a dashboard.**

### 👉 在线演示 Live demo：https://peiwen272727.github.io/btc-daily-dashboard/

打开即可查看，不需要安装或登录。数据由云端定时任务（GitHub Actions）每天 08:10（UTC+8）更新，同时把简报发送到企业微信群。
No install or sign-in needed. A cloud job (GitHub Actions) refreshes the data daily at 00:10 UTC and posts the brief to a WeCom group.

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
| 云端定时工作流 Cloud workflow | [.github/workflows/daily.yml](.github/workflows/daily.yml) · [运行记录 Runs](https://github.com/peiwen272727/btc-daily-dashboard/actions/workflows/daily.yml) |
| 每天的数据提交 Daily data commits | [提交记录 Commits](https://github.com/peiwen272727/btc-daily-dashboard/commits/main)（`data: daily update …`）|

<a id="how-it-works"></a>
## 工作原理 · How it works

两条流水线共用同一个打分脚本 · Two pipelines share one scoring script:

```mermaid
flowchart LR
    subgraph Cloud["☁️ 云端 · GitHub Actions（每天 00:10 UTC）"]
        A["daily.yml"] -->|"① 定点抓取 fetch"| C1["collect.ps1 -Source okx"]
        C1 --> D1[("OKX · alternative.me<br/>Yahoo Finance")]
        C1 -->|"② commit"| H["GitHub Pages<br/>公开演示页 live demo"]
        C1 -->|"③ notify-wecom.ps1"| W["💬 企业微信群<br/>WeCom group brief"]
    end
    subgraph Local["💻 本机 · Claude agent（每天 08:15 UTC+8）"]
        B["🤖 Claude 定时任务"] -->|"运行 run"| C2["collect.ps1 -Source auto"]
        C2 --> D2[("Binance → OKX 自动切换")]
        B -->|"网页搜索 web search"| E["ETF 净流入<br/>only dated figures"]
        E --> C2
        B -->|"上传 upload"| G["Claude 私有仪表盘"]
    end
```

**云端流水线 Cloud pipeline**（团队日常使用 · for the team）
1. **定点定时抓取**：[daily.yml](.github/workflows/daily.yml) 每天 00:10 UTC（北京时间 08:10，比特币日线收盘后）在 GitHub 的服务器上运行，不依赖任何个人电脑。
2. **确定性打分**：运行 [collect.ps1](collect.ps1) 从 OKX、alternative.me、Yahoo 拉取数据。GitHub 的美国服务器访问不了 Binance，所以云端固定使用 OKX。
3. **发布**：结果提交到 `docs/data/history.json`，公开演示页随之更新；[notify-wecom.ps1](notify-wecom.ps1) 把简报发到企业微信群。任何一步失败，都会往群里发一条带运行日志链接的告警。

**本机 agent 流水线 Local agent pipeline**（带 LLM 联网补数 · with LLM research）
1. Claude 桌面应用的定时任务每天 08:15 启动 agent，先运行同一个 [collect.ps1](collect.ps1)，行情优先用 Binance，失败时自动切到 OKX。
2. 现货 ETF 资金流没有免费接口，由 agent 用网页搜索查找。只有来源写明交易日和数字时才采用，否则留空并标注。
3. agent 把结果上传到作者私有的 Claude 仪表盘。指令见 [agent/prompt.template.md](agent/prompt.template.md)。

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

**B. 云端 + 企业微信群简报 Cloud + WeCom brief**（推荐团队使用，免费 · recommended for teams, free）

1. Fork 本仓库，在 Settings → Pages 里开启 GitHub Pages（Branch `main`，文件夹 `/docs`）。
2. 在企业微信群里点右上角 **…** → **添加群机器人** → **新创建一个机器人**，复制它的 Webhook 地址。
3. 在仓库 **Settings → Secrets and variables → Actions → New repository secret** 里新建密钥，名称填 `WECOM_WEBHOOK_URL`，值粘贴上一步的地址。也可以用命令行（运行后按提示粘贴）：
   ```powershell
   gh secret set WECOM_WEBHOOK_URL --repo <你的用户名>/btc-daily-dashboard
   ```
4. 打开 **Actions → Daily BTC brief → Run workflow** 手动跑一次，群里收到简报就配置好了。之后每天 00:10 UTC 自动运行；没设密钥时只更新演示页，不发消息。

*English: fork, enable Pages (`main` / `docs`), create a WeCom group bot, save its webhook as the `WECOM_WEBHOOK_URL` Actions secret, then run "Daily BTC brief" once from the Actions tab.*

**C. 完整 agent 版 Full agent**（需要 Claude 桌面应用，套餐支持 Artifacts 和定时任务）

1. 在 Claude 桌面应用的 Code 标签里打开本文件夹，对 Claude 说：
   > 用 dashboard/index.html 和 dashboard/dataset.json 创建一个 Data 类型的仪表盘，上传 data/history.json 作为数据文件。
2. 在 Scheduled 里新建每天 08:15 的任务（cron `15 8 * * *`），提示词用 [agent/prompt.template.md](agent/prompt.template.md)，把 `{{PROJECT_DIR}}`、`{{ARTIFACT_SLUG}}`、`{{ARTIFACT_URL}}` 换成你的值。

*English: open this folder in the Claude desktop app's Code tab and ask Claude to create a Data-type dashboard from `dashboard/index.html` and `dashboard/dataset.json`; then add a daily scheduled task using the prompt template.*

## 项目结构 · Layout

```
collect.ps1                 采集 + 打分 · collect + score (PowerShell 5.1; -Source auto|binance|okx)
notify-wecom.ps1            生成简报并发到企业微信群 · build brief, post to WeCom
.github/workflows/          云端定时任务 · daily.yml (cloud job) + probe-sources.yml (source check)
publish-demo.ps1            手动推送演示数据（可选）· manual demo data push (optional)
agent/prompt.template.md    agent 指令模板 · agent instructions (scheduled task prompt)
dashboard/                  Claude 仪表盘页面与数据结构 · Claude dashboard page + dataset
docs/                       GitHub Pages 公开演示页 · public demo (index.html + data/)
examples/                   示例简报与数据 · sample brief and data
```

## 已知局限 · Known limitations

- **STH 成本是近似值** — 真实值需要链上数据。 *STH cost is a proxy.*
- **ETF 净流入经常缺失** — 没有免费接口，只采用写明日期的报道。 *ETF flows are often missing.*
- **未纳入全网清算额** — 没有免费数据源。 *No liquidation data.*
- **云端版没有 ETF 数据** — 云端只跑确定性脚本，不调用 LLM 联网检索；接入付费 ETF 接口后可补上。 *The cloud job has no ETF data unless a paid API is added.*
- **云端和本机的行情源不同** — 云端用 OKX，本机优先 Binance，资金费率和 OI 数值会有差异，每行数据的 `market_source` 字段记录了来源。 *Cloud uses OKX, local prefers Binance; each row records `market_source`.*
- **OI 历史只有 30 天左右** — 交易所公开接口限制。 *OI history is short (exchange API limits).*
- **GitHub 定时任务可能延迟** — 高峰期 Actions 的 schedule 会晚几分钟到几十分钟触发。 *GitHub's scheduled runs can be delayed.*
- **中文乱码** — `collect.ps1` 必须是带 BOM 的 UTF-8。 *`collect.ps1` must be UTF-8 with BOM.*

## 许可证 · License

[MIT](LICENSE)
