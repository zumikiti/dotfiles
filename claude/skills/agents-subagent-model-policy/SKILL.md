---
name: agents-subagent-model-policy
description: opencode と piagentcode のサブエージェント（Agentツール・Workflow）を起動する際のモデル選択方針。opencode では用途に応じたエージェントを選択し、pi では agent 定義の model で選ぶ。
---

# サブエージェントのモデル使い分け方針（opencode / piagentcode）

ツールごとにモデルの指定方法が異なるので、以下の書き分けに従うこと。

- **opencode**: `task` ツールに `model` パラメータは無い。用途に応じて `subagent_type` を選ぶ。実モデルは `opencode/agents/*.md`（配置先 `~/.config/opencode/agents/`）の frontmatter `model:` で固定。トップレベルの `model` / `small_model`（`opencode.json`）はデフォルト・軽量タスクに効く。
- **pi agent code**: `subagent` ツールに `model` パラメータは無い。実モデルは `~/.pi/agent/agents/*.md` の frontmatter `model:` で決まり、`model:` を省いた定義は親セッションのモデル・thinking level を継承する。つまり「どの agent 定義を選ぶか」でモデルを決める（`model:` が現在の provider で使えるか確認する）。
- **pi の agent 定義（役割 → 定義）**: 実装・修正 = `worker-pi`、レビュー（通常）= `reviewer-pi`、レビュー（セキュリティ・判断系）= `reviewer-deepseek`、レビュー（別系統・A/B、明示時のみ）= `reviewer-muse`、コミット・短縮の起草 = `summarizer-pi`。`reviewer` / `planner` / `scout` / `worker` は `claude-*` 固定で、認証の無い provider を指すため起動に失敗する。その環境で使える定義を選ぶ。

  | 役割 | agent | model |
  |---|---|---|
  | 実装・修正 | `worker-pi` | `openrouter/deepseek/deepseek-v4.1-flash-1214` |
  | レビュー（セキュリティ以外） | `reviewer-pi` | `openrouter/tencent/hy4.1-flash` |
  | レビュー（セキュリティ・判断系） | `reviewer-deepseek` | `openrouter/deepseek/deepseek-v4.1-flash-1214` |
  | レビュー（別系統・A/B、明示時のみ） | `reviewer-muse` | `openrouter/meta/muse-ember-1.1` |
  | コミット・短縮の起草 | `summarizer-pi` | `openrouter/tencent/hy4.1-flash` |

- **無印 DeepSeek に注意**: `openrouter/deepseek/deepseek-v4.1-flash`（無印）は 2026-09-10 ビルドの別モデルで、`-1214` より単価が高い（$0.05/$0.24 vs $0.03/$0.19）。pi の agent 定義・CLI 指定とも必ず `openrouter/deepseek/deepseek-v4.1-flash-1214` を使い、説明文の「DeepSeek V4.1 Flash」からモデル ID を推測しない。

> このスキルは opencode / piagentcode 向け。Claude Code 専用の `subagent-model-policy` とは別物（AGENTS.md の「Claude-Only Skillsはロード禁止」条項に従う）。表の構成を変える場合は両スキルを横並びで更新すること。

## 用途別ローカルモデル（oxlm / M4 Pro MLX, 48GB）

ローカルLLM（oxlm）は M4 Pro 48GB の MLX サーバ（opencode からは `oxlm/` プレフィックスで参照）。用途ごとに以下を割り当てる。

| タスク種類 | 推奨モデル（接頭辞なしは oxlm/） | 備考 |
|---|---|---|
| コーディング・実装 | `Qwen3-Coder-30B-A3B-Instruct-4bit-dwq-v2`（ローカル）/ `openrouter/deepseek/deepseek-v4.1-flash-1214`（クラウド） | pi の既定は安価なクラウドの `worker-pi`。オフライン・無料に寄せる場合はローカル |
| 計画・設計・推論 | `Qwen3.8-27B-4bit`（思考ON） | opencode は `chat_template_kwargs.enable_thinking:true` 経由、pi は `:<level>`（off=即答）で切替。dense の思考は~7 tok/s |
| 軽量・要約・分類 | `gemma-4-31b-it-4bit` | `small_model` 相当。要約・訂正の規律が A/B で Qwen3-A3B-Instruct より良好 |
| vision・画像 | `gemma-4-31b-it-4bit`（opencode）/ `Qwen3.8-27B-4bit:off`（pi） | Qwen3-A3B 系（Coder/Instruct-2507）は vision なし |
| 外部知識・クラウド判断 | `openrouter/deepseek/deepseek-v4.1-flash-1214`（$0.02/$0.10 per 1M, 1M ctx）/ `openrouter/tencent/hy4.1-flash`（$0.056/$0.22 per 1M, 1M ctx） | deepseek は実装・重いレビューの主軸。送信前はローカル（gemma-4-31b-it-4bit 等の分類系）でマスキング（ルール+LLM）、ZDR 有効化 |

opencode の各エージェントに実際に割り当てられているモデルID:
- デフォルト（トップレベル `model`）→ `oxlm/Qwen3-Coder-30B-A3B-Instruct-4bit-dwq-v2`（`opencode.json`）
- `small_model` → `oxlm/gemma-4-31b-it-4bit`
- `plan` → `oxlm/Qwen3.8-27B-4bit`（`opencode.json` の `agent.plan`、chat_template_kwargs 付き）
- `general` → `oxlm/gemma-4-31b-it-4bit`（`opencode/agents/general.md`）
- `coder` → `oxlm/Qwen3-Coder-30B-A3B-Instruct-4bit-dwq-v2`（`opencode/agents/coder.md`）
- 予備（登録のみ・未割り当て）: `Qwen3-30B-A3B-Instruct-2507-4bit`（方向性を誤りやすい）

## 判断に迷うとき

- 調査寄りの中間タスク（設計判断を含む調査など）→ 調査側（opencode なら `general`、pi なら DeepSeek）に倒す
- 複雑な設計判断を伴う実装 → まずユーザーに確認する
- Workflow / agent スクリプト内のサブエージェント呼び出しにも同じ方針を適用する

## 更新注意（重要）

- モデル割り当ては **ローカルLLM環境（M4 Pro + MLX / oxlm）運用開始に伴い本番適用済み**（旧「暫定」注記は削除）。
- セキュリティ：クラウド送信前にローカルで仮名化、ZDR 有効化。
- 表を変更したときは `opencode/agents/*.md` の `model:` も併せて更新すること。Claude Code 用 `subagent-model-policy` と整合を取ること。
