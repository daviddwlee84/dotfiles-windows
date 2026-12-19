# copilot-proxy

`copilot-proxy` 工具系列的原生 PowerShell 版本。它執行
[`@jeffreycao/copilot-api`](https://www.npmjs.com/package/@jeffreycao/copilot-api)
fork，讓 **GitHub Copilot 訂閱**可作為 **Claude Code** 與其他 Anthropic/OpenAI
相容 client 的後端。

模組部署在 `~/.config/powershell/modules/Copilot`，由 PowerShell profile 自動匯入。
需要 Bun、Node/npm 與 Copilot 訂閱。

## 指令

| 指令 | 作用 |
|---|---|
| `copilot-proxy auth` | 一次性的 GitHub device 登入（執行 `copilot-api auth login --provider copilot`；儲存但不顯示 token） |
| `copilot-proxy start` / `stop` / `restart` | 管理本機 proxy（port 4141） |
| `copilot-proxy status` | 顯示 raw served 數量與 Claude 可用性 |
| `copilot-proxy doctor [--live]` | 診斷套件、認證、proxy、catalog、roles、上游與 Codex Apps |
| `copilot-proxy logs [N]` / `logs err` / `logs shim [err]` / `logs lifecycle` | 查看proxy/shim stdout、stderr或process lifecycle log |
| `copilot-proxy shim [on\|off]` | 切換 metrics/節流 shim（port 4142；預設 on） |
| `copilot-proxy limiter [status\|set\|reset]` | 檢查或暫時調整執行中 shim 的 adaptive concurrency limit |
| `copilot-proxy stats` / `events` | 查詢本機 metrics DB，process 停止時也可使用 |
| `copilot-proxy quota` | 顯示即時帳號 / 方案 / 額度 |
| `copilot-proxy bench --model ID` | 執行有界的真實 Responses benchmark（消耗 quota） |
| `copilot-proxy whoami` | 帳號 / 方案 / 額度 |
| `copilot-proxy reinstall` | 清掉並重裝目前 selection |
| `copilot-proxy update VERSION` | stage、驗證並選取 exact 2.5.2/2.3.4/2.3.0/2.1.0，不重啟 |
| `copilot-proxy rollback` | 停機時離線還原上一版 package、selection 與 transport 設定 |
| `copilot-run <cmd...>` | 注入 proxy 環境變數後執行指令 |
| `claude-copilot [--fast]` | 開一次 Claude Code session；`--fast` 只為本 session 選 live-catalog sibling |
| `claude-copilot-once [--fast]` | 暫時釘住專案、執行一次、結束後還原 |
| `codex-copilot` / `codex-copilot-once` | 零持久化的 Codex Responses proxy session |
| `copilot-here [on\|off\|status]` | 在 `.claude/settings.local.json` 做 sticky pin |
| `copilot-model [<id>\|-l\|-L\|-c\|--auto [--why]\|--why\|--json]` | 切換、檢查或解釋完整 role profile |
| `copilot-embed [TEXT\|-]` | 透過 `/v1/embeddings` 產生向量 |
| `semsearch index \| <QUERY>` | 對本機文字做語意搜尋 |

## 快速開始

```powershell
copilot-proxy auth                 # 只需一次
copilot-proxy start
copilot-model --why              # 解釋自動選擇，不寫入
copilot-model -L                   # 查看 live tier／price／context／plan metadata
copilot-model --auto              # 從 live catalog 選模型
copilot-model -c                   # 查看 Main/Fable/Opus/Sonnet/Haiku
copilot-here on                    # 固定本專案；或用 claude-copilot-once
claude-copilot --fast             # session-only fast sibling，無法使用時警告並 fallback
codex-copilot                     # Codex；即時 OpenAI-first model selection
# 明確選擇：copilot-model gpt-6-sol；codex-copilot -m gpt-6-luna

# 單次 planning preset；Codex TUI 開啟後仍需輸入 `/plan`。
codex-copilot -c 'plan_mode_reasoning_effort="ultra"' -c 'service_tier="fast"'
claude-copilot-once --fast --permission-mode plan --settings '{"ultracode":true}'
```

Claude 指令不要再加 `--effort`：啟動時的 effort pin 會阻止 session-only
`ultracode` 生效。Codex 0.151.0 沒有啟動時指定 collaboration mode 的公開 flag，
所以套用 override 後仍需輸入 `/plan`。

沒有 `copilot-proxy/model` state 檔時，`claude-copilot`、`claude-copilot-once` 和
`copilot-run` 會在**每次啟動**時依 live catalog 選模。執行 `copilot-model <id>`
就會固定模型，即使它和 auto 當下選到的 ID 相同。既有的單行 pin（含舊版 `--auto`
存下的 ID）維持不變。要恢復持續 auto，請重新載入 profile，在**沒有專案 pin 的目錄**
執行 `copilot-model --auto`。成功選出模型後才解除全域 pin，不會存下當次的 ID。
`--why` 只預覽，`--current` 會顯示實際來源。

`copilot-here on` 儲存專案快照。在該目錄執行 `--auto` 只會刷新專案快照，
不改全域 pin。各入口仍優先採用明確指定的模型、專案 pin 或 `COPILOT_CLAUDE_MODEL`。
若 catalog 無法取得或沒有可選模型，保留既有 pin；沒有 pin 時會顯示
`auto (unresolved)`，不會改用過時的離線預設值啟動。

## Routing 原理

```text
Claude Code --Anthropic /v1/messages--> copilot-api (localhost:4141)
                                          | Claude：native Messages
                                          | GPT：Anthropic -> Responses 轉譯
                                          v
                                  GitHub Copilot API
```

預設套件是 `@jeffreycao/copilot-api@2.5.2`。GPT id 會走 Responses translation，
包括把 Claude Code 的 `output_config.effort` 轉成 `reasoning.effort`。GPT-5.6 與
Claude Code `ultracode` 需要這條路徑；舊 `1.13.14` 可能用 hard-coded fallback 蓋掉
client 指定的 effort。

套件只安裝一次到 `~/.local/share/copilot-api/pkg`。Windows 優先用 `npm.cmd`，因為它
能使用 `~/.npmrc` 裡的 Azure Artifacts credential provider；Bun 仍作為 fallback/runtime。
Ready 判定會核對已安裝 `package.json` 的 name/version、verified stamp 與可執行的 launch
path，不會只看舊目錄或 binlink。安裝失敗不能重新蓋 stamp，也不能啟動 stale package。
`COPILOT_API_PKG` 接受 registry package spec（name 或 `@scope/name` 加 optional
version/tag/range）；npm alias 與 local/git/URL spec 會在 filesystem cleanup 前拒絕。
warm start 不需要套件網路。Selection precedence 是 `COPILOT_API_PKG` → persisted
`$XDG_STATE_HOME/copilot-proxy/package.json` → 內建 2.5.2。已驗證的既有 2.1.0/2.3.0/2.3.4
install 會先寫成 persisted selection，因此套用新 module 不會暗中連網升級。

執行 `copilot-proxy update 2.5.2` 才會 stage 並驗證新 release、把舊 tree 保留成
`pkg.previous`，且不重啟目前 proxy；之後再明確 restart。2.5.2 對應 source commit
[`6c1117c`](https://github.com/caozhiyuan/copilot-api/commit/6c1117c974d9b7261fc4ab4420bfbe23ae25d4d2)
與 archive SRI
`sha512-bMVpuniekbKKq0LMtmZZJKjDVpaOODAHs19akwkP/hyGfgcx+YK0X22jfB46lQb0p9EoywDrJMyTcAfLr18jEQ==`。
2.5.2 與 2.3.4 的 19 個 runtime files 會逐一比對已審閱 archive 的 hash，正常 registry
安裝也一樣；較舊的 2.3.0/2.1.0 則保留既有 metadata/dependency 檢查。

Rollback 前先 `copilot-proxy stop`，再 `copilot-proxy rollback`。交易會還原 package、
selection，以及 backend config 原本有無 `responsesTransport`／`upstreamTransport` 與其值；
新憑證、usage DB 與其他設定都保留。新 generation 完整提交前不會丟棄上一代。
`pkg.previous/.copilot-rollback/`（rollback 後位於 `pkg/`）保留 update 當下部署中的 wrapper
與 shim；請審閱並由相符 source 另行還原部署、reload module，再 start。如果先 apply 新
dotfiles 才 update，快照已是新 wrapper，因此完整 rollout 還需保留 apply 前的部署 bundle。
舊 previous tree 沒有 transport 快照時，必須使用該手動 bundle。

公司 mirror 回 `ETARGET` 時，可能只是精確的公開版本尚未同步。刪掉仍可用的 prefix 前，
先確認 npm 實際使用的 registry：

```powershell
npm config get registry
npm view '@jeffreycao/copilot-api@2.5.2' version
# 公司政策允許直連 public npm 時，可做對照：
npm view '@jeffreycao/copilot-api@2.5.2' version --registry https://registry.npmjs.org/
```

若只有設定中的 mirror 缺少此版本，應等待／要求 mirror 同步，或以核准的 registry 執行
`copilot-proxy reinstall`。Windows module 也會自動 fallback 到 jsDelivr 上已審閱的精確版本
runtime files，逐檔核對內建 SHA-256，再只透過目前 npm registry 解析一般 dependencies。
這可處理 mirror 延遲同步，同時不放寬 pin，也不繞過核准 feed 取得 dependency tree。
不要把測過的精確 pin 改成 `latest`。

## 模型選擇與 role profile

`copilot-model --auto` 必須讀到 live `/v1/models`，並在後續 inference request
發生**之前**選好 profile。自動候選會排除 policy-disabled、picker-hidden、
embedding-only 與 `-fast` entries；raw 列表與手動選擇仍可 override。Vendor 順序是
Claude > OpenAI > Gemini > Grok > 其他。Gemini 4 優先順序為
Carbon > Neon > Hydrogen，只考慮實際可用的 ID。同一 vendor 讀 Copilot 的
`model_picker_category`（`powerful > versatile > lightweight`），只在勝出的 tier 內
比較世代。已知 id 與未知同世代 sibling 由 curated allowlist 決定；未知但更新世代的
旗艦可不等 module 更新就勝出。沒有 category metadata 時退回既有 allowlist，不會猜測。
每次 auto 都只排序該次取得的 live catalog，不受舊 state、環境變數指定的 model 或
project pin 影響；不根據舊 model 推測帳號 tier，也不比較 `billing.restricted_to`
方案集合，這些欄位僅供診斷。目前 model 仍決定 current marker 與一般 launch precedence，
啟用中的 project pin 仍決定 `--auto` 寫入的位置。

OpenAI 的世代與 capability tier 是兩個獨立維度。已知且 selectable 的 OpenAI main
優先順序是 `gpt-6-astra` > `gpt-6-sol` > `gpt-5.6-sol`；`gpt-6-luna` 保留在
lightweight／Haiku tier，不會擠掉旗艦。GitHub 已在
[2026-09-22 宣布 GPT-6 Sol 與 Luna 上線](https://github.blog/changelog/2026-09-22-openais-gpt-6-sol-and-gpt-6-luna-now-available/)。
Terra 仍為 `gpt-5.6-terra`；較低 role 的 Luna 從 selectable live entries 優先選
`gpt-6-luna`，再退到 `gpt-5.6-luna`。
`copilot-model -L` 與 `--json` 提供 live plan／policy metadata，但
`billing.restricted_to` 不能證明目前 billing target 的存取資格；若後續被 entitlement
拒絕，仍需手動改選其他 served model。下方 context／compact 數值是
**2026-09-23 live gateway snapshot**，不是對所有帳號寫死的保證。
產生的 profile 是：

| Claude Code role | Copilot model |
|---|---|
| Main / Fable / Opus | 選定 main（`gpt-6-astra` 是最佳 selectable live candidate 時即選它） |
| Sonnet | `gpt-5.6-terra` |
| Haiku / background / legacy small-fast | `gpt-6-luna`，再退到 selectable 的 `gpt-5.6-luna` |

`-l` 仍是可 pipe 的裸 id 清單。`-L` / `--details` 顯示 tier、price category、
context/output limits、reasoning 範圍、fast sibling、刊登的方案與 picker state；`*` 是目前
模型、`->` 是具權威性的 auto pick。Rows 為方便比較而按 tier／generation 分組；
顯示順序不取代 vendor／allowlist policy。`--why` 只解釋而不寫入，`--auto --why` 先解釋再寫入，
`--json` 原樣回傳 catalog。它與 shim 的 `/_shim/fast-routing`、Codex 產生在磁碟上的
model catalog 是不同資料。

若手動選另一個 OpenAI main，Main/Fable/Opus 會保留該主模型；只有 served 且 selectable
的 Terra/Luna 才會供較低 role 使用。缺少或被 policy veto 的 tier 會退回主模型，不會寫入
不存在的硬編碼 id。原生 Claude profile 也只會在每個家族中挑 selectable alternative。

`[1m]` 是只給 Claude Code 的 context 提示；helper 依 live
`max_context_window_tokens >= 1,000,000` 決定。Raw API client 必須用 plain id。離線時仍
提供手動 discovery 清單，但 `--auto` 會拒絕寫入可能過期的 pin。

Auto-compact 與完整 context 提示分開設定。Launcher 會用 live `max_prompt_tokens`
（缺少時才用 context 減 maximum output）注入 `CLAUDE_CODE_AUTO_COMPACT_WINDOW`，並保留
Claude Code 約 95% 的預設觸發比例。這可避免 client 以 1M 計算，卻超過 provider 實際
Sol／Luna 的 872k prompt ceiling。`copilot-model -c` 與 `copilot-here status` 都會顯示生效值。

**2026-09-23 live gateway snapshot** 要分開看 provider 上限與 client compaction：

| 模型 | Provider context | Prompt ceiling | Maximum output | Launcher compact budget |
|---|---:|---:|---:|---:|
| `gpt-6-astra` | 1,050,000 | 1,050,000 | 128,000 | 735,000（70%） |
| `gpt-6-sol` | 1,000,000 | 872,000 | 128,000 | 872,000 |
| `gpt-6-luna` | 1,000,000 | 872,000 | 128,000 | 872,000 |

明確的 live `max_prompt_tokens` 優先，即使它不等於 context 減 maximum output；只有
缺少 prompt 欄位時才做減法。`[1m]` 仍只給 Claude Code 作為顯示／context 提示，raw API
ID 不帶此後綴。Sol／Luna **不套用** Astra 的 70% 實驗設定。

`gpt-6-astra`、帶小版本號的型號（例如 `gpt-6.3-astra[1m]`）及各自的 `-fast` 版本都套用同一規則。
啟動器先計算 `floor(live prompt ceiling × COPILOT_ASTRA_COMPACT_RATIO)`，
再套用 Claude 的 1,000,000-token 上限。以預設比例 `0.70` 計算，輸入上限為 1,050,000 時，
壓縮視窗為 735,000。比例須滿足 `0 < ratio <= 1`，設為 `1` 可恢復完整 prompt budget。
Claude 保留 100,000-token 下限，Codex 的結果須為正數。這是減少大型 compact 上傳的
保守設定，尚不能宣稱修復遠端 body-read 408。有效的明確
`CLAUDE_CODE_AUTO_COMPACT_WINDOW` 與 `-c model_auto_compact_token_limit=...`
仍優先，但 Codex 仍會套用自身的 compact 上限。

配合 provider 專用 descriptor，**Codex 0.156.1** 以 context 的 95% 計算 usable input，
並以完整 context 的 90% 限制 auto-compact：

| 模型 | Codex usable context | 實際 Codex auto-compact trigger |
|---|---:|---:|
| `gpt-6-astra` | 997,500 | 735,000 |
| `gpt-6-sol` / `gpt-6-luna` | 950,000 | 872,000 |

Trigger 是 `min(launcher compact budget, 90% × context)`，不是把已打折的 usable
context 再乘 90%。計算依據見 Codex 的
[model 計算實作](https://github.com/openai/codex/blob/rust-v0.156.1/codex-rs/protocol/src/openai_models.rs#L513-L535)。
Claude 另把注入的 budget 乘上自身約 95% 的門檻（Astra 約 698,250，Sol／Luna 約
828,400）。換模型後請刷新 managed pin 並重新啟動 wrapper；session 內切換不會重算
啟動時的 override。既有安全 pin 與 active session history 不會被改寫，這些設定也不改
VS Code 的 context picker。

PowerShell 覆寫範例：`$env:COPILOT_ASTRA_COMPACT_RATIO='0.70'`。

### Selection、retry 與 failover 是不同概念

- **Catalog auto-selection** 會在 launch/inference 前排序 eligible models：
  全域 `copilot-model --auto` 讓 Claude Code 每次啟動都重選，而 `codex-copilot` 為該次啟動選一個
  model。這裡 ranking 中的「fallback」只代表下一個 catalog candidate，不代表失敗後重播。
- **Same-model transport retry** 是 shim 在尚未把 upstream output 暴露給 client 前，遇到
  eligible transient failure 時，以相同 `model` 重送同一份 buffered request。
- **Request-time cross-model failover** 則是把同一個失敗的 logical request 改送另一個
  model。目前 proxy **沒有**實作此行為；inference 失敗不會改寫 persisted profile，也不會
  靜默切換模型。

`copilot-run` 與 `copilot-here on` 會注入同一組變數：

```text
ANTHROPIC_MODEL
ANTHROPIC_DEFAULT_FABLE_MODEL
ANTHROPIC_DEFAULT_OPUS_MODEL
ANTHROPIC_DEFAULT_SONNET_MODEL
ANTHROPIC_DEFAULT_HAIKU_MODEL
ANTHROPIC_SMALL_FAST_MODEL
CLAUDE_CODE_AUTO_COMPACT_WINDOW
```

刻意不設定 `CLAUDE_CODE_SUBAGENT_MODEL`，讓 workflow/frontmatter routing 保持最高優先。
切換 profile 後需重開 Claude Code。
Helper 也刻意不設定 `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`；只有想更早 compact 時才自行設定。
Live metadata 不可用時，相同模型的離線 pin 會保留 last-known ceiling 並警告；離線換模型則
移除舊 ceiling，避免套到錯的模型。

## Claude Code 功能相容性

關鍵分界是本機編排與 Anthropic cloud service：

| 功能 | 透過 Copilot + GPT | 說明 |
|---|---|---|
| CLI、tools、hooks、skills、memory、plugins、MCP、checkpoints、sandboxing | 可以 | 都是本機功能；GPT 收到轉譯後的 prompt/tool schema，行為可能不同。 |
| subagents、dynamic workflows | 可以 | 提供 role variables，但不蓋掉 workflow-specific subagent routing。見 [workflows](https://code.claude.com/docs/en/workflows)。 |
| `ultracode` | 2.3.4 可以 | 它是 xhigh effort + dynamic workflows，不是獨立模型。 |
| thinking/reasoning | 轉譯後可用 | GPT 使用 Responses reasoning，不是 Anthropic-native thinking semantics。 |
| Fast inference | catalog 有提供時可用 | Codex `/fast` 轉成 Copilot 的獨立 `-fast` sibling；Claude Code 使用 `claude-copilot --fast`。沒有 sibling 時會警告並退回 standard。 |
| Web Search、auto mode、MCP tool search | 依 provider | 取決於 Copilot endpoint 與 gateway translation。 |
| Ultrareview、Remote Control、Chrome、cloud Code Review、routines、web/mobile/Slack session | 不可以 | 需要 Claude.ai auth/cloud identity，local gateway 無法提供。 |

官方參考：[feature availability](https://code.claude.com/docs/en/feature-availability)、
[model configuration](https://code.claude.com/docs/en/model-config)、
[gateway protocol](https://code.claude.com/docs/en/llm-gateway-protocol)、
[Ultrareview](https://code.claude.com/docs/en/ultrareview)。

### Fast routing

OpenAI Responses API 以 `service_tier="fast"`（歷史上也用 `priority`）表示 Fast Mode，
但目前釘選的 Copilot fork 會移除這個欄位；GitHub Copilot 則把 fast inference advertise
成另一個 model id。共用 shim 每五分鐘 refresh `/v1/models`，由 eligible model 推導
`<standard>` → `<standard>-fast` pair，把 Codex `/fast` request 改寫到 sibling，再於轉送前
移除不支援的 tier。參考 OpenAI
[Fast Mode guide](https://developers.openai.com/api/docs/guides/fast-mode)。

Claude Code 原生 `/fast` 無法經這個 custom Anthropic gateway 使用；
`claude-copilot --fast` 會讀相同 routing map，並加上 session-only `--model` override。
Discovery 失敗時保留 last-good map；沒有 eligible sibling 時會警告並退回 standard。
Status 與 doctor 會顯示 routing state。關閉 shim 也會關閉這項轉譯，且不會自動送出會
消耗 quota 的 inference probe。

## 網路、entitlement 與診斷

- `COPILOT_HTTP_PROXY=auto` 會讀 Windows System Proxy 或明確的 proxy env，僅注入 child
  process 並帶 `--proxy-env`。Node 自己不會讀 WinINET system setting。
- Proxy 會定期刷新 model cache；restart 會強制立即刷新。`COPILOT_PROXY_START_TIMEOUT`
  預設 45 秒，因為 Clash/mihomo hop 可能讓首次 refresh 超過舊版的 20 秒。
- GitHub 會依帳號、組織政策、rollout 與 egress 改變 catalog。`/v1/models` 裡的 Claude
  ID 因此只是**被刊登的 alias**，不代表 inference 已獲授權。沒有 Claude ID 不等於
  proxy 壞掉；要恢復全域 auto 或刷新專案 pin 時，執行
  `copilot-model --auto`。這是 pre-request catalog selection，不是 failed-request replay。
- `copilot-proxy doctor` 會比較 direct/proxied upstream catalog、驗證 main 與所有 role
  aliases，並找出 stale local pin。`--live` 也會比較遠端 ChatGPT `codex_apps`
  的 direct/proxied reachability，再對實際設定的 main model 送一個真實請求；只有該 pin
  不在 catalog 時才改用清楚標記的 catalog fallback。它不會失敗後再試另一個 model。
  只有 inference request 消耗 quota；timeout 與 TLS failure 會分開報告。
- HTTP 402 `billing_not_configured` 是 account-wide、不可 retry 的設定問題。請到
  <https://github.com/settings/copilot/features> 的 **Usage billed to** 選擇 organization
  或 enterprise。換 model、執行 `copilot-model --auto` 或切換 shim 都修不了這個帳號設定。
- `copilot-here` 只寫入 gitignored `.claude/settings.local.json`，不碰 committed project
  settings；`off` 只移除 helper 擁有的 env keys，保留其他設定。
- `claude-copilot` / `claude-copilot-once` 保留 Windows port 的 trusted
  `--dangerously-skip-permissions` 與 optional SpecStory 行為。Raw path 會讓明確 permission mode 優先；SpecStory path 的明確 mode 會取代 repo seeded
  bypass。自訂 `claude_cmd` 不會被重寫：沒有 alternate mode 時 wrapper 會在後面追加預設
  bypass；custom command 內既有 permission flags 由該 command 自行負責。走 SpecStory 時會先
  解析 project/user `claude_cmd` 作為 base、逐一 quote 使用者參數，並一律把完整 command 交給
  `specstory run claude -c`（包含零參數 session）。只建立一次的
  `~/.specstory/cli/config.toml` 仍由使用者擁有；直接執行 `specstory run claude` 仍遵循該
  user/project config。純 `claude` 不受影響。
- **Managed client 對啟用中的 shim 一律 fail closed。** `copilot-run`、
  `claude-copilot*` 與 `codex-copilot*` 全部經過 `Assert-CopilotShim`；shim 已啟用但起不來時
  它們會直接放棄，而不是默默退回 `localhost:4141`。繞過 shim 會同時失去 SSE keepalive
  **與** Responses tool-description 正規化，所以那種靜默 fallback 等於把一個已記錄在案的
  `400` 重新放回來，而且哪裡都不會有訊息。`copilot-proxy shim off` 是唯一刻意的 direct-mode 路徑。
- **Identity 只接受 `/_shim/health`；ownership 仍由 OS 判定。**
  `Test-CopilotShimAlive` 要求該 endpoint 回 `{ok:true}`；`Start-CopilotShim` 另以
  `Get-NetTCPConnection` + `Win32_Process` 判斷 port owner，只回收 stale 的
  `copilot-throttle-shim.js`，其他 process 會具名拒絕。required spawn 失敗也會 reap；不要用
  generic `/v1/models` 回應推論 identity。詳見
  [pitfalls/copilot-proxy-shim-port-held-by-another-process.md](https://github.com/daviddwlee84/windows-dotfiles/blob/main/pitfalls/copilot-proxy-shim-port-held-by-another-process.md)。
- Metrics/throttle shim 與 Unix byte-for-byte 相同。它從 live catalog 推導 Fast route，
  在 output 前最多以相同 buffered request/model 重播一次：完整讀完的 500/502/503、
  可辨識巢狀 `408 user_request_timeout`、429 或明確分類為 throttle 的 403。
  `Retry-After` 會被遵守；超過 300 秒的等待直接回 error，不會縮短 provider 指定的時間。
  未知 408、504、permission 403、400/401/402 與 policy 422 都只通過一次。
  本地 watchdog、backend socket 斷線或 error-body 讀取卡住則標為 unknown，不重播。
  Queue/backoff 取消會立即釋放；dispatch 後取消會繼續 drain backend 並保留 admission。
  Shim watchdog 為 330 秒，晚於 backend 的 300 秒 headers/inactivity deadline；它們都
  不是整個 generation 的時間上限，不相容的 override 會被診斷。
- `422 cyber_policy` 是 provider 的內容政策判定；shim 不 retry、不改寫，也不嘗試繞過。
- Admission 從 `COPILOT_SHIM_MIN=4` 起步，只在持續且乾淨的queue pressure下往
  `COPILOT_SHIM_MAX=8` 增加；403/429 會立刻降回floor並cooldown五分鐘。
  `copilot-proxy limiter status`、`limiter set --min 4 --max 8 --limit 6`、`limiter reset`
  只改目前process；要持久化range，請在restart前設定 `COPILOT_SHIM_MIN/MAX`。
- Bun 1.3.14 尚未包含stream-body/peer-abort上游修復 `80729349` 與 `3da09633`。Server會安裝
  compatibility rejection guard、吸收同步與非同步 cancellation failure，並讓SQLite metrics
  write保持best-effort，避免單一Codex stream斷線就終止整個4142 process。
- `stream:true` 經 grace period 後會收到 keepalive comment；成功 body 必須是 SSE，late
  failure 依 endpoint 送 Anthropic `error` 或 Responses `response.failed`。關掉 ping 不會
  關掉 stall watchdog。Timing/token rows 位於 `$XDG_STATE_HOME/copilot-proxy/metrics.sqlite`
  與 `$COPILOT_API_HOME/copilot-api.sqlite`（API home 預設 `~/.local/share/copilot-api`），
  可用 `COPILOT_SHIM_METRICS_DB`／`COPILOT_API_SQLITE_DB_PATH` 明確覆寫；`stats`/`events`
  可離線讀取。`bench` 限制 1–10 runs、32–2048 max output、concurrency 1–4，但仍消耗 quota。
  Responses 只有 `response.completed` 才算成功；failed/incomplete/缺少 terminal 不會因
  HTTP200 而算成功。Metrics 只記 kind/size、attempts、timeout owner 與 drain outcome，
  不記 request/response body 或憑證。

共用 shim 只監聽 IPv4 loopback，因此 Windows 的 health check、watcher 與新啟動的 managed
client 使用 `http://127.0.0.1:4142`（或 `COPILOT_SHIM_PORT` 指定的 port）。`localhost`
可能先嘗試 IPv6，超過兩秒 health timeout，導致 Bun 已在監聽卻被誤報為
`shim did not come up`。Apply module 並 reload shell；既有 client 與 project pin 需刻意
重新啟動／refresh 才會換 URL。不要為此停用 shim 或擴大監聽範圍。

狀態放在 `~/.local/state/copilot-proxy/`；device login 會把 GitHub token 存在
`~/.local/share/copilot-api/github_token`，預設不印出內容。Detached watcher 會把spawn、ready、
startup failure、exit code、package/version/PID/port，以及deliberate或unexpected shutdown
append到`lifecycle.jsonl`。舊 backend 的 shim 曾經ready後意外退出時，最多會在1s/5s/30s後重啟三次，而且僅限
shim仍啟用、4141健康且4142仍down；穩定運行五分鐘會重置budget。Startup failure與deliberate
stop不會重啟，watcher也不會重啟4141或fail open。Recovery另記錄`restart_scheduled`、
`restart_succeeded`、`restart_failed`、`restart_suppressed`、`restart_exhausted`。

Backend 2.5.2 以上（或版本無法確認）若已 ready 的 shim crash，watcher 會記錄
`recovery_required`，不自動只重啟 shim，因為 backend 可能仍在執行工作。共用 shim 會在
metrics DB 旁保存 admission barrier（`metrics.sqlite.admission.json`）；孤立或損毀的
barrier 會阻擋新 inference，health 仍可查。先檢查 active／draining／unknown，再做受控的
`copilot-proxy restart` 同時重啟兩個 process；只有確認兩者已停止才清除 barrier，停機失敗
或只重啟 shim 都會保留它。Wrapper 不會自動重啟 backend。
Admission 隔離表示後端執行狀態未知，不代表 GitHub 憑證過期。`status` 不送請求，
會顯示 admission 與最近的推理認證證據；`doctor --live` 只送一次請求，
可區分隔離、短效 IDE token 過期、與儲存憑證遭拒。只有最後一種需要
`copilot-proxy auth`。Codex 的通用「high demand」訊息可能伴隨本機隔離 503。
部分容量為 unknown 時仍可能接受請求（`admission_available=true`）；status／doctor
會顯示 degraded，提示受控重啟以回收容量。`408 user_request_timeout` 是上游讀取
request body 逾時；重啟成功不代表上傳問題已解決。

用`copilot-proxy logs lifecycle`查看journal；request-level attempts與stream failure仍由
`stats`/`events`查詢。Proxy與shim的stdout/stderr各自保留三代；即使stdout存在，`logs err`與
`logs shim err`仍可直接查看stderr。套用新的shim檔不會reload已在記憶體中的Bun process；等
active turn結束後仍需明確restart。

## Codex 走 gateway

`codex-copilot` 與完全相同的 `codex-copilot-once` alias 會啟動本機
gateway/shim，並用本次啟動的 Codex `-c` overrides 傳入 `copilot_api`
Responses provider。該 provider 自行提供 authentication，因此 launcher 不要求
Codex/ChatGPT login；既有 login 也不會被移除或改寫。它們不改 user/project Codex
config，所以 plain `codex` 不受影響。明確 `-m` / `--model` 永遠優先；否則從即時 catalog 依序選
使用同一套 tier-aware policy，依 OpenAI/Codex-first 順序挑選，再退到 Claude、grok、
Gemini 與其他 chat model；automatic selection 會排除 policy-disabled、picker-hidden、
embedding-only 與 `-fast` main candidates。此選擇不受舊 model state 或 Claude project
pin 影響，raw model id 與 context/prompt limits 皆來自同一份 catalog snapshot，且不會
持久化該次選擇。

- Launcher 以已安裝 Codex 的 `codex debug models --bundled` descriptor 與同一份
  live Copilot snapshot 產生 provider 專用 `model_catalog_json`。只對精確相符的 model ID
  把 `context_window` 與 `max_context_window` 更新為 live context；reasoning、tools、
  prompts 及其他 metadata 全部保留 bundled 值。單傳 `-c model_context_window=...`
  不夠，Codex 仍會以 descriptor 的 `max_context_window` 夾住它。
- 快取位於 `$XDG_CACHE_HOME/copilot-proxy/codex-models/`（預設
  `~/.cache/copilot-proxy/codex-models/`），key 包含 Codex 版本、cache schema 與 canonical
  live model-to-context map 的 hash；JSON 驗證後才原子發布。Prompt/output limits 不參與
  此 cache key，因為每次啟動都會重算 compact override；provider 共用的
  `~/.codex/models_cache.json` 不會被修改。
- 呼叫者明確傳入 `-c model_catalog_json=...` 時跳過 managed catalog 產生，由呼叫者負責
  該 catalog 的 descriptor 與上限。否則選 `gpt-6-sol` 或 `gpt-6-luna` 卻沒有精確的
  bundled descriptor 時，launcher 會停止並提示升級至
  [Codex 0.156.1 以上](https://github.com/openai/codex/releases/tag/rust-v0.156.1)，不會複製
  其他模型的 reasoning/tool metadata。詳見
  [context 被夾住的調查](https://github.com/daviddwlee84/dotfiles/blob/main/pitfalls/codex-copilot-context-window-clamped.md)。

Codex 使用啟用中的 `127.0.0.1:4142` shim；明確 `copilot-proxy shim off` 則直連 backend。
有 shim 時 Codex request／stream retries 預設 `0/0`，由 shim 負責 replay；direct mode
保留 `3/1`。後方明確 `-c` 在直接與 SpecStory launch 都優先。
這一層除了限流，也會正規化 Codex `mcp_list_tools` Responses item 裡的空白
description。MCP server 與原生 Codex path 可以省略描述，但 GitHub Copilot 會以
`Invalid 'input[0].tools[0].description': empty string` 拒絕請求。shim 只補這些
tool definition 欄位，不改 prompt、schema 或 tool name。
目前 Codex 會以 zstd 壓縮這些請求；shim 只解壓需要修補的 Responses body，改以
普通 JSON 轉送，並移除已不適用的 `content-encoding` header。不需要 tool-description
修補的 zstd body 對 stream classifier 仍是不透明資料，因此會走 transparent、沒有
pre-header keepalive 的路徑；same-model transport retry 仍會套用。

這是與 Claude Code `copilot-model --auto` 分開的 picker：後者保持
Claude-first，只有 Codex launcher 是 OpenAI-first。

有安裝 SpecStory 時自動整合。啟動 watcher 前，wrapper 會在 `CODEX_HOME`（或
`~/.codex`）下建立 `sessions` 目錄；若初始化失敗，會在啟動任一 child process 前以
明確錯誤停止。Wrapper 會保留生效的 `codex_cmd`（project config > user config > 裸
`codex`），再附加 provider/model/user arguments；`--no-specstory` 直接執行 Codex。
SpecStory 自身的 sync policy 仍會套用；自動整合可能把 session history 上傳到
SpecStory Cloud，並更新 project 的 `.specstory/statistics.json`。Claude/Gemini fallback
經 Responses Lite，不支援
Responses `tool_search`，因此 native Responses OpenAI models 排在 Anthropic 前。
Launcher 也會啟用 gateway-backed remote compaction，並排除依賴不可用
`tool_search` 的 `mcp__codex_apps__sites` namespace；後續明確傳入的 `-c`
仍可在單次呼叫覆寫這兩項。

`codex_apps` 本身不是 localhost service，也不是 Apple-Silicon-only Codex Desktop
bridge；它是 `https://chatgpt.com/backend-api/wham/apps` 的遠端 MCP。因此即使
`127.0.0.1:4142` inference 正常，它仍可能啟動失敗。保留 Apps 啟用，並以
`copilot-proxy doctor --live` 獨立診斷這條路由。

刻意不做 Codex 版 `copilot-here`：project `.codex/config.toml` 不能覆寫 provider
definition、provider selection 或 auth metadata。顯式 launcher 能提供 project/session
scope，同時不改 user-wide default。

### 實驗性 direct 設定

Direct `model_providers.copilot-enterprise` 範例只記錄在 macOS/Linux 完整指南，
不會安裝。它不是 localhost proxy 路徑，而且貼文中的 `gh auth token` flow 不具可攜性：
本次 EMU 帳號實測回 `421`/`403`；`copilot-proxy auth` 保存的 credential 加正常短效
Copilot token exchange 則可用。因此正式 launcher 使用已認證的本機 gateway。

### 登入代理疑難排解

`copilot-proxy auth` 會將 `COPILOT_HTTP_PROXY` 套用至登入程序。Fork 的
`--proxy-env` 只支援 `start`，因此登入使用 Node preload 載入已安裝套件的
Undici proxy dispatcher。登入成功或失敗都會還原環境變數。更新 token 時出現
`Bad credentials` 需要重新進行裝置登入；重啟無法修復被拒絕的 GitHub 憑證。
使用 `copilot-proxy logs err` 查看啟動錯誤。
