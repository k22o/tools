# コーディングルール サンプル集

[コーディングルール](./coding-rule.md) のうち、文章だけではわかりにくい項目について、悪い例とよい例を示す。
サンプルは Java で書く。言語固有の機能を説明する場合のみ TypeScript を使う。

各サンプルは独立している。`Money` などのクラスは説明用で、例ごとに必要なメソッドだけを想定している。
説明に関係しない `equals` / `hashCode` やドキュメントコメントは、省略している場合がある。

## 目次

- [型・変数](#型変数)
    - [意味のある値を型で表現する](#意味のある値を型で表現する)
    - [コレクションを immutable に保つ](#コレクションを-immutable-に保つ)
    - [null の代わりに Optional や空のコレクションを返す](#null-の代わりに-optional-や空のコレクションを返す)
- [構文](#構文)
    - [同じ switch 文を複数箇所に書かない](#同じ-switch-文を複数箇所に書かない)
    - [switch の網羅性をコンパイラにチェックさせる](#switch-の網羅性をコンパイラにチェックさせる)
    - [for 文をコレクション操作で書く](#for-文をコレクション操作で書く)
- [クラス](#クラス)
    - [完全コンストラクタ](#完全コンストラクタ)
    - [インスタンス変数を書き換えず、新しいインスタンスを作る](#インスタンス変数を書き換えず新しいインスタンスを作る)
    - [Tell, Don't Ask](#tell-dont-ask)
    - [継承よりコンポジションを優先する](#継承よりコンポジションを優先する)
- [メソッド](#メソッド)
    - [フラグ引数を避ける](#フラグ引数を避ける)
    - [コマンド・クエリ分離 (CQS)](#コマンドクエリ分離-cqs)
    - [出力引数を使わない](#出力引数を使わない)
- [エラー処理・例外](#エラー処理例外)
    - [例外を握りつぶさず、cause を保持する](#例外を握りつぶさずcause-を保持する)
    - [例外を制御フローの代わりに使わない](#例外を制御フローの代わりに使わない)
- [モジュール性を高める工夫](#モジュール性を高める工夫)
    - [private コンストラクタ + ファクトリメソッド](#private-コンストラクタ--ファクトリメソッド)
    - [依存をコンストラクタで注入する](#依存をコンストラクタで注入する)
- [設計原則](#設計原則)
    - [デメテルの法則](#デメテルの法則)
    - [DRY: 見た目が似ているだけのコードは共通化しない](#dry-見た目が似ているだけのコードは共通化しない)
- [テスト](#テスト)
    - [現在日付を引数で受け取り、テストを決定的にする](#現在日付を引数で受け取りテストを決定的にする)
- [セキュリティ](#セキュリティ)
    - [SQL をプレースホルダで組み立てる](#sql-をプレースホルダで組み立てる)

## 型・変数

### 意味のある値を型で表現する

金額や数量を `int` のまま扱うと、引数の順番を取り違えても気づけない。
また、負の金額などの不正な値も、あらゆる場所でチェックが必要になる。

悪い例:

```java
int calculateTotal(int unitPrice, int quantity, int discountAmount) {
    return unitPrice * quantity - discountAmount;
}

// quantity と discountAmount を逆に渡しても、コンパイルが通ってしまう
calculateTotal(unitPrice, discountAmount, quantity);
```

よい例:

```java
/** 金額を表す Value Object。0 以上であることを保証する。 */
record Money(int amount) {
    Money {
        if (amount < 0) {
            throw new IllegalArgumentException("金額は 0 以上である必要があります: " + amount);
        }
    }

    Money multiply(Quantity quantity) {
        return new Money(Math.multiplyExact(amount, quantity.value()));
    }

    Money subtract(Money other) {
        return new Money(amount - other.amount);
    }
}

/** 数量を表す Value Object。1 以上であることを保証する。 */
record Quantity(int value) {
    Quantity {
        if (value < 1) {
            throw new IllegalArgumentException("数量は 1 以上である必要があります: " + value);
        }
    }
}

// 型が違うので、引数を取り違えるとコンパイルエラーになる
final Money total = unitPrice.multiply(quantity).subtract(discountAmount);
```

### コレクションを immutable に保つ

内部のリストをそのまま返すと、呼び出し側が自由に変更できてしまう。
その結果、クラスが守るべきルール (上限数など) を迂回される。

悪い例:

```java
class Party {
    private final List<Member> members = new ArrayList<>();

    List<Member> getMembers() {
        return members; // 外部から add / remove できてしまう
    }
}

// 上限人数のチェックを経由せずに追加できる
party.getMembers().add(newMember);
```

よい例:

```java
/** パーティを表すファーストクラスコレクション。メンバーの上限数を保証する。 */
final class Party {
    private static final int MAX_MEMBER_COUNT = 4;

    private final List<Member> members;

    Party(List<Member> members) {
        if (members.size() > MAX_MEMBER_COUNT) {
            throw new IllegalArgumentException("メンバーは " + MAX_MEMBER_COUNT + " 人までです");
        }
        this.members = List.copyOf(members); // 防御的コピー
    }

    boolean isFull() {
        return members.size() >= MAX_MEMBER_COUNT;
    }

    /** メンバーを追加した、新しいパーティを返す。 */
    Party add(Member newMember) {
        if (isFull()) {
            throw new PartyFullException(); // 業務上ありうるエラーは専用の例外で表す
        }
        final List<Member> added = new ArrayList<>(members);
        added.add(newMember);
        return new Party(added);
    }

    List<Member> members() {
        return members; // List.copyOf() で作ったリストは変更できない
    }
}
```

### null の代わりに Optional や空のコレクションを返す

null を返すと、呼び出し側が null チェックを忘れたときに `NullPointerException` が発生する。

悪い例:

```java
User findById(UserId id) {
    return users.get(id); // 見つからない場合は null
}

List<Order> findOrders(UserId id) {
    if (!orders.containsKey(id)) {
        return null;
    }
    return orders.get(id);
}

// null チェックを忘れると落ちる
findById(id).name();
```

よい例:

```java
/** ユーザーを検索する。見つからない場合は空の Optional を返す。 */
Optional<User> findById(UserId id) {
    return Optional.ofNullable(users.get(id));
}

/** 注文を検索する。注文がない場合は空のリストを返す。 */
List<Order> findOrders(UserId id) {
    return List.copyOf(orders.getOrDefault(id, List.of()));
}

// 「見つからない場合」の扱いを、呼び出し側が型で意識できる
final String name = findById(id)
        .map(User::name)
        .orElse("ゲスト");
```

## 構文

### 同じ switch 文を複数箇所に書かない

同じ条件の switch 文が複数箇所にあると、種類を追加したときに一部の修正を忘れやすい。

悪い例:

```java
// 料金計算クラス
int fee(String memberType) {
    switch (memberType) {
        case "GOLD":   return 500;
        case "SILVER": return 800;
        default:       return 1000;
    }
}

// ポイント計算クラス (別ファイル)
double pointRate(String memberType) {
    switch (memberType) {
        case "GOLD":   return 0.05;
        case "SILVER": return 0.03;
        default:       return 0.01;
        // PLATINUM を追加したとき、こちらの修正を忘れても気づけない
    }
}
```

よい例 (interface による Strategy パターン):

```java
/** 会員種別ごとの料金ルール。種別を追加するときは、このインターフェースを実装する。 */
interface MemberPlan {
    Money fee();
    PointRate pointRate();
}

final class GoldPlan implements MemberPlan {
    private static final Money FEE = new Money(500);
    private static final PointRate POINT_RATE = new PointRate(0.05);

    public Money fee() { return FEE; }
    public PointRate pointRate() { return POINT_RATE; }
}

final class SilverPlan implements MemberPlan {
    private static final Money FEE = new Money(800);
    private static final PointRate POINT_RATE = new PointRate(0.03);

    public Money fee() { return FEE; }
    public PointRate pointRate() { return POINT_RATE; }
}

final class RegularPlan implements MemberPlan {
    private static final Money FEE = new Money(1000);
    private static final PointRate POINT_RATE = new PointRate(0.01);

    public Money fee() { return FEE; }
    public PointRate pointRate() { return POINT_RATE; }
}

/** 会員種別とプランの対応。種別からプランを選ぶ処理は、ここ 1 か所に集約する。 */
enum MemberType {
    GOLD(new GoldPlan()),
    SILVER(new SilverPlan()),
    REGULAR(new RegularPlan());

    private final MemberPlan plan;

    MemberType(MemberPlan plan) {
        this.plan = plan;
    }

    MemberPlan plan() {
        return plan;
    }
}

// 呼び出し側は種別ごとの違いを意識しない
final Money fee = member.type().plan().fee();
```

- 新しい種別を追加するときは、クラスを 1 つ追加し、`MemberType` に 1 行足すだけで済む
- 実装し忘れたメソッドがあれば、コンパイルエラーで気づける

### switch の網羅性をコンパイラにチェックさせる

Enum の値を追加したとき、switch の修正漏れをコンパイラに検出させる。

悪い例 (TypeScript):

```typescript
type Status = "draft" | "published" | "archived";

function label(status: Status): string {
  switch (status) {
    case "draft":
      return "下書き";
    case "published":
      return "公開中";
    default:
      return ""; // "archived" の対応漏れに気づけない
  }
}
```

よい例 (TypeScript):

```typescript
type Status = "draft" | "published" | "archived";

function label(status: Status): string {
  switch (status) {
    case "draft":
      return "下書き";
    case "published":
      return "公開中";
    case "archived":
      return "アーカイブ";
    default: {
      // すべてのケースを処理していれば、status は never 型になる
      // ケースが漏れていると、ここでコンパイルエラーになる
      const unreachable: never = status;
      throw new Error(`未対応のステータスです: ${unreachable}`);
    }
  }
}
```

Java では、`default` を書かない switch 式を使うと同じ効果が得られる。

```java
String label(Status status) {
    return switch (status) {
        case DRAFT -> "下書き";
        case PUBLISHED -> "公開中";
        case ARCHIVED -> "アーカイブ";
        // ケースが漏れていると、コンパイルエラーになる
    };
}
```

### for 文をコレクション操作で書く

悪い例:

```java
List<String> names = new ArrayList<>();
for (Member member : members) {
    if (member.isActive()) {
        if (member.age() >= ADULT_AGE) {
            names.add(member.name());
        }
    }
}
```

よい例 (continue で早期に次のループへ進める):

```java
final List<String> names = new ArrayList<>();
for (Member member : members) {
    if (member.isInactive()) {
        continue;
    }
    if (member.isMinor()) {
        continue;
    }
    names.add(member.name());
}
```

よりよい例 (コレクション操作で書く):

```java
final List<String> names = members.stream()
        .filter(Member::isActive)
        .filter(Member::isAdult)
        .map(Member::name)
        .toList();
```

## クラス

### 完全コンストラクタ

デフォルトコンストラクタと setter で値を詰めると、一部の値が未設定のインスタンスを作れてしまう。

悪い例:

```java
class Email {
    private String value;

    Email() {}

    void setValue(String value) {
        this.value = value;
    }
}

final Email email = new Email(); // value が null のまま使えてしまう
email.setValue("invalid");       // 不正な形式でも設定できてしまう
```

よい例:

```java
/** メールアドレスを表す Value Object。形式が正しいことを保証する。 */
record Email(String value) {
    private static final Pattern FORMAT = Pattern.compile("^[^@\\s]+@[^@\\s]+$");

    Email {
        Objects.requireNonNull(value, "メールアドレスは必須です");
        if (!FORMAT.matcher(value).matches()) {
            throw new IllegalArgumentException("メールアドレスの形式が不正です");
        }
    }
}
```

- インスタンスが存在する時点で、値の正しさは保証されている
- 使う側で毎回バリデーションする必要がなくなる

### インスタンス変数を書き換えず、新しいインスタンスを作る

悪い例:

```java
class Money {
    private int amount;

    void add(Money other) {
        this.amount += other.amount; // 同じインスタンスを共有している箇所すべてに影響する
    }
}
```

よい例:

```java
final class Money {
    private final int amount;

    Money(int amount) {
        this.amount = amount;
    }

    /** 加算した結果を、新しいインスタンスとして返す。 */
    Money add(Money other) {
        return new Money(this.amount + other.amount);
    }
}
```

### Tell, Don't Ask

データを取り出して外側で判断すると、同じ判断ロジックが複数箇所に散らばる。

悪い例:

```java
// 呼び出し側でポイントの値を取り出し、判断と計算をしている
if (point.getValue() < usage.getValue()) {
    throw new InsufficientPointException();
}
final Point remaining = new Point(point.getValue() - usage.getValue());
```

よい例:

```java
/** ポイント残高。0 以上であることを保証する。 */
final class Point {
    private final int value;

    Point(int value) {
        if (value < 0) {
            throw new IllegalArgumentException("ポイントは 0 以上である必要があります");
        }
        this.value = value;
    }

    boolean canUse(Point usage) {
        return value >= usage.value;
    }

    /** ポイントを使用した後の残高を返す。 */
    Point use(Point usage) {
        if (!canUse(usage)) {
            throw new InsufficientPointException(); // 業務上ありうるエラーは専用の例外で表す
        }
        return new Point(value - usage.value);
    }
}

// 呼び出し側は「使う」と伝えるだけ
final Point remaining = point.use(usage);
```

### 継承よりコンポジションを優先する

共通化だけを目的に継承すると、親クラスの変更がすべての子クラスに波及する。

悪い例:

```java
// ログ出力を共通化したいだけで継承している
class LoggingService {
    protected void log(String message) { /* ... */ }
}

class OrderService extends LoggingService { /* ... */ }
class PaymentService extends LoggingService { /* ... */ }
```

よい例:

```java
// 必要な機能を部品として持つ
final class OrderService {
    private final Logger logger;

    OrderService(Logger logger) {
        this.logger = logger;
    }
}
```

- `OrderService` は `LoggingService` の一種 (is-a) ではないため、継承は不適切
- 部品として持てば、差し替えやテストもしやすい

## メソッド

### フラグ引数を避ける

悪い例:

```java
// 呼び出し側を見ても、true が何を意味するかわからない
void sendNotification(User user, boolean isUrgent) {
    if (isUrgent) {
        // SMS で通知
    } else {
        // メールで通知
    }
}

sendNotification(user, true);
```

よい例:

```java
void notifyBySms(User user) { /* ... */ }

void notifyByEmail(User user) { /* ... */ }

notifyBySms(user);
```

- 処理の種類が増える場合は、[Strategy パターン](#同じ-switch-文を複数箇所に書かない)を検討する

### コマンド・クエリ分離 (CQS)

状態を変更しつつ値も返すメソッド (モディファイア) は、戻り値だけが欲しい場面で呼ぶと、副作用まで起きてしまう。

悪い例:

```java
/** 引き落としを行い、引き落とし後の残高を返す。 */
Money withdraw(Money amount) {
    this.balance = balance.subtract(amount);
    return balance;
}

// 引き落とし後の残高を画面に表示したいだけでも、呼ぶたびに引き落とされる
```

よい例:

```java
/** コマンド: 引き落としを行う。値は返さない。 */
void withdraw(Money amount) {
    this.balance = balance.subtract(amount);
}

/** クエリ: 残高を返す。状態は変更しない。 */
Money balance() {
    return balance;
}
```

- 口座は Entity なので、状態の変更 (インスタンス変数の書き換え) を許容している
    - 書き換えを必ず避けるのは Value Object の場合
- `Stack#pop()` など、慣習としてモディファイアになっているものは許容する

### 出力引数を使わない

悪い例:

```java
// 引数の list が書き換わることが、シグネチャから読み取れない
void addTax(List<Money> prices) {
    for (int i = 0; i < prices.size(); i++) {
        prices.set(i, prices.get(i).multiply(TAX_RATE));
    }
}
```

よい例:

```java
/** 税込価格のリストを返す。引数のリストは変更しない。 */
List<Money> withTax(List<Money> prices) {
    return prices.stream()
            .map(price -> price.multiply(TAX_RATE))
            .toList();
}
```

## エラー処理・例外

### 例外を握りつぶさず、cause を保持する

悪い例:

```java
void cancel(OrderId id) {
    try {
        repository.delete(id);
    } catch (IOException e) {
        // 何もしない: 障害が起きても気づけない
    }
}

void cancel(OrderId id) {
    try {
        repository.delete(id);
    } catch (IOException e) {
        // 元の例外が失われ、原因を調査できない
        throw new OrderCancelException("注文の取り消しに失敗しました");
    }
}
```

よい例:

```java
void cancel(OrderId id) {
    try {
        repository.delete(id);
    } catch (IOException e) {
        // 元の例外を cause として渡し、スタックトレースを残す
        throw new OrderCancelException("注文の取り消しに失敗しました: id=" + id, e);
    }
}
```

### 例外を制御フローの代わりに使わない

悪い例:

```java
// 存在チェックの代わりに例外を使っている
boolean isRegistered(UserId userId) {
    try {
        repository.getById(userId); // 見つからないと NotFoundException を投げる
        return true;
    } catch (NotFoundException e) {
        return false;
    }
}
```

よい例:

```java
boolean isRegistered(UserId userId) {
    return repository.existsById(userId);
}
```

- 例外は「想定外の事態」を伝える手段であり、通常の分岐に使うと読みにくく、性能も落ちる

## モジュール性を高める工夫

### private コンストラクタ + ファクトリメソッド

生成方法が複数ある場合、`new` の呼び出し側に初期化ロジックが散らばりやすい。

悪い例:

```java
// 生成ロジックが呼び出し側に散らばっている
final GiftPoint welcomePoint = new GiftPoint(3000);    // 入会特典
final GiftPoint campaignPoint = new GiftPoint(500);    // キャンペーン
```

よい例:

```java
/** プレゼントするポイント。生成はファクトリメソッドからのみ行う。 */
final class GiftPoint {
    private static final int WELCOME_POINT = 3000;
    private static final int CAMPAIGN_POINT = 500;

    private final int value;

    private GiftPoint(int value) {
        if (value < 0) {
            throw new IllegalArgumentException("ポイントは 0 以上である必要があります");
        }
        this.value = value;
    }

    /** 入会特典のポイントを生成する。 */
    static GiftPoint forWelcome() {
        return new GiftPoint(WELCOME_POINT);
    }

    /** キャンペーン特典のポイントを生成する。 */
    static GiftPoint forCampaign() {
        return new GiftPoint(CAMPAIGN_POINT);
    }
}

final GiftPoint welcomePoint = GiftPoint.forWelcome();
```

- 「どんな値で生成されるか」が 1 つのクラスに集約される
- メソッド名で生成の目的がわかる

### 依存をコンストラクタで注入する

悪い例:

```java
class OrderService {
    // 具象クラスを直接生成しているため、DB なしではテストできない
    private final MySqlOrderRepository repository = new MySqlOrderRepository();
}
```

よい例:

```java
/** 注文の永続化を抽象化したインターフェース。 */
interface OrderRepository {
    void save(Order order);
}

final class OrderService {
    private final OrderRepository repository;

    OrderService(OrderRepository repository) {
        this.repository = repository;
    }
}

// 本番では MySQL の実装を、テストではインメモリの実装を渡せる
new OrderService(new MySqlOrderRepository(dataSource));
new OrderService(new InMemoryOrderRepository());
```

## 設計原則

### デメテルの法則

悪い例:

```java
// 呼び出し側が Order -> Customer -> Address -> City の構造を知りすぎている
final City city = order.getCustomer().getAddress().getCity();
```

よい例:

```java
final class Order {
    private final Customer customer;

    /** 配送先の都市を返す。 */
    City shippingCity() {
        return customer.shippingCity();
    }
}

final City city = order.shippingCity();
```

- 内部構造が変わっても、影響が `Order` と `Customer` の中に閉じる

### DRY: 見た目が似ているだけのコードは共通化しない

悪い例:

```java
// 「送料」と「手数料」は計算式が同じに見えるため、共通化している
static Money calculateCharge(Money price) {
    return price.isGreaterThan(new Money(3000)) ? Money.ZERO : new Money(500);
}
```

送料の条件だけ変わったとき、手数料まで影響を受ける。または、フラグ引数が増えていく。

よい例:

```java
/** 送料。3,000 円を超える注文は無料。 */
final class ShippingFee {
    private static final Money FREE_THRESHOLD = new Money(3000);
    private static final Money FEE = new Money(500);

    Money calculate(Money price) {
        return price.isGreaterThan(FREE_THRESHOLD) ? Money.ZERO : FEE;
    }
}

/** 決済手数料。3,000 円を超える注文は無料。 */
final class PaymentFee {
    private static final Money FREE_THRESHOLD = new Money(3000);
    private static final Money FEE = new Money(500);

    Money calculate(Money price) {
        return price.isGreaterThan(FREE_THRESHOLD) ? Money.ZERO : FEE;
    }
}
```

- 送料と手数料は、変更される理由 (ビジネスルール) が異なるため、別の知識として扱う

## テスト

### 現在日付を引数で受け取り、テストを決定的にする

悪い例:

```java
class Coupon {
    boolean isExpired() {
        // 実行日によって結果が変わるため、テストが不安定になる
        return LocalDate.now().isAfter(expirationDate);
    }
}
```

よい例:

```java
final class Coupon {
    private final LocalDate expirationDate;

    Coupon(LocalDate expirationDate) {
        this.expirationDate = expirationDate;
    }

    /** 指定した日時点で期限切れかどうかを返す。 */
    boolean isExpiredAt(LocalDate today) {
        return today.isAfter(expirationDate);
    }
}

// 呼び出し側は、コンストラクタで注入された Clock から現在日付を取得する
// テストでは Clock.fixed(...) を渡せば、日付を固定できる
final LocalDate today = LocalDate.now(clock);
coupon.isExpiredAt(today);
```

テスト (Arrange・Act・Assert の構成):

```java
@Test
void 有効期限の翌日には期限切れになる() {
    // Arrange
    final Coupon coupon = new Coupon(LocalDate.of(2026, 12, 31));

    // Act
    final boolean expired = coupon.isExpiredAt(LocalDate.of(2027, 1, 1));

    // Assert
    assertTrue(expired);
}

@Test
void 有効期限の当日は期限切れにならない() {
    final Coupon coupon = new Coupon(LocalDate.of(2026, 12, 31));

    final boolean expired = coupon.isExpiredAt(LocalDate.of(2026, 12, 31));

    assertFalse(expired);
}
```

## セキュリティ

### SQL をプレースホルダで組み立てる

悪い例:

```java
// name に「' OR '1'='1」を渡されると、全件取得されてしまう
final String sql = "SELECT * FROM users WHERE name = '" + name + "'";
final ResultSet resultSet = statement.executeQuery(sql);
```

よい例:

```java
final String sql = "SELECT * FROM users WHERE name = ?";
try (PreparedStatement statement = connection.prepareStatement(sql)) {
    // 値は SQL 文と分離してパラメータとして渡されるため、SQL の構文として解釈されない
    statement.setString(1, name);
    try (ResultSet resultSet = statement.executeQuery()) {
        // ...
    }
}
```
