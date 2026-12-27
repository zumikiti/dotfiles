# pi-web チートシート

pi coding agent をブラウザから操作するための第三者製 Web UI、[`@jmfederico/pi-web`](https://github.com/jmfederico/pi-web) の導入・運用手順。Linux 上で systemd ユーザーサービスとして常駐させ、別端末のブラウザから監視する構成を想定する。

## このドキュメントの方針

**環境固有の値はここに書かない**（ユーザー名・IP・アーキテクチャ・flox の store パス・モデルプロバイダのキー名など）。それらは環境ごとに違う上に、依存パッケージの更新で陳腐化する。代わりに **「何を確認し、どう判断するか」** を書く。実際の値は各環境で `pi-web doctor` と各コマンドの出力を見て都度判断する。

腐りやすい箇所には「最終確認日」を添える。

## 構成

```
ブラウザ
   │  http://<host>:<port>          ← config.json の host/port
   ▼
pi-web.service           Web UI + API（既定 8504）
pi-web-sessiond.service  session デーモン（pi を spawn し、セッションを維持）
   │
   └─ 既存の pi coding agent（インストール済みのものを使う）
```

ブラウザを閉じてもセッションはサーバ側で生き続ける。両サービスは **systemd ユーザーサービス**（`systemctl --user`）なので、`pi-web start/stop/restart/status/logs` の裏側は全部 systemd じゃ。

主なファイル:

| 種別 | パス |
|---|---|
| 設定 | `~/.config/pi-web/config.json` |
| unit | `~/.config/systemd/user/pi-web{,-sessiond}.service` |
| 本体（npm 導入時） | `npm prefix -g` 配下、または `--prefix` で指定した先 |
| 本体（project-scoped 導入時） | pi の拡張用 npm project の `node_modules/@jmfederico/pi-web` |
| 本体（locked 導入時） | `${XDG_DATA_HOME:-~/.local/share}/pi-web/locked/current` |

## インストール

### 前提

- Node.js **22.19.0 以上**と npm
- pi coding agent がインストール済みで、そのバージョンが pi-web の対応範囲内（`pi-web doctor` が判定する）
- `node-pty` のビルドのため、無ければ python3 / make / C++ コンパイラ

### 経路 1: locked install（上流の推奨）

```bash
curl -fsSL https://raw.githubusercontent.com/jmfederico/pi-web/main/install.sh | sh
# 表示された bin ディレクトリを PATH の先頭に足してから
pi-web install
```

`install.sh` は npm の公開 tarball を取得し、`npm ci --ignore-scripts` の後に `node-pty` だけ明示的に rebuild する（パッケージ側の lifecycle script を無条件に走らせない作り）。ただし **pipe-to-shell なので中身は一度読む**。

**落とし穴**: この経路はリリースに `dist/locked-runtime` が含まれていることが条件で、npm の最新版がそれより古いと `This PI WEB release does not provide a locked runtime` で落ちる。2026-12-02 時点の npm 最新 `1.202611.7` は locked runtime を持たないため、実際には経路 2 を使うことになった。上流 README もこの場合は経路 2 を案内している。

### 経路 2: npm グローバル（locked 非対応版向け）

```bash
npm install -g @jmfederico/pi-web --allow-scripts=node-pty
pi-web install
```

- `--allow-scripts=node-pty` は必須。付け忘れると npm が install script を止め、`node-pty` がビルドされず**ターミナル機能だけが壊れる**（警告は出るがインストール自体は成功する）。
- グローバル prefix が読み取り専用（Nix store など）の場合は `--prefix` で書き込み可能な場所を指定する。`~/.local` を指定すれば `~/.local/bin/pi-web` に入り、`~/.profile` 既定の PATH にも載る。

```bash
npm prefix -g                       # 読み取り専用か確認
npm install -g --prefix "$HOME/.local" --allow-scripts=node-pty @jmfederico/pi-web
```

### サービス登録

```bash
pi-web install --host 0.0.0.0 --port 8504
```

- `--host` を省くと `127.0.0.1`。**別端末から繋ぐなら `0.0.0.0`** を明示する（設定は `~/.config/pi-web/config.json` に書かれ、後から編集しても効く）。
- サービスの起動シェルはログインシェルから自動判定される（`Service shell:` として表示される）。node / npm / pi がそのシェルから解決できるかは preflight で検査され、駄目ならここで止まる。
- 既存の pi を検出して使う（`Pi: PI_WEB_PI_PACKAGE_DIR=...` と表示される）。

## 起動と確認

```bash
pi-web status                     # 両サービスが running か
pi-web doctor                     # 総合診断（バージョン / ランタイム / PATH / linger / プラグイン）
curl -sS http://127.0.0.1:8504/api/pi-web/version   # API が応答するか
```

`/api/pi-web/version` は `components.web` / `components.sessiond` のバージョンと `piVersion` を返す。ここで **installedVersion と runtimeVersion がずれていれば「更新したが再起動していない」** を意味する。

ブラウザでは `http://<host>:<port>` を開く。別端末から繋がらないときは、サーバ側で `ss -ltn | grep <port>` が `0.0.0.0` で listen しているか、ファイアウォールで塞がれていないかを順に確認する。

## 常駐（ログアウト・再起動をまたぐ）

systemd ユーザーサービスは**既定ではログアウトで止まる**。常駐させるなら linger を有効化する:

```bash
loginctl show-user "$USER" | grep -i linger   # Linger=no なら未有効
sudo loginctl enable-linger "$USER"           # sudo が要る（ここは自動化できない）
```

`pi-web doctor` の末尾に `✗ systemd user lingering disabled` が出ていれば未設定じゃ。linger 無しでも「ログインし直せば上がる」だけなので、常時監視したい場合のみ必要と判断すればよい。

## 日常操作

```bash
pi-web status      # 稼働確認
pi-web logs        # systemd のログ
pi-web restart     # 両サービス再起動（アクティブなセッションとターミナルは切れる）
pi-web doctor      # 状態の総合診断
pi-web version --check   # 新バージョンの有無
pi-web update      # 更新（--yes / --force）
```

`pi-web` が PATH に無い場合は、導入した場所の絶対パスで叩くか alias を張る。**systemd の unit は `pi-web install` のたびに再生成されうる**ので、unit を手で編集した場合は再実行後に差分を確認すること。

## 診断（症状別・汎用）

### サービスが `activating (auto-restart)` のまま

起動即クラッシュのループじゃ。ログの実エラーを見る:

```bash
journalctl --user -u pi-web-sessiond.service --no-pager | tail -50
journalctl --user -u pi-web.service --no-pager | tail -50
```

### `Cannot find package '@earendil-works/...'` で落ちる

pi-web は `@earendil-works/pi-*` を peerDependency として要求する。**npm 7 以降は peer が自動導入される**ので、通常は手動 symlink が不要じゃった。出る場合は、導入方法（`-g` / `--prefix` / locked / project-scoped）に対して peer が同じ node_modules ツリーに入っているかを確認する。以前必要だった symlink 細工は、この自動導入で不要になっている（最終確認日 2026-12-02、pi-web `1.202611.7`）。

なお peer の顔ぶれは版によって変わる（例: 以前は `pi-client` / `pi-protocol` を要求し、現在は `pi-ai` / `pi-agent-core` / `pi-coding-agent`）。**手順書の symlink 一覧を鵜呑みにせず、`npm view @jmfederico/pi-web peerDependencies` でその時点の正を引く**のが正解じゃ。

`1.202612.6` では `@earendil-works/pi-*` の peer が `peerDependenciesMeta` で **optional** になっており（最終確認日 2026-12-27）、project-scoped install で更新すると `node_modules/@earendil-works/` が空になっても正常じゃ（診断で symlink を張る対応は不要）。実行時は systemd unit の `PI_WEB_PI_PACKAGE_DIR` がグローバル側の pi を指すので、そちらが使われる。この変数が消えると（unit の再生成時など）PATH の `pi` にフォールバックするため、project-scoped では特に `PI_WEB_PI_PACKAGE_DIR` が残っているかを確認する。

### node / pi が見つからない（サービス起動時）

サービスの PATH は**ログインシェルの PATH とは別物**じゃ。まず「サービスシェルから見えるか」を、環境を継承しない形で確認する:

```bash
env -i HOME="$HOME" PATH=/usr/local/bin:/usr/bin:/bin bash -lc 'command -v node pi'
```

- 見つかるなら、そのままサービスからも解決できる（ディストリの node が 22.19.0 以上なら bridge は不要）。
- 見つからないなら、**非対話のログインシェルでも通る PATH ブリッジ**を `~/.profile` に置く。flox のように `interactive` 判定でしか PATH を生やさない環境ではこれが唯一の入口になる。ブリッジのパスは **アーキテクチャや store のハッシュに依存するので、書くときは必ずその環境で実パスを確認**すること（`ls .flox/run/`）。flox の `update` でパスが変わる点も織り込んでおく。
- ブリッジを置いたら `systemctl --user restart pi-web-sessiond.service pi-web.service`。

### モデルプロバイダのキーが効かない

原因はほぼ「**sessiond のプロセス環境にキーが無い**」じゃ。対話シェルの `export` は systemd には伝播しない。unit の `[Service]` セクションに `Environment=` を置くか、`EnvironmentFile=` を使う。

**落とし穴**: `Environment=` を `[Install]` セクションの下（ファイル末尾）に書くと `Unknown key 'Environment' in section [Install], ignoring` で黙って無視される。必ず `[Service]` の中に置く。

```bash
systemctl --user daemon-reload && systemctl --user restart pi-web-sessiond.service pi-web.service
```

キーを平文で unit に書くか `EnvironmentFile=` + `chmod 600` にするかは環境の露出度で判断する（宅内専用なら平文でも実害は小さいが、unit は `pi-web install` で再生成されうるので、消えたくない設定は `EnvironmentFile=` 側に寄せる方が丈夫じゃ）。

### 別端末のブラウザから繋がらない

1. サーバ側で listen しているか: `ss -ltn | grep <port>`（`127.0.0.1` になっていたら `--host 0.0.0.0` で作り直す）
2. サーバ自身から API が応答するか: `curl -sS http://127.0.0.1:<port>/api/pi-web/version`
3. ここまで通るのにブラウザだけ駄目なら、クライアント側のファイアウォール / VPN / プロキシを疑う

## セキュリティ上の前提

上流 README の明記:

> PI WEB assumes trusted users, repositories, paths, and plugins. It is not a sandbox or a multi-tenant platform.

つまり **認証機構は無い**。`0.0.0.0` で待ち受ける＝そのネットワーク上の任意の端末が、bash を握ったエージェントを操作できるということじゃ。宅内・信頼できる LAN に限定するか、VPN / SSH トンネル / 認証付きリバースプロキシを前段に置く。インターネットに直接晒してはならぬ。

## 完全削除

```bash
pi-web uninstall                     # サービス停止 + unit 削除
rm -f ~/.config/pi-web/config.json   # 設定
sudo loginctl disable-linger "$USER" # linger を有効化していた場合
npm uninstall -g @jmfederico/pi-web  # npm 導入した場合（--prefix を付けたなら同じ prefix で）
npm uninstall @jmfederico/pi-web     # project-scoped 導入した場合（その project ディレクトリで）
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/pi-web"  # locked 導入の残骸
```

`~/.profile` に手で足した PATH ブリッジがあれば、それも消す。project-scoped では `pi-web` が PATH に無いことが多いので、`pi-web uninstall` は `<project dir>/node_modules/.bin/pi-web` で叩く。

## 更新方針

リリースが速い（2026年11月は週次、`1.202611.0`〜`.7`）。**peerDependency の顔ぶれが版間で変わる**ので、上げたら必ず:

```bash
pi-web doctor
pi-web version --check
```

で整合を確認し、`/api/pi-web/version` の `installedVersion` と `runtimeVersion` が揃っていることまで見る。自動更新は掛けず、上げたときはセッション復元とターミナルを一度触って確認する、と決めておくのが無難じゃ。

- pi 本体を上げたときも **`pi-web restart` が必要**じゃ（最終確認日 2026-12-27）。sessiond は unit の `PI_WEB_PI_PACKAGE_DIR` 経由でグローバルの pi を読むため、pi だけ上げて再起動しないと版が古いままになる（`pi-web doctor` の `Running services:` 配下の `pi:` 行、または `Pi support:` の `✓ Pi <ver>` 行で実態を確認できる）。

### project-scoped install（pi の拡張用 npm project）の場合

`pi-web doctor` の `Installed packages:` に出るパスが project の `node_modules/@jmfederico/pi-web` を指している構成じゃ。`installation: local checkout` は git checkout の開発時にも付くラベルなので、パスが `node_modules` 配下であることを確認してから project ディレクトリを特定する（`Running services:` の `installation:` はサービス稼働中のみ出る）。この構成では `pi-web update` は使えない（git checkout 前提のため）。project で npm を叩く（最終確認日 2026-12-27、pi-web `1.202612.6`）:

```bash
cd <project dir>
npm install @jmfederico/pi-web@latest     # node-pty の install script は一旦スキップされる
npm install-scripts approve node-pty      # 未導入なら ENOMATCH／版固定が不要なら --no-allow-scripts-pin
npm rebuild node-pty                      # 承認後にビルド
./node_modules/.bin/pi-web restart        # bin は PATH に載っていないことが多い
```

- npm 11.19.0 時点（最終確認日 2026-12-27）は project-scoped install で `--allow-scripts=node-pty` がエラー（`EALLOWSCRIPTS`）になる。install script の承認は `package.json` の `allowScripts` に書く。
- `npm install-scripts approve node-pty` は導入済みパッケージにしか効かず、未導入だと `ENOMATCH` で落ちる。承認は `node-pty@<ver>` の版固定なので、**`node-pty` の版が上がったら**上記の approve と `npm rebuild node-pty` をやり直す（承認されない版は警告だけで install が成功し、ターミナル機能だけ壊れる）。版を固定したくない場合は `npm install-scripts approve node-pty --no-allow-scripts-pin` を使う。
