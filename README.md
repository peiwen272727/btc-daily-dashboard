# 比特币每日分析 Agent + 仪表盘

每天自动采集比特币的 7 项关键指标，按一套写死的规则打分（−7 到 +7），得出当天的定投动作，并刷新一个 Claude 仪表盘。

> ⚠️ 本项目只做信息汇总与规则化提醒，不会登录交易所或下单，也不构成投资建议。

## 它做什么

| # | 指标 | 数据源 | +1 | −1 |
|---|---|---|---|---|
| 1 | 价格 vs 200 日均线 | Binance 现货日线 | 高于均线 2% 以上且均线上行 | 低于均线 2% 以上且均线下行 |
| 2 | 价格 vs STH 成本（近似） | 155 日成交量加权均价 | 高于 3% 以上 | 低于 3% 以上 |
| 3 | 现货 ETF 净流入 | agent 联网检索 | > +2 亿美元 | < −2 亿美元 |
| 4 | 资金费率（日均，每 8 小时） | Binance 永续 | 0 到 0.01% | > 0.05% 或 < −0.01% |
| 5 | OI 24 小时变化 | Binance 永续 | 价格上涨且 OI 增加 2–10% | 价格横盘而 OI 增加超过 10% |
| 6 | 恐惧贪婪指数（反向） | alternative.me | < 25 | > 75 |
| 7 | 宏观 | Yahoo（DXY、纳指） | 美元跌且纳指涨 | 美元涨且纳指跌超 1% |

**决策规则**
- 资金费率 > 0.05% 且恐贪指数 > 80 → 暂停加码，按计划分批止盈
- 总分 ≤ −3 且恐贪指数 < 20 → 可执行预设加码（定投额的 1–2 倍）
- 总分 ≥ +4 → 正常定投，不追加
- 其余 → 正常定投

**升级触发**（出现时当天做一次深度分析）：单日涨跌超过 ±8%、日线穿越 200 日均线或 STH 成本、恐贪指数低于 15 或高于 85、ETF 连续 5 次同向流动。

所有阈值都在 `collect.ps1` 里，想改规则就改这个文件。

## 结构

```
collect.ps1                 采集 + 打分脚本（Windows PowerShell 5.1，无需 Python）
agent/prompt.template.md    Claude 定时任务的提示词模板
dashboard/index.html        仪表盘页面（Claude「Data」类型 artifact）
dashboard/dataset.json      仪表盘需要写入的文档结构说明
data/history.json           本地输出（已 gitignore）
```

整体流程：

```
每天 08:15  Claude 定时任务
   ├─ 运行 collect.ps1  → 拉取公开行情接口，计算指标和打分 → data/history.json
   ├─ WebSearch 查上一美股交易日的 ETF 净流入 → 找到就带参数重跑 collect.ps1
   ├─ upload_asset 上传 history.json 到仪表盘
   └─ db_write 更新数据集，仪表盘自动刷新
```

## 安装

1. **克隆仓库并回填历史**
   ```powershell
   git clone <本仓库地址> btc-daily
   cd btc-daily
   powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -Backfill 120
   ```
   如果中文显示乱码，确认 `collect.ps1` 是带 BOM 的 UTF-8 文件（PowerShell 5.1 需要）。

2. **创建仪表盘**：在 Claude 里说"用 dashboard/index.html 和 dashboard/dataset.json 创建一个 Data 类型的仪表盘，并上传 data/history.json 作为数据文件"。记下新仪表盘的 slug 和链接。

3. **创建定时任务**：打开 Claude 桌面应用 → Scheduled → 新建任务。提示词使用 `agent/prompt.template.md`，把 `{{PROJECT_DIR}}`、`{{ARTIFACT_SLUG}}`、`{{ARTIFACT_URL}}` 替换成你自己的值，计划设为 `15 8 * * *`。定时任务只在应用开着、电脑醒着的时候运行，错过的会在下次打开应用时补跑。

## 手动操作

```powershell
# 采集最近一根已收盘日线
powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1

# 手动补 ETF 数据（单位百万美元，流出写负数）
powershell -NoProfile -ExecutionPolicy Bypass -File .\collect.ps1 -EtfFlowM -357.6 -EtfDate 2026-12-15 -EtfSource "Farside"
```

## 已知局限

- **STH 成本是近似值**：真实的短期持有者成本需要链上数据（Glassnode、CryptoQuant 等），这里用 155 日成交量加权均价代替，两者可能相差较大。
- **ETF 净流入经常缺失**：没有免费接口，只能靠搜索新闻，而且只采用写明日期的数字。缺失时这一项按 0 分计。
- **全网清算额没有纳入**：没有免费数据源。
- **OI 历史只有 30 天**：Binance 公开接口的限制，回填更早的日期时 OI 为空。
- **部分地区无法访问 Binance 接口**：需要自行改用其他交易所的接口。

## 许可证

[MIT](LICENSE)
