# Java 実装ガイドライン

Java のアプリケーションから RDB を使うときの、技術の選び方と実装の基準をまとめる。
SQL やトランザクションの共通のルールは [実装](./implementation.md) を、**[必須]** などの表記の意味は [前提](./README.md#前提) を参照する。

## 目次

- [前提と用語](#前提と用語)
- [技術選定](#技術選定)
- [共通のルール](#共通のルール)
- [MyBatis](#mybatis)
- [JPA / Hibernate](#jpa--hibernate)
- [テスト](#テスト)
- [チェックリスト](#チェックリスト)
- [参考資料](#参考資料)

## 前提と用語

### 前提

次の構成のアプリケーションを想定する。

- Spring Boot と Spring MVC を使い、1 つのリクエストを 1 つのスレッドで同期的に処理する
    - WebFlux と R2DBC による非同期の DB アクセスは扱わない
- コントローラー、サービス、マッパーまたはリポジトリの 3 層に分ける
- 1 つのアプリケーションから、1 つの RDB に接続する
    - 複数の DB にまたがるトランザクションは扱わない
- 設定の既定値はバージョンで変わるため、使う版のマニュアルで確かめる

### 技術の役割

次の技術はよく並べて語られるが、役割は異なる。アプリケーション側から順に示す。

| 層 | 技術 | 役割 |
|---|---|---|
| データアクセス | Spring Data JPA | インターフェースを定義すると、JPA を使うリポジトリの実装を自動で用意する |
| データアクセス | MyBatis | 自分で書いた SQL を実行し、引数や結果と Java のオブジェクトを対応付ける |
| データアクセス | Spring JDBC (`JdbcClient` など) | JDBC の接続の取得と解放、例外の変換などの定型処理を省く |
| ORM の仕様 | JPA (Jakarta Persistence) | `@Entity` や `EntityManager` などを定めた標準仕様。単体では動かない |
| ORM の実装 | Hibernate | JPA の代表的な実装。エンティティの操作から SQL を生成する |
| 接続の管理 | HikariCP | 接続を使い回すコネクションプール |
| 接続 | JDBC と JDBC ドライバー | Java から DB に接続する標準 API と、製品ごとの実装 |
| DB | MySQL、PostgreSQL、H2 など | データを保存する。H2 は Java で書かれた軽量な RDB で、メモリ上でも動く |
| テスト | Testcontainers | テスト中に、本番と同じ製品の DB をコンテナで起動する |

呼び出しの流れを次に示す。

```mermaid
flowchart TD
    App["アプリケーション (サービス)"]
    App --> SDJ["Spring Data JPA"]
    App --> MB["MyBatis"]
    App --> SJ["Spring JDBC"]
    SDJ --> JPA["JPA (仕様)"]
    JPA --> HB["Hibernate (実装)"]
    HB --> JDBC["JDBC (HikariCP から接続を取得)"]
    MB --> JDBC
    SJ --> JDBC
    JDBC --> Driver["JDBC ドライバー"]
    Driver --> DB[("DB")]
```


### 用語

| 用語 | 意味 |
|---|---|
| ORM | テーブルの行と、オブジェクトを対応付ける仕組み |
| エンティティ | JPA でテーブルに対応付けたクラス。`@Entity` を付ける |
| 永続化コンテキスト | 読み込んだエンティティを、JPA が管理する領域。通常はトランザクションごとに作られる |
| 変更の検出 (Dirty Checking) | 管理中のエンティティの値が変わると、`save` を呼ばなくても `UPDATE` が発行される仕組み |
| `flush` | 永続化コンテキストの変更を、SQL として DB に送ること。コミットではないため、ロールバックできる |
| `clear` | 永続化コンテキストを空にすること。送っていない変更は失われる |
| 遅延読み込み (`LAZY`) | 関連データを、実際に使うときに取得すること。対になる `EAGER` では、元のデータと一緒に取得する |
| JPQL | テーブルではなく、エンティティを対象に書く問い合わせ言語 |
| マッパー | MyBatis で、SQL に対応するメソッドを定義するインターフェース |
| DTO | 層の間でデータを渡すためのクラス。API の応答や、一覧の取得結果に使う |
| プロキシ | Spring が元のオブジェクトを包んで作る代理のオブジェクト。`@Transactional` の処理は、ここで行われる |

## 技術選定

### データアクセス

- **[必須]** 次の表をもとに、アプリケーションの特性で選び、理由を記録する

| 技術 | 向く場面 | 注意点 |
|---|---|---|
| MyBatis | 複雑な検索や集計が多い、既存の DB に合わせる、SQL を細かく調整したい | 単純な登録や更新でも SQL を書く。カラムの変更を SQL に反映する手間がある |
| Spring Data JPA (Hibernate) | 単純な登録、更新、取得が多い、業務ルールをオブジェクトで表したい、テーブルを自由に設計できる | 発行される SQL が見えにくい。永続化コンテキストや遅延読み込みの理解が必要になる |
| Spring JDBC | テーブルや SQL が少ない、依存を増やしたくない | 対応付けのコードが増えやすい |

迷った場合は、次の順で考える。

1. SQL を自分で制御する必要があるか、既存のテーブルに合わせるなら、MyBatis を選ぶ
1. テーブルを新しく設計し、単純な登録や更新が中心なら、Spring Data JPA を選ぶ
1. SQL が数個だけなら、Spring JDBC を選ぶ

- **[推奨]** 1 つのアプリケーションで使う技術は、原則として 1 つにする
    - JPA で更新し、複雑な検索だけ MyBatis を使う構成は、役割を明確に分けるなら採用してよい
    - 同じトランザクションの中で混ぜる場合は、JPA の変更を `flush` してから、ほかの技術で読み取る
- **[推奨]** JPA を使う場合は、標準の API を優先し、Hibernate 独自の機能は必要な箇所に限る

### 周辺の技術

※ TODO 本当にこれでいい...？

| 用途 | 採用するもの | 補足 |
|---|---|---|
| コネクションプール | HikariCP | Spring Boot の標準 |
| テスト用の DB | Testcontainers | 本番と同じ製品とバージョンを使う |
| 試作、学習、手元での確認用の DB | H2 | 本番の DB の代わりにはしない ([ADR-020](./adr.md#adr-020-h2-を本番の-db-の代わりにテストで使わない)) |

## 共通のルール

### 型の対応

| DB の型 | Java の型 | 注意点 |
|---|---|---|
| `BIGINT` | `Long` / `long` | NULL を許可するカラムでは `long` を使わない |
| `DECIMAL` / `NUMERIC` | `BigDecimal` | `new BigDecimal("0.1")` のように文字列から作る。値の比較には `compareTo` を使う |
| 日時型 | `Instant`、`OffsetDateTime`、`LocalDateTime` | `java.util.Date` を使わない。DB の型のタイムゾーンの有無と合わせる |
| 日付 | `LocalDate` | |
| 区分値 | `enum` | 並び順の番号ではなく、コードの文字列で保存する |

- **[必須]** 日時は UTC で読み書きする。JVM や DB 接続のタイムゾーンに結果が左右されないように、設定を明示する

### トランザクション

- **[必須]** `@Transactional` は、業務処理の単位であるサービスの public メソッドに付ける
- **[必須]** 同じクラスのメソッドから呼び出しても、`@Transactional` は効かないことに注意する
    - Spring の既定では、プロキシを経由した呼び出しだけが対象になるため
- **[必須]** 検査例外でもロールバックする場合は、`rollbackFor` を指定する
    - 既定では、`RuntimeException` と `Error` だけがロールバックの対象になる
- **[必須]** デッドロックなどの再試行は、トランザクションの外側で行う
    - 失敗したトランザクションの中で SQL だけを再実行しても、回復できない
- **[推奨]** 読み取りだけの処理には、`@Transactional(readOnly = true)` を付ける

```java
@Service
public class OrderService {

    private final OrderMapper orderMapper;

    public OrderService(OrderMapper orderMapper) {
        this.orderMapper = orderMapper;
    }

    @Transactional
    public void cancel(long orderId, long version) {
        int updated = orderMapper.updateStatus(orderId, "cancelled", version);
        if (updated == 0) {
            throw new OptimisticLockingFailureException("ほかの処理が先に更新しています");
        }
    }
}
```

### 接続とログ

- **[必須]** プールの最大数は、全インスタンスの合計が DB の最大接続数を超えないように決める
- **[推奨]** HikariCP の `maxLifetime` を、DB やネットワーク機器が接続を切るまでの時間より短くする
- **[推奨]** 開発環境では発行された SQL をログに出し、回数と内容を確かめる
- **[必須]** 本番のログに、バインドした値を出さない。個人情報や認証情報が残るため

### 層の分け方

- **[推奨]** マッパーやリポジトリを呼び出すのはサービスに限り、コントローラーから直接呼び出さない
- **[必須]** JPA のエンティティを、そのまま API の応答にしない。応答用のクラスに詰め替える
    - 公開しないカラムの漏えいと、意図しない遅延読み込みを防ぐため

## MyBatis

- **[必須]** 値には `#{}` を使う。`${}` は文字列をそのまま埋め込むため、値には使わない
    - カラム名などで `${}` が必要に見える場合も、`<choose>` で固定の文字列から選ぶ
    - 理由: [ADR-015](./adr.md#adr-015-入力値を連結して-sql-を組み立てない)
- **[必須]** 関連するデータを、`<association>` や `<collection>` の `select` 属性で 1 件ずつ取得しない
    - `JOIN` と `resultMap` か、`IN` でまとめて取得する
    - 理由: [ADR-017](./adr.md#adr-017-ループの中でクエリを発行しない)
- **[必須]** `<foreach>` に空のリストを渡さない。構文エラーになるため、呼び出す前に確かめる
- **[必須]** 更新と削除では、戻り値の件数を確かめる
- **[推奨]** 短い SQL はアノテーションに、動的な SQL や長い SQL は XML に書く
- **[推奨]** `mapUnderscoreToCamelCase` を有効にし、`member_id` と `memberId` を自動で対応付ける
- **[推奨]** `autoMappingUnknownColumnBehavior` は、開発環境では `WARNING` か `FAILING` にする
    - カラムとプロパティの対応付けの漏れを検出できる

次の例では、[テーブル定義の例](./design.md#テーブル定義の例) の `orders` に、`version` カラムと主キーの自動採番を加えている。

```java
@Mapper
public interface OrderMapper {

    List<OrderSummary> search(
            @Param("memberId") long memberId, @Param("sort") String sort);

    int insertAll(@Param("orders") List<NewOrder> orders);

    int updateStatus(
            @Param("orderId") long orderId,
            @Param("statusCode") String statusCode,
            @Param("version") long version);
}
```

```xml
<mapper namespace="com.example.order.OrderMapper">

  <!-- 並び順は固定の文字列から選び、入力値を埋め込まない -->
  <select id="search" resultType="com.example.order.OrderSummary">
    SELECT o.order_id, o.total_amount, m.name AS member_name
    FROM orders AS o
    INNER JOIN members AS m ON o.member_id = m.member_id
    WHERE o.member_id = #{memberId}
    ORDER BY
    <choose>
      <when test="sort == 'amount'">o.total_amount DESC, o.order_id</when>
      <otherwise>o.order_id</otherwise>
    </choose>
  </select>

  <!-- バルクインサート。行数の上限は、呼び出し側で分割して守る -->
  <insert id="insertAll">
    INSERT INTO orders (member_id, order_status_code, total_amount, ordered_at)
    VALUES
    <foreach collection="orders" item="o" separator=",">
      (#{o.memberId}, #{o.statusCode}, #{o.totalAmount}, #{o.orderedAt})
    </foreach>
  </insert>

  <!-- 楽観的ロック。更新件数が 0 なら、ほかの処理が先に更新している -->
  <update id="updateStatus">
    UPDATE orders
    SET order_status_code = #{statusCode}, version = version + 1
    WHERE order_id = #{orderId} AND version = #{version}
  </update>

</mapper>
```

## JPA / Hibernate

### エンティティ

- **[必須]** 関連の取得は、すべて `FetchType.LAZY` にする
    - `@ManyToOne` と `@OneToOne` の既定は `EAGER` で、使わないデータまで取得する
- **[必須]** 区分値の `enum` を、並び順の番号 (`EnumType.ORDINAL`) で保存しない
    - `enum` の並びを変えると、保存済みの値の意味がずれる。`@Enumerated` の既定は `ORDINAL` なので注意する
    - DB のコードが定数名と同じなら `EnumType.STRING` を、違うなら `AttributeConverter` を使う
- **[必須]** 同時に更新されうるエンティティには、`@Version` で楽観的ロックをかける
- **[推奨]** 双方向の関連は、必要な場合だけにする
- **[推奨]** エンティティに Lombok の `@Data` を付けない
    - 自動生成の `equals`、`hashCode`、`toString` が、遅延読み込みや無限ループを起こすことがある

```java
@Entity
@Table(name = "orders")
public class Order {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "order_id")
    private Long orderId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "member_id", nullable = false)
    private Member member;

    @Convert(converter = OrderStatusConverter.class)
    @Column(name = "order_status_code", nullable = false, length = 20)
    private OrderStatus status;

    @Column(name = "total_amount", nullable = false, precision = 12, scale = 0)
    private BigDecimal totalAmount;

    @Column(name = "ordered_at", nullable = false)
    private Instant orderedAt;

    @Version
    @Column(name = "version", nullable = false)
    private long version;

    protected Order() {
        // JPA が使う
    }

    public void cancel() {
        if (status != OrderStatus.PENDING) {
            throw new IllegalStateException("支払い待ちの注文だけを取り消せます");
        }
        status = OrderStatus.CANCELLED;
    }
}
```

```java
// DB のコード ('pending' など) と enum を対応付ける
@Converter
public class OrderStatusConverter implements AttributeConverter<OrderStatus, String> {

    @Override
    public String convertToDatabaseColumn(OrderStatus status) {
        return status == null ? null : status.name().toLowerCase(Locale.ROOT);
    }

    @Override
    public OrderStatus convertToEntityAttribute(String code) {
        return code == null ? null : OrderStatus.valueOf(code.toUpperCase(Locale.ROOT));
    }
}
```

### 取得

- **[必須]** 関連データを使う一覧では、`JOIN FETCH`、`@EntityGraph`、バッチ取得のいずれかで N+1 を防ぐ
    - 理由: [ADR-017](./adr.md#adr-017-ループの中でクエリを発行しない)
- **[必須]** 1 対多の `JOIN FETCH` とページングを、同時に使わない
    - Hibernate は全件をメモリに読み込んでからページを切り出すため、先に ID だけをページングし、次に関連を取得する
- **[推奨]** 参照だけの一覧は、エンティティではなく、必要なカラムだけの DTO で取得する
- **[必須]** `@Query` でも値はパラメーターで渡し、文字列連結で組み立てない

```java
public interface OrderRepository extends JpaRepository<Order, Long> {

    // 注文と会員を 1 回のクエリで取得する
    @Query("SELECT o FROM Order o JOIN FETCH o.member WHERE o.status = :status")
    List<Order> findWithMemberByStatus(@Param("status") OrderStatus status);

    // 必要なカラムだけを取得する
    @Query("""
            SELECT new com.example.order.OrderSummary(o.orderId, o.totalAmount, m.name)
            FROM Order o JOIN o.member m
            WHERE m.memberId = :memberId
            ORDER BY o.orderId
            """)
    List<OrderSummary> findSummaries(@Param("memberId") long memberId);
}
```

### 更新

- **[必須]** 大量の登録で、`saveAll` がまとめて送ると思い込まない。発行された SQL を確かめる
    - Hibernate は、ID の生成が `IDENTITY` のときに `INSERT` をバッチ化しない
    - `SEQUENCE` を使える製品では、`SEQUENCE` と `hibernate.jdbc.batch_size` を組み合わせる
    - 使えない製品では、Spring JDBC や MyBatis でバルクインサートを行う
    - 理由: [ADR-018](./adr.md#adr-018-大量の登録を-1-行ずつ行わない)
- **[必須]** 件数が多い処理では、一定の件数ごとに `flush` と `clear` を行い、メモリの増加を防ぐ
- **[必須]** `@Modifying` の一括更新では、読み込み済みのエンティティと `@Version` の値が更新されないため、注意する
    - `clearAutomatically` などで、古い状態のエンティティを使い続けないようにする

### 設定

- **[必須]** 本番では `spring.jpa.hibernate.ddl-auto` を `validate` か `none` にし、JPA にスキーマを変更させない ([スキーマ変更](./schema-change.md))
- **[推奨]** `spring.jpa.open-in-view` を `false` にする
    - 有効だと、画面や応答を作る間も遅延読み込みができ、N+1 に気づきにくく、接続も長く占有する

```yaml
spring:
  jpa:
    open-in-view: false
    hibernate:
      ddl-auto: validate
    properties:
      hibernate.jdbc.time_zone: UTC
```

## テスト

テスト用の DB は、何を確かめるテストかで選ぶ。

| テストの対象 | 使う DB | 理由 |
|---|---|---|
| サービスの業務ロジック | なし (マッパーやリポジトリをモックにする) | 確かめたいのは条件分岐や計算で、SQL ではない |
| マッパー、リポジトリ、マイグレーション | 本番と同じ製品の DB | 製品の違いが、SQL の結果に影響する |
| 手元での素早い確認 | H2 でもよい | 標準的な SQL だけなら、製品の違いが影響しにくい |

- **[必須]** SQL やマッピングのテストは、Testcontainers などで本番と同じ製品の DB を使って行う
    - 理由: [ADR-020](./adr.md#adr-020-h2-を本番の-db-の代わりにテストで使わない)
- **[検討]** 手元での確認の補助として、H2 を使ってよい。次の両方を満たす場合に限る
    - CI などで、本番と同じ製品の DB でもテストしている
    - 対象の SQL が、UPSERT、製品固有の関数、照合順序に左右される検索、ロックを使っていない
- **[必須]** テスト用の DB にも、本番と同じマイグレーションを適用する
- **[必須]** 本番と同じ製品の DB を使うテストでは、`@DataJpaTest` や `@MybatisTest` が接続先を組み込みの DB に置き換えないように設定する
    - `@AutoConfigureTestDatabase(replace = Replace.NONE)` を付ける
- **[推奨]** JPA のテストでは、検証の前に `flush` と `clear` を行う
    - 行わないと、SQL が発行されず制約違反に気づけないことや、メモリ上の値を検証してしまうことがある
- **[推奨]** 一覧の取得では、件数を増やしてもクエリの回数が変わらないことをテストする

## チェックリスト

- [ ] データアクセスの技術を選んだ理由を記録している
- [ ] MyBatis の `${}` に入力値を渡していない
- [ ] 更新件数か `@Version` で、更新の競合を検出している
- [ ] `@Transactional` が、プロキシ経由で呼ばれる public メソッドに付いている
- [ ] JPA の関連がすべて `LAZY` で、N+1 が起きていない
- [ ] 本番で、JPA のスキーマ自動更新が無効になっている
- [ ] 大量の登録で、発行された SQL の数を確かめた
- [ ] 本番と同じ製品の DB でテストしている
- [ ] 本番のログに、バインドした値が出ない

## 参考資料

- [Spring Framework: Data Access](https://docs.spring.io/spring-framework/reference/data-access.html)
- [Spring Data JPA](https://docs.spring.io/spring-data/jpa/reference/)
- [Hibernate ORM](https://hibernate.org/orm/documentation/)
- [MyBatis](https://mybatis.org/mybatis-3/)
- [HikariCP](https://github.com/brettwooldridge/HikariCP)
- [Testcontainers for Java](https://java.testcontainers.org/)
- [H2 の互換モード](https://www.h2database.com/html/features.html#compatibility_modes)
