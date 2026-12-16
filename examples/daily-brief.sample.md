# Agent 每日简报示例 · Sample daily brief

定时任务每次运行结束时，agent 会输出一段这样的中文简报（下例基于 2026-12-15 日线的真实采集结果）。
At the end of each scheduled run the agent writes a short brief like this (based on the real 2026-12-15 data).

```
日期：2026-12-15 日线　收盘 $44,306（−3.13%）
每日总分：0（200 日均线 −1、STH 成本 −1、资金费率 +1、恐贪 +1、宏观 0、OI 0、ETF 0）
今日动作：正常定投
升级触发：恐贪指数极端（6）
ETF 净流入：未获取（搜到 −3.58 亿美元的报道，但来源未写明交易日日期，按规则不采用）
仪表盘：https://claude.ai/artifact/…（作者私有）　演示页：https://peiwen272727.github.io/btc-daily-dashboard/
```

数据行的完整字段见 [history.sample.json](history.sample.json)，每天一行，共 120 天。
See [history.sample.json](history.sample.json) for the full row format: one row per day, 120 days.
