# PR-Agent による PR 自動レビュー

`.github/workflows/pr-agent.yml` で [PR-Agent](https://github.com/the-pr-agent/pr-agent) を回すための設定メモ。導入の経緯と運用上の注意を残す。

## 起動のしかた

| きっかけ | 動き |
|---|---|
| PR を draft から ready にする | 自動でレビュー（`/review`）し、PR にコメントする |
| レビュアーを指定する | 同上 |
| オーナーが PR に `/review` などをコメント | オンデマンドでコマンド実行（`pr-agent.yml` が default branch にあってから有効） |
| ブランチに push する | 自動 approve の取り下げのみ（レビューは再実行しない） |

起動できるのはオーナーの PR と、オーナー自身のコメントだけ。public repo なので、他人の fork PR や第三者コメントでは workflow を動かさない（`if:` のガード）。

## モデルと実行環境

レビューには 1〜3 分ほどかかる。

- primary: `openrouter/tencent/hy4.1-flash`、fallback: `openrouter/deepseek/deepseek-v4.1-flash-1214`
- `openrouter.reasoning_effort: low`、`config.max_output_tokens: 32768`。推論で出力枠を使い切って空応答になるのを防ぐため、16k では不足した
- 実行イメージは `pragent/pr-agent:github_action` をタグ併記で digest 固定する（action の SHA ピンだけでは可変タグ `github_action` が使われる。digest だけだと Renovate が latest＝CLI イメージの digest に更新して壊す）。更新は Renovate の digest 更新 PR を確認して手で上げる

## auto approve

`config.enable_auto_approval` を有効にしており、レビュー結果が次の条件をすべて満たしたときだけ push した commit に approve が付く。

- merge recommendation が `no_concerns_found`（risk level が medium 以上だと付かない）
- 全 diff をレビューできている
- CI が通っている、変更行数（追加＋削除の合計、テストや docs も含む）が 400 以内、sensitive paths（`.github/workflows/**` など）を触っていない

workflow や lockfile を触る PR は条件に掛かるので approve されない。approve 後に push すると `synchronize` で取り下げられる。

## 他のリポジトリへ展開するとき

モデル・ガード・approve の設定は共有したいので、`on: workflow_call` の reusable workflow になっており、各リポジトリから `uses: zumikiti/dotfiles/.github/workflows/pr-agent.yml@main` で呼ぶ。リポジトリごとに必要なのは次のとおりじゃ。

- Actions の Repository secrets への OpenRouter キーの登録と、呼び出し側の `secrets: inherit`（または明示的な `secrets:` 指定）
- 呼び出し側の workflow の `permissions:` で `contents: read` / `issues: write` / `pull-requests: write` / `checks: read` / `statuses: read` を明示する。既定権限が read のままだと PR コメント・approve ができず、`checks: read` / `statuses: read` が無いと private リポジトリで CI 状態を読めない（reusable workflow 側と両方に要る）
- auto approve を使うなら、repo 設定の「Allow GitHub Actions to create and approve pull requests」を有効にする
- 行数上限（`pr_reviewer.max_changed_lines=400`）は共有 workflow 側の固定値（host-only で呼び出し側の `.pr_agent.toml` からは上書きできない）じゃ
