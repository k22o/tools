# OpenTelemetry

OpenTelemetry (略称 OTel) の概要と構成要素をまとめる。
テレメトリやシグナルなどの用語は [README](./README.md) を参照。

## 目次

- [概要](#概要)
- [全体像](#全体像)
- [シグナル](#シグナル)
- [API と SDK](#api-と-sdk)
- [SDK の構成](#sdk-の構成)
- [計装](#計装)
  - [3つの分類](#3つの分類)
  - [計装方法の選び方](#計装方法の選び方)
  - [自動計装 (Zero-code instrumentation)](#自動計装-zero-code-instrumentation)
  - [計装ライブラリ](#計装ライブラリ)
  - [手動計装](#手動計装)
- [コンテキスト伝搬](#コンテキスト伝搬)
  - [Propagator](#propagator)
  - [Baggage](#baggage)
- [Resource とセマンティック規約](#resource-とセマンティック規約)
  - [Resource](#resource)
  - [セマンティック規約 (Semantic Conventions)](#セマンティック規約-semantic-conventions)
- [サンプリング](#サンプリング)
- [OTLP](#otlp)
  - [OTLP の特徴](#otlp-の特徴)
  - [OTLP 以外のプロトコル](#otlp-以外のプロトコル)
- [Collector](#collector)
  - [コンポーネント](#コンポーネント)
  - [パイプライン](#パイプライン)
  - [設定例](#設定例)
  - [デプロイパターン](#デプロイパターン)
  - [ディストリビューション](#ディストリビューション)
- [環境変数による設定](#環境変数による設定)
- [導入の進め方](#導入の進め方)
- [参考資料](#参考資料)

## 概要

- テレメトリを生成・収集・送信するための、ベンダー中立な仕様・ライブラリ・ツールの集合
- CNCF (Cloud Native Computing Foundation) のプロジェクト
- 多くの監視 SaaS やオープンソースのバックエンドが、OpenTelemetry のデータを受け付ける
  - 計装を OpenTelemetry で書いておけば、バックエンドを後から差し替えられる
- OpenTelemetry は、テレメトリの「生成」と「送信」までを担う。
  - 保存・分析可視化・アラートは担わない

## 全体像

```text
┌──────────────────── アプリケーション ─────────────────────┐
│  業務コード ──▶ API ◀── 計装ライブラリ / 自動計装          │
│                  │                                         │
│                 SDK (サンプリング・バッチ処理・Exporter)    │
└──────────────────┬────────────────────────────────────────┘
                   │ OTLP
                   ▼
            ┌─────────────┐
            │  Collector  │  受信 → 加工 → 送信
            └──────┬──────┘
                   │
       ┌───────────┼───────────┐
       ▼           ▼           ▼
   メトリクス     ログ       トレース     (各種バックエンド)
```

| 構成要素 | 役割 |
| --- | --- |
| 仕様 (Specification) | API・SDK・データモデル・プロトコルの決まりごと |
| API | テレメトリを生成するためのインターフェース |
| SDK | API の実装。サンプリング・バッチ処理・送信を行う |
| 計装ライブラリ | 主要なフレームワークやライブラリ向けの計装 |
| 自動計装 | コードを変更せずに計装を組み込む仕組み |
| Collector | テレメトリを受信・加工・送信する独立したプロセス |
| OTLP | テレメトリを送るためのプロトコル |
| セマンティック規約 | 属性名などの命名規則 |

## シグナル

OpenTelemetry は、次のシグナルを扱う。

| シグナル | 内容 |
| --- | --- |
| トレース | リクエストの経路と、処理ごとの所要時間 |
| メトリクス | 一定間隔で集計した数値 |
| ログ | 個々のイベントの記録 |
| プロファイル | 関数ごとの CPU・メモリの消費量 |
| Baggage | サービス間で受け渡すキーと値 (厳密にはシグナルではなく、補助的な仕組み) |

ログは、新しいログ API を直接使うより、既存のロギングライブラリと連携させる方法が推奨されている (e.g. Java の Logback、Python の logging)。
ログブリッジと呼ばれる仕組みで、既存のログ出力を OpenTelemetry のログに変換する。

## API と SDK

OpenTelemetry では、API と SDK が別のパッケージになっている。

- API
  - テレメトリを生成するためのインターフェースだけを持つ
  - SDK が設定されていなければ、何もしない (No-op) 実装として動く
- SDK
  - API の実装で、アプリケーションの起動時に 1 回だけ設定する
  - サンプリング・バッチ処理・送信先を決める

分ける理由は次のとおり。

- ライブラリの作者は API にだけ依存して計装を書ける
- ライブラリのユーザーは、SDK を設定したときだけテレメトリを出力できる
- SDK を設定しなければ、計装のオーバーヘッドはほとんどない

よって、ほとんどの言語で、API と SDK は別のパッケージとして配布されている。

| 言語 | API | SDK |
| --- | --- | --- |
| Python | `opentelemetry-api` | `opentelemetry-sdk` |
| Java | `io.opentelemetry:opentelemetry-api` | `io.opentelemetry:opentelemetry-sdk` |
| JavaScript | `@opentelemetry/api` | `@opentelemetry/sdk-node` など |
| Go | `go.opentelemetry.io/otel` | `go.opentelemetry.io/otel/sdk` |
| .NET | ランタイム標準の `System.Diagnostics` (`Activity` など) | `OpenTelemetry` |

どのパッケージに依存するかは、立場によって異なる。

- ライブラリ (HTTP クライアント、DB ドライバーなど)
  - API だけに依存する
  - SDK にまで依存すると、利用者に SDK の選択や設定を強制してしまう
- アプリケーション
  - API と SDK の両方に依存し、起動時に SDK を設定する
  - 送信に使う Exporter (OTLP など) も、別のパッケージとして追加する

## SDK の構成

Providerを設定することで、APIが実装される。
シグナルごとに、次の要素で構成される。


| 要素 | トレース | メトリクス | ログ |
| --- | --- | --- | --- |
| Provider (入口) | TracerProvider | MeterProvider | LoggerProvider |
| 生成するもの | Tracer → Span | Meter → Instrument | Logger → LogRecord |
| 加工・転送 | SpanProcessor | MetricReader | LogRecordProcessor |
| 送信 | SpanExporter | MetricExporter | LogRecordExporter |

- Processor には、1 件ずつ送る Simple 型と、まとめて送る Batch 型がある
  - 本番では Batch 型を使う
- Exporter を差し替えると、送信先を変えられる (e.g. OTLP、コンソール出力)

メトリクスの Instrument には次の種類がある。

| Instrument | 用途 | 例 |
| --- | --- | --- |
| Counter | 増える一方の値 | リクエスト数 |
| UpDownCounter | 増減する値 | キュー内のジョブ数 |
| Histogram | 値の分布 | レスポンスタイム |
| Gauge | その時点の値 | CPU 温度 |
| Asynchronous Counter / Gauge など | 収集時にコールバックで値を取得する | メモリ使用量 |

## 計装

### 3つの分類

計装の方式は 3 種類ある。
どの方式でも、計装のコードが依存するのは API だけである。
テレメトリを実際に出力するには、アプリケーション側で SDK も用意する。

| 方式 | 計装のコードが依存するもの | アプリケーションが用意するもの |
| --- | --- | --- |
| 自動計装 | エージェントが API・SDK・計装ライブラリ・Exporter をまとめて持つ | エージェントを入れて起動する |
| 計装ライブラリ | API | 計装ライブラリ、SDK、Exporter を追加し、SDK を設定する |
| 手動計装 | API | SDK と Exporter を追加し、起動時に SDK を設定する |

SDK を設定しなければ、計装のコードはエラーにならず、何もしない (No-op)。

### 計装方法の選び方

3 つの方式は、どれか 1 つを選ぶものではない。組み合わせて使うのが基本である。

```text
自動計装 (全体の土台) ＋ 手動計装 (業務上重要な箇所だけ)
```

1. まず自動計装で、HTTP・DB・外部 API の呼び出しを一通り見えるようにする
2. 調査に必要な情報が足りない箇所だけ、手動計装を追加する

状況ごとに、主に使う方式は次のとおり。

| 状況 | 主に使う方式 | 理由 |
| --- | --- | --- |
| まず全体を可視化したい。既存システムに後から導入する | 自動計装 | コードを変えずに広い範囲を計装できる |
| 起動時間や性能への影響を抑えたい。計装する範囲を絞りたい | 計装ライブラリ | 必要なライブラリだけを有効にでき、余計なフックが入らない |
| エージェントを使えない (Go などのコンパイル言語、起動方法を変えにくいサーバーレスなど) | 計装ライブラリ | コードで明示的に組み込むため、起動方法に依存しない |
| 業務上の情報を残したい (注文 ID、決済方法、業務処理の単位) | 手動計装 | ライブラリの外側からは、業務上の意味が分からない |
| 自動計装が対応していないライブラリや、独自のプロトコルを使っている | 手動計装 | 対応する計装ライブラリがない |
| 自分が作るライブラリを、利用者が観測できるようにしたい | 手動計装 (API だけに依存) | ネイティブ計装として、利用者が SDK を入れたときだけ出力される |

判断の目安は次のとおり。

- 「どのサービスのどの呼び出しが遅いか・失敗しているか」を知りたい
  - 自動計装で足りる
- 「どの注文・どのユーザー・どの業務処理で起きたか」まで知りたい
  - 手動計装を追加する
- 自動計装の負荷や計装範囲の広さが問題になった、またはエージェントを使えない
  - 計装ライブラリに切り替える

手動計装は増やしすぎないようにする。
業務コードが計装のコードで読みにくくなり、テレメトリの量とコストも増える。
障害調査で「この情報があれば原因が分かった」と感じた箇所から、少しずつ追加する。

### 自動計装 (Zero-code instrumentation)

- アプリケーションのコードを変更せずに計装を組み込む
- 言語ごとに実現方法が異なる
  - Java: Java エージェント (`-javaagent` オプション) でバイトコードを書き換える
  - Python: `opentelemetry-instrument` コマンドでアプリケーションを起動する
  - Node.js: 起動時に計装モジュールを読み込む
  - Go: コンパイル言語のため、eBPF を使う方式などがある
- HTTP サーバー・クライアント、DB ドライバー、メッセージキューなどが自動で計装される
- エージェントの中身は言語ごとに異なる
  - Java: `opentelemetry-javaagent.jar` に API・SDK・計装ライブラリ・Exporter がすべて含まれる
  - Python: `opentelemetry-distro` が SDK を設定する
    - 計装ライブラリは `opentelemetry-bootstrap -a install` で入れる (使用中のライブラリに合わせて選ばれる)

```bash
# Java の例
java -javaagent:opentelemetry-javaagent.jar \
     -Dotel.service.name=order-service \
     -jar app.jar

# Python の例
opentelemetry-instrument --service_name order-service python app.py
```

### 計装ライブラリ

特定のフレームワークやライブラリに、外から計装を差し込むためのパッケージ。\
Web フレームワークや HTTP クライアントのコードは、利用者が書き換えられない。\
計装ライブラリは、対象のライブラリの外側から処理をフックし、代わりに計装する。

#### 自動計装との関係

自動計装は、計装ライブラリをまとめて読み込み、自動で有効化する仕組みである。
中で動いている計装は同じなので、記録される内容も変わらない。

| 観点 | 計装ライブラリを直接使う | 自動計装 |
| --- | --- | --- |
| 有効化 | コードで 1 つずつ有効化する | 起動コマンドやエージェントで一括して有効化する |
| 計装する範囲 | 選んだライブラリだけ | 対応しているライブラリすべて |
| 向いている場面 | 計装する範囲を細かく制御したい | まず手間をかけずに全体を可視化したい |

#### ネイティブ計装

ライブラリ自体が OpenTelemetry API を呼び出して計装している場合もある。
これをネイティブ計装と呼び、別の計装ライブラリを入れなくてもテレメトリが出力される。

- e.g. .NET の ASP.NET Core や `HttpClient` は、.NET 標準の API でトレースを出力する
- ライブラリ作者が API だけに依存して計装を書ける、という [API と SDK](#api-と-sdk) を分ける利点を生かした形である

### 手動計装

API を使って、コードに直接スパンやメトリクスを書く。
業務上の意味を持つ情報 (e.g. 注文 ID、決済方法) を残すときに使う。

```python
from opentelemetry import trace, metrics

tracer = trace.get_tracer("order-service")
meter = metrics.get_meter("order-service")
order_counter = meter.create_counter("orders.created")

def create_order(order):
    with tracer.start_as_current_span("create_order") as span:
        span.set_attribute("order.payment_method", order.payment_method)
        try:
            save(order)
            order_counter.add(1, {"payment_method": order.payment_method})
        except Exception as e:
            span.record_exception(e)
            span.set_status(trace.Status(trace.StatusCode.ERROR))
            raise
```

上のコードは API だけで書ける。
テレメトリを出力するには、アプリケーションの起動時に一度だけ SDK を設定する。

```python
from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter

provider = TracerProvider()
provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter()))
trace.set_tracer_provider(provider)
```


## コンテキスト伝搬

サービスをまたいでトレースをつなぐには、トレース ID などのコンテキストをリクエストと一緒に送る必要がある。
これをコンテキスト伝搬 (Context Propagation) と呼ぶ。

### Propagator

コンテキストをリクエストヘッダーに書き込み (Inject)、受け取った側で読み出す (Extract) 部品。

| Propagator | 内容 |
| --- | --- |
| W3C Trace Context | 標準の形式。`traceparent` と `tracestate` ヘッダーを使う。既定値 |
| W3C Baggage | `baggage` ヘッダーで Baggage を送る。既定値 |
| B3 | Zipkin で使われていた形式。既存システムとの互換用 |

`traceparent` ヘッダーは次の形式である。

```text
traceparent: 00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01
             │  │                                │                │
             │  トレース ID                       親スパン ID        フラグ (01 = サンプリング対象)
             バージョン
```

HTTP や gRPC の計装ライブラリを使えば、Inject と Extract は自動で行われる。
独自のプロトコルやメッセージキューで通信する場合は、手動で実装する。

### Baggage

- サービス間で受け渡したい任意のキーと値
  - e.g. テナント ID、機能フラグ
- 受け取ったサービスは、Baggage の値をスパンやログの属性に付けられる
- 注意点
  - リクエストヘッダーとしてそのまま送られるため、機密情報を入れてはいけない
  - 外部サービスへのリクエストにも付与されることがある
  - 値が大きいと、全リクエストのサイズが増える

## Resource とセマンティック規約

### Resource

- テレメトリを出力した主体 (サービス・ホスト・コンテナなど) を表す属性の集合
- 同じプロセスから出たすべてのシグナルに、共通で付与される
- 代表的な属性

| 属性 | 内容 |
| --- | --- |
| `service.name` | サービス名。必ず設定する |
| `service.version` | サービスのバージョン |
| `deployment.environment.name` | 環境名 (e.g. production、staging) |
| `host.name` | ホスト名 |
| `k8s.pod.name` | Kubernetes の Pod 名 |
| `cloud.region` | クラウドのリージョン |

Resource Detector を使うと、クラウドや Kubernetes の情報を自動で取得できる。

### セマンティック規約 (Semantic Conventions)

- 属性名や値の命名規則
  - e.g. HTTP のメソッドは `http.request.method`、ステータスコードは `http.response.status_code`
- 規約に従うと、バックエンドやダッシュボードが属性の意味を解釈できる
- 独自の属性を付けるときは、規約にない名前空間 (e.g. `myapp.order.id`) を使う
- 規約はバージョンごとに改訂され、属性名が変わることもある

## サンプリング (トレース)

すべてのトレースを保存するとコストが高いため、一部だけを残す。

| 方式 | 判断する場所 | 判断するタイミング | 特徴 |
| --- | --- | --- | --- |
| Head サンプリング | SDK | トレースの開始時 | 低コスト。エラーや遅延の有無では判断できない |
| Tail サンプリング | Collector | トレースの完了後 | エラーや遅いトレースを優先して残せる。Collector のメモリを使う |

SDK の主な Sampler は次のとおり。

| Sampler | 動作 |
| --- | --- |
| AlwaysOn | すべて記録する |
| AlwaysOff | すべて記録しない |
| TraceIdRatioBased | トレース ID を元に、指定した割合だけ記録する |
| ParentBased | 親スパンのサンプリング結果に従う。親がない場合は別の Sampler で判断する |

- SDK の既定値は、`ParentBased` と `AlwaysOn` の組み合わせ (すべて記録する)
- 本番では `ParentBased` と `TraceIdRatioBased` を組み合わせることが多い
  - 1 つのトレースの途中で、記録するサービスとしないサービスが混ざるのを防げる
- Tail サンプリングでは、同じトレースのスパンを同じ Collector に集める必要がある
  - 複数台で動かすときは、トレース ID で振り分ける (Load Balancing Exporter)

## OTLP

OpenTelemetry Protocol の略で、テレメトリを送るための標準プロトコル。

| 転送方式 | 既定のポート | エンコード |
| --- | --- | --- |
| gRPC | 4317 | Protocol Buffers |
| HTTP | 4318 | Protocol Buffers または JSON |

- すべてのシグナルを同じプロトコルで送れる
- 多くのバックエンドが OTLP を直接受け付ける
  - Collector を経由せず、SDK から直接送ることもできる
- 一般的なHTTP等との違いは、送るデータの形と送受信のルールが異なること
   - 全シグナル共通のデータモデル
     - OTLP 以前は、シグナルごとに別のプロトコル (Zipkin、Prometheus、syslog など) を使っていた
   - シグナル間の相関が仕様に含まれる
     - ログにトレース ID・スパン ID の欄があり、メトリクスに Exemplar を持たせられる
   - Resource → Scope → 個々のデータ、という階層構造
     - サービス名などの共通属性は、まとめて 1 回だけ送ればよい
- OTLP 以外の形式でも送信は可能だが、情報の一部を失うことがある
   - 送信先がOTLPで受け取れるなら利用した方がよい

## Collector

テレメトリを受信・加工・送信する、アプリケーションとは独立したプロセス。

Collector を挟むと、次の利点がある。

- アプリケーションの設定を変えずに、送信先やフィルタを変更できる
- 送信のリトライやバッチ処理を Collector に任せ、アプリケーションの負荷を下げられる
- 機密情報のマスキングや属性の付与を一か所でまとめて行える
- Prometheus や Fluent Bit など、OpenTelemetry 以外の形式のデータも受け取れる

### コンポーネント

| コンポーネント | 役割 | 例 |
| --- | --- | --- |
| Receiver | テレメトリを受信する | `otlp`、`prometheus`、`filelog` |
| Processor | テレメトリを加工する | `batch`、`memory_limiter`、`attributes`、`tail_sampling` |
| Exporter | テレメトリを送信する | `otlp`、`otlphttp`、`prometheusremotewrite`、`debug` |
| Connector | パイプラインの出口と別のパイプラインの入口をつなぐ | `spanmetrics` (トレースからメトリクスを生成) |
| Extension | テレメトリ処理以外の機能を追加する | `health_check`、`pprof` |

### パイプライン

Receiver → Processor → Exporter の組み合わせを、シグナルごとにパイプラインとして定義する。

- Processor は書いた順に実行される
- `memory_limiter` は最初に、`batch` は最後のほうに置くのが推奨されている
- 定義しただけで `service.pipelines` に含めていないコンポーネントは、有効にならない

### 設定例

```yaml
receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
      http:
        endpoint: 0.0.0.0:4318

processors:
  memory_limiter:
    check_interval: 1s
    limit_percentage: 80
  attributes:
    actions:
      - key: user.email
        action: delete
  batch:

exporters:
  otlp:
    endpoint: tempo:4317
    tls:
      insecure: true
  prometheusremotewrite:
    endpoint: http://prometheus:9090/api/v1/write
  debug:

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [memory_limiter, attributes, batch]
      exporters: [otlp]
    metrics:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [prometheusremotewrite]
    logs:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [debug]
```

### ディストリビューション

Collector は、含めるコンポーネントによって複数の配布版がある。

| 配布版 | 内容 |
| --- | --- |
| Core (`otelcol`) | 基本的なコンポーネントのみ |
| Contrib (`otelcol-contrib`) | コミュニティ提供のコンポーネントを多数含む |
| 独自ビルド | OpenTelemetry Collector Builder (`ocb`) で、必要なコンポーネントだけを含めてビルドする |
| ベンダー版 | 各ベンダーが自社向けの設定やコンポーネントを追加したもの |

本番では、使うコンポーネントだけを含めた独自ビルドにすると、バイナリのサイズと攻撃対象領域を減らせる。

## 環境変数による設定

SDK の設定の多くは、言語にかかわらず共通の環境変数で指定できる。

| 環境変数 | 内容 | 例 |
| --- | --- | --- |
| `OTEL_SERVICE_NAME` | サービス名 | `order-service` |
| `OTEL_RESOURCE_ATTRIBUTES` | Resource の属性 | `deployment.environment.name=production` |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | OTLP の送信先 | `http://otel-collector:4318` |
| `OTEL_EXPORTER_OTLP_PROTOCOL` | OTLP の転送方式 | `grpc`、`http/protobuf` |
| `OTEL_TRACES_SAMPLER` | Sampler の種類 | `parentbased_traceidratio` |
| `OTEL_TRACES_SAMPLER_ARG` | Sampler の引数 (サンプリング率など) | `0.1` |
| `OTEL_PROPAGATORS` | 使用する Propagator | `tracecontext,baggage` |
| `OTEL_TRACES_EXPORTER` | トレースの Exporter | `otlp`、`console`、`none` |

環境変数で設定しておくと、コードを変えずに環境ごとの設定を切り替えられる。

## 導入の進め方

1. 自動計装を入れ、HTTP や DB の呼び出しがトレースとして見えることを確認する
2. `service.name` や環境名などの Resource を全サービスでそろえる
3. Collector を置き、アプリケーションからの送信先を Collector に向ける
4. ログへトレース ID を出力し、ログとトレースを紐づける
5. 業務上重要な処理に手動計装を追加する
6. データ量を見ながら、サンプリング率や保存期間を調整する

## 参考資料

- [OpenTelemetry Documentation](https://opentelemetry.io/docs/)
- [OpenTelemetry Specification](https://opentelemetry.io/docs/specs/otel/)
- [Semantic Conventions](https://opentelemetry.io/docs/specs/semconv/)
- [OpenTelemetry Collector](https://opentelemetry.io/docs/collector/)
- [Status](https://opentelemetry.io/status/)
- [W3C Trace Context](https://www.w3.org/TR/trace-context/)
