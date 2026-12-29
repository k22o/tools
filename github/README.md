# GitHub関連

GitHubとGitの使い方のメモ。

## 目次

- [ghコマンド](#ghコマンド)
- [Git/GitHubの操作ノウハウ](#gitgithubの操作ノウハウ)
  - [fork元からのpull](#fork元からのpull)
  - [commit messageの書き方](#commit-messageの書き方)
  - [マージの種類](#マージの種類)
- [Git/GitHubの機能](#gitgithubの機能)
  - [PR template](#pr-template)
  - [GitHub Actions](#github-actions)
  - [Git hooks](#git-hooks)
    - [hookを書く言語](#hookを書く言語)
  - [Webhook](#webhook)
    - [Webhookの設定手順](#webhookの設定手順)
    - [受信側の実装で気を付けること](#受信側の実装で気を付けること)
    - [署名の検証](#署名の検証)
  - [GitHub Apps](#github-apps)
    - [GitHub Appsが動く流れ](#github-appsが動く流れ)
    - [GitHub Actionsとの使い分け](#github-actionsとの使い分け)
    - [トークンの使い分け](#トークンの使い分け)
    - [作成から利用まで](#作成から利用まで)
    - [GitHub Actionsから使う](#github-actionsから使う)

## ghコマンド

GitHubをターミナルから操作する公式CLI。
インストール方法は[公式リポジトリ](https://github.com/cli/cli#installation)を参照。

インストールの後、ログインする。

```bash
gh auth login
gh auth status  # ログイン状態の確認
```

## Git/GitHubの操作ノウハウ

### fork元からのpull

1. remoteリポジトリ`upstream`としてfork元を登録する
2. 登録できたか確認する
3. pullする
4. 自分のforkにも反映する

```bash
git remote add upstream https://github.com/owner/repo.git
git remote -v
git switch master
git pull upstream master
git push origin master
```

### commit messageの書き方

このリポジトリでは、冒頭にgitmojiの絵文字を付ける。
付け忘れは[Git hooks](#git-hooks)で検知する。

参考:

- [Gitのコミットメッセージの書き方](https://qiita.com/itosho/items/9565c6ad2ffc24c09364)
- [gitmoji（絵文字の一覧）](https://gitmoji.dev/)

### マージの種類

GitHubのPRでは、以下の3種類から選べる。

| 種類 | 履歴の残り方 | 向いている場面 |
| --- | --- | --- |
| Create a merge commit | 元のcommitに加えて、マージcommitが残る | PR単位の区切りを履歴に残したい |
| Squash and merge | PRの全commitが1つにまとまる | 作業途中の細かいcommitを残したくない |
| Rebase and merge | 元のcommitが一直線に並び、マージcommitは残らない | commit単位の履歴を一直線に保ちたい |

SquashとRebaseでは、commitのハッシュがPRのブランチと変わる。
マージ済みのブランチで作業を続けるとコンフリクトしやすいので、新しいブランチを切り直す。

参考:

- [GithubでのWeb上からのマージの仕方3種とその使いどころ](https://qiita.com/ko-he-8/items/94e872f2154829c868df)
- [プルリクエストのマージ（公式）](https://docs.github.com/ja/pull-requests/reference/pull-request-merges)

## Git/GitHubの機能

### PR template

`.github/pull_request_template.md`を置くと、PR作成時にその内容が本文へ自動で入る。
デフォルトブランチにマージした時点で有効になる。

参考:

- このリポジトリの例: [pull_request_template.md](../.github/pull_request_template.md)
- [テンプレートの作成方法（公式）](https://docs.github.com/ja/communities/using-templates-to-encourage-useful-issues-and-pull-requests/creating-a-pull-request-template-for-your-repository)

### GitHub Actions

`.github/workflows/`にYAMLファイルを置くと、pushやPRをきっかけに処理を自動実行できる。

```yaml
name: CI
on:
  push:
    branches: [master]
  pull_request:
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - run: echo "ここでテストを実行する"
```

| キー | 意味 |
| --- | --- |
| `on` | 実行のきっかけ（`push`、`pull_request`、`schedule`、手動実行の`workflow_dispatch`など） |
| `permissions` | 自動発行される`GITHUB_TOKEN`の権限。必要最小限にする |
| `jobs` | 実行する処理のまとまり。デフォルトでは並列に動き、`needs`で順序を指定できる |
| `steps` | job内で順番に実行する処理。`uses`は公開されているactionを、`run`はコマンドを実行する |

パスワードなどの機密情報はYAMLに直接書かない。
リポジトリのSecretsに登録し、`${{ secrets.NAME }}`で参照する。

参考:

- このリポジトリの例: [action-demo.yml](../.github/workflows/action-demo.yml)
- [ワークフロー構文（公式）](https://docs.github.com/ja/actions/reference/workflows-and-actions/workflow-syntax)

### Git hooks

commitやpushの前後に、手元でスクリプトを自動実行する仕組み。
GitHubではなくGitの機能である。

デフォルトの参照先`.git/hooks`は、Gitの管理対象にならない。
hookをリポジトリで共有するには、参照先を`.githooks`に変更する。
設定はcloneで引き継がれないため、cloneのたびに実行する。

```bash
git config core.hooksPath .githooks

# デフォルトに戻す場合
git config --unset core.hooksPath
```

そのあと、ファイルの実行権限を付与する。

```bash
chmod -R +x .githooks/
```

主なhookは以下のとおり。ファイル名をhook名と一致させる（拡張子は付けない）。

| hook | タイミング | 用途の例 |
| --- | --- | --- |
| `pre-commit` | commitの前 | lint、フォーマット |
| `commit-msg` | commit messageの入力後 | messageの形式チェック |
| `pre-push` | pushの前 | テスト |

`commit-msg`などのhookは`--no-verify`で飛ばせるため、必ず守らせたいチェックはGitHub Actionsでも実行する。

参考:

- このリポジトリの例: [commit-msg](../.githooks/commit-msg)（冒頭に絵文字がなければcommitを中止する）
- [githooks（公式）](https://git-scm.com/docs/githooks)

#### hookを書く言語

シェルスクリプト以外でもよい。
Gitはhookを実行ファイルとして起動するだけなので、PythonやNode.js、ビルド済みのバイナリも使える。

スクリプトで書く場合は、1行目のshebangで実行環境を指定する。
Gitとのやり取りは、どの言語でも同じである。

- 入力: 引数や標準入力で渡される（`commit-msg`の第1引数は、messageを書いたファイルのパス）
- 結果: `pre-commit`、`commit-msg`、`pre-push`は、終了コードが0以外なら処理を中止する

`commit-msg`をPythonで書く例（`:sparkles:`のような形式だけを判定する）:

```python
#!/usr/bin/env python3
import re
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    msg = f.read()

if not re.match(r":[a-zA-Z0-9_+-]+:", msg):
    print("[Error]: 冒頭に絵文字を指定してください", file=sys.stderr)
    sys.exit(1)
```

| 言語 | 向いている場面 |
| --- | --- |
| シェル | 短い処理や、既存のコマンドを呼ぶだけの処理 |
| Pythonなど | 文字列処理や条件分岐が複雑な処理。使う人全員の環境にその言語が必要 |

### Webhook

GitHub上でpushやPR作成などのイベントが起きたときに、指定したURLへHTTP POSTで通知する仕組み。
チャットへの通知や、外部のCI・デプロイの起動などに使う。

名前の似ているGit hooksやGitHub Actionsとは、処理の動く場所が違う。

| 仕組み | きっかけ | 処理が動く場所 |
| --- | --- | --- |
| Git hooks | 手元でのcommitやpush | 自分のPC |
| GitHub Actions | GitHub上のイベント | GitHubが用意する実行環境など |
| Webhook | GitHub上のイベント | 通知を受け取る自前のサーバー |

参考:

- [Webhookについて（公式）](https://docs.github.com/ja/webhooks/about-webhooks)
- [イベントとペイロードの一覧（公式）](https://docs.github.com/ja/webhooks/webhook-events-and-payloads)
- [ベストプラクティス（公式）](https://docs.github.com/ja/webhooks/using-webhooks/best-practices-for-using-webhooks)

#### Webhookの設定手順

リポジトリの管理者権限が必要になる。

1. リポジトリのSettings > Webhooks > Add webhookを開く
2. Payload URLに、通知先のURLを入力する
3. Content typeで`application/json`を選ぶ
4. Secretに、推測されにくいランダムな文字列を設定する
5. 通知するイベントを、必要なものだけ選ぶ
6. 作成後に届く`ping`イベントで、疎通を確認する

手元のPCで受信を試すときは、[smee.io](https://smee.io/)などの転送サービスを使う。
smee.ioは開発とテスト専用なので、本番では使わない。

#### 受信側の実装で気を付けること

- 署名を検証し、GitHubから届いた通知だけを処理する
- 10秒以内に2xxを返す。時間のかかる処理は、応答した後に非同期で実行する
- イベントの種類を`X-GitHub-Event`ヘッダーで、操作の種類を本文の`action`で確認する
- `X-GitHub-Delivery`ヘッダーのIDを記録し、同じ通知を二重に処理しない
- 失敗した通知は自動では再送されない。設定画面かAPIから再送する

#### 署名の検証

Secretを設定すると、本文から計算した署名が`X-Hub-Signature-256`ヘッダーに付く。
受信側でも同じ計算をして、一致するかを確認する。

```python
import hashlib
import hmac


def is_valid_signature(body: bytes, secret: str, signature: str | None) -> bool:
    if not signature:
        return False
    digest = hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(f"sha256={digest}", signature)
```

- `body`には、JSONとして解釈する前の本文をそのまま渡す
- 比較には`==`ではなく`hmac.compare_digest`を使う（処理時間の差から署名を推測されるのを防ぐため）

詳細は[Webhookの検証（公式）](https://docs.github.com/ja/webhooks/using-webhooks/validating-webhook-deliveries)を参照。

### GitHub Apps

APIを操作するための名義と権限を、人のアカウントとは別に用意する仕組み。
操作は`アプリ名[bot]`の名義で記録される。

アプリを作成しても、コードはどこでも実行されない。
GitHubに登録するのは、名前や権限などの設定だけである。
コードは自分で用意し、自前のサーバーやGitHub Actionsで動かす。

参考:

- [GitHub Appの作成について（公式）](https://docs.github.com/ja/apps/creating-github-apps/about-creating-github-apps/about-creating-github-apps)
- [actions/create-github-app-token](https://github.com/actions/create-github-app-token)

#### GitHub Appsが動く流れ

PRに自動でコメントするbotを、自前のサーバーで動かす例。

1. 誰かがPRを作る
2. GitHubが、[Webhook](#webhook)でサーバーに通知する
3. サーバーで、自分のコードが動く
4. コードが秘密鍵で認証し、GitHubからアクセストークンを受け取る
5. コードがトークンを使い、APIでPRにコメントする

GitHub Actionsと組み合わせる場合は、サーバーの代わりにActionsでコードを動かす。
Webhookとサーバーは不要で、アプリはトークンの発行だけに使う。

#### GitHub Actionsとの使い分け

GitHub Actionsは処理を実行する場所、GitHub Appsは操作の名義と権限である。
役割が違うため、組み合わせて使うこともできる。

まずGitHub Actionsだけで作り、足りないものがあればGitHub Appsを足す。

| やりたいこと | 使うもの |
| --- | --- |
| 1つのリポジトリでテストやデプロイをする | Actionsだけ |
| 同じリポジトリのPRに自動でコメントする | Actionsだけ |
| 別の非公開リポジトリを操作する | Actions + Apps |
| 自動で作ったPRのCIを、承認なしで動かす | Actions + Apps |
| 多数のリポジトリや他の組織にbotを提供する | Apps + 自前のサーバー |

`GITHUB_TOKEN`で作ったPRのCIは、承認されるまで動かない。
ワークフローが無限に連鎖するのを防ぐためである。

#### トークンの使い分け

| トークン | 向いている場面 |
| --- | --- |
| `GITHUB_TOKEN` | GitHub Actionsの中で、そのリポジトリだけを操作する |
| Personal Access Token（PAT） | 個人のAPI検証や、短期間だけ使うスクリプト |
| GitHub Appsのトークン | 組織での長期運用や、複数リポジトリにまたがる自動化 |

PATと比べたGitHub Appsの利点は以下のとおり。

- 個人に紐づかないため、作成者が組織を抜けても動き続ける
- 操作できるリポジトリを、インストール時に選べる
- インストール用のアクセストークンは1時間で失効するため、漏洩時の被害を抑えられる

#### 作成から利用まで

1. Settings > Developer settings > GitHub Appsで、アプリを作成する
2. 必要最小限の権限（Permissions）を設定する
3. Webhookを使わない場合は、WebhookのActiveを外す
4. 秘密鍵（Private key）を生成して保管する
5. 対象のアカウントや組織にインストールし、操作できるリポジトリを選ぶ
6. 自分のコードから秘密鍵でアクセストークンを発行し、APIを呼び出す

秘密鍵はリポジトリにcommitしない。

#### GitHub Actionsから使う

別のリポジトリを操作するときなど、`GITHUB_TOKEN`の権限では足りない場合に使う。
事前に、Client IDをリポジトリのVariablesに、秘密鍵をSecretsに登録しておく。

```yaml
steps:
  - uses: actions/create-github-app-token@v3
    id: app-token
    with:
      client-id: ${{ vars.APP_CLIENT_ID }}
      private-key: ${{ secrets.APP_PRIVATE_KEY }}
      # 別のリポジトリを操作する場合に指定する
      owner: ${{ github.repository_owner }}
      repositories: other-repo
  - run: gh issue list --repo "$TARGET_REPO"
    env:
      GH_TOKEN: ${{ steps.app-token.outputs.token }}
      TARGET_REPO: ${{ github.repository_owner }}/other-repo
```
