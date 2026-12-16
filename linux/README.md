# Linux

- [1. 構成](#1-構成)
- [2. カーネルの仕組み](#2-カーネルの仕組み)
- [3. コマンドサンプル](#3-コマンドサンプル)
  - [3.1 シェルの基本](#31-シェルの基本)
  - [3.2 テキスト処理](#32-テキスト処理)
  - [3.3 ファイル操作](#33-ファイル操作)
  - [3.4 システム・プロセス](#34-システムプロセス)
  - [3.5 ネットワーク](#35-ネットワーク)
  - [3.6 文字コード・数値変換](#36-文字コード数値変換)
  - [3.7 画像処理](#37-画像処理)

Linuxの仕組みと、よく使うコマンドのサンプルをまとめる。

## 1. 構成

```text
linux/
├── kernel/     # カーネルの仕組み (ドキュメント)
├── shell/      # シェルの基本
├── text/       # テキスト処理
├── file/       # ファイル操作
├── system/     # システム情報・プロセス
├── network/    # ネットワーク
├── encoding/   # 文字コード・数値変換
└── image/      # 画像処理
```

各ディレクトリのシェルスクリプトは、上から順に1行ずつ実行して試すためのサンプルである。
一括実行は想定していない。
サンプルデータを使うスクリプトは、そのディレクトリに移動してから実行する。

## 2. カーネルの仕組み

プロセス管理、ファイルディスクリプタ、割り込みなどの仕組みを [kernel/README.md](./kernel/README.md) にまとめる。

## 3. コマンドサンプル

### 3.1 シェルの基本

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [shell/basic.sh](./shell/basic.sh) | リダイレクト、サブシェル、ブレース展開、`xargs`、`history` |

### 3.2 テキスト処理

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [text/basic/basic.sh](./text/basic/basic.sh) | `sed`、`tr`、`sort`、`uniq`、`diff`、`paste`、`column` |
| [text/awk/awk.sh](./text/awk/awk.sh) | `awk` の条件分岐、ループ、連想配列 |
| [text/grep/grep.sh](./text/grep/grep.sh) | `grep` の正規表現 (BRE/ERE/PCRE)、再帰検索 |
| [text/jq/jq.sh](./text/jq/jq.sh) | `jq` によるJSONの抽出・計算 |

### 3.3 ファイル操作

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [file/find.sh](./file/find.sh) | `find` による名前・日時・権限での検索 |
| [file/compress.sh](./file/compress.sh) | `gzip`、`tar` による圧縮・アーカイブ |
| [file/device-file.sh](./file/device-file.sh) | `/dev` 配下のデバイスファイル (`/dev/null`、`/dev/random` など) |

### 3.4 システム・プロセス

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [system/info.sh](./system/info.sh) | `hostname`、`nproc`、`df`、`du`、`strace` |
| [system/process.sh](./system/process.sh) | `ps`、ジョブ制御 (`fg`/`bg`)、`kill` |
| [system/date.sh](./system/date.sh) | `date`、`dateutils` による日付計算 |

### 3.5 ネットワーク

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [network/network.sh](./network/network.sh) | `ip`、`ping`、`ss`、`traceroute`、`tcpdump` |
| [network/curl.sh](./network/curl.sh) | `curl` によるHTTPリクエスト |

### 3.6 文字コード・数値変換

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [encoding/char_code.sh](./encoding/char_code.sh) | n進数変換、`iconv`、ハッシュ値、`split` |

### 3.7 画像処理

| ファイル | 主なコマンド・内容 |
| --- | --- |
| [image/imagemagick.sh](./image/imagemagick.sh) | ImageMagick によるフォーマット変換 |
