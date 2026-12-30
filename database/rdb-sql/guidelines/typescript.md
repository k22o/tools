# JavaScript / TypeScript 実装ガイドライン

Node.js のアプリケーションから RDB を使うときの、技術の選び方と実装の基準をまとめる。
SQL やトランザクションの共通のルールは [実装](./implementation.md) を、**[必須]** などの表記の意味は [前提](./README.md#前提) を参照する。

## 目次

- [前提と用語](#前提と用語)
- [技術選定](#技術選定)
- [値の扱い](#値の扱い)
- [SQL の組み立て](#sql-の組み立て)
- [非同期処理とトランザクション](#非同期処理とトランザクション)
- [接続](#接続)
- [実装例](#実装例)
- [スキーマの管理](#スキーマの管理)
- [テスト](#テスト)
- [チェックリスト](#チェックリスト)
- [参考資料](#参考資料)

## 前提と用語

### 前提

- Node.js のサーバー側の処理を対象とする
    - ブラウザーで動くコードから、DB に直接接続しない
- 1 つのアプリケーションから、1 つの RDB に接続する
- ライブラリの API や既定値は、メジャーバージョンで大きく変わることがある。使う版のマニュアルで確かめる

### 技術の役割

| 層 | 技術 | 役割 |
|---|---|---|
| ORM | Prisma | 専用のスキーマ定義から、型の付いたクライアントを使えるようにする |
| ORM / クエリビルダー | Drizzle | TypeScript で定義したテーブルをもとに、SQL に近い書き方で型安全に組み立てる |
| ドライバー | `mysql2`、`pg` | DB に接続し、SQL を実行する。コネクションプールも備える |
| 入力の検証 | Zod など | 外部から受け取った値の型と形式を、実行時に確かめる |
| テスト | Testcontainers | テスト中に、本番と同じ製品の DB をコンテナで起動する |

```mermaid
flowchart TD
    App["アプリケーション (サービス)"]
    App --> ORM["Prisma / Drizzle"]
    App --> Driver["ドライバー (mysql2 / pg)"]
    ORM --> Driver
    Driver --> DB[("DB")]
```

## 技術選定

- **[推奨]** TypeScript を使い、`strict` を有効にする
    - JavaScript で書く場合も、実行時の検証と、このガイドラインのほかのルールは同じように守る
- **[必須]** データアクセスの技術は、次の表をもとにアプリケーションの特性で選び、理由を記録する

| 技術 | 向く場面 | 注意点 |
|---|---|---|
| Prisma | 単純な登録、更新、取得が多い、スキーマ定義から型と移行の手順をまとめて管理したい | 発行される SQL が見えにくい。メジャーバージョンの更新で API が大きく変わることがある |
| Drizzle | SQL を意識して書きたい、複雑な検索と型安全を両立したい | SQL の知識が前提になる |
| ドライバーを直接使う | SQL が数個だけ、依存を増やしたくない | 結果の型は自分で付けるため、実際の値とずれることがある |

迷った場合は、SQL を自分で制御したいなら Drizzle、単純な登録や取得が中心なら Prisma を選ぶ。

- **[推奨]** 1 つのアプリケーションで使う技術は、原則として 1 つにする
- **[必須]** 使う DB の製品に対応しているかを、選ぶ前に確かめる

## 値の扱い

### 型の対応

JavaScript の `number` は、2 の 53 乗を超える整数や、10 進数の小数を正確に表せない。

| DB の型 | JavaScript の型 | 注意点 |
|---|---|---|
| `BIGINT` | `bigint` または `string` | `number` では大きな値が丸められる |
| `DECIMAL` / `NUMERIC` | `string` または 10 進数のライブラリの型 | `Number()` や `parseFloat()` で変換しない |
| 日時型 | `Date` など | `Date` の精度はミリ秒までで、マイクロ秒は失われる |
| 日付 | `string` (`'2026-01-01'`) | `Date` に変換すると、タイムゾーンで日付がずれることがある |

- **[必須]** `BIGINT` と `DECIMAL` を `number` で受け取らない
    - 件数の集計など、2 の 53 乗を超えないと明らかな整数は、例外としてよい
- **[必須]** ドライバーが返す型を、製品と設定ごとに確かめる
    - `pg` は、`BIGINT` と `NUMERIC` を既定で `string` として返す
    - `mysql2` は、既定で `BIGINT` を `number` として返す。`supportBigNumbers` と `bigNumberStrings` を有効にする
- **[必須]** API の応答では、`BIGINT` の ID を `string` で返す
    - `JSON.stringify` は `bigint` を変換できず、エラーになる
- **[必須]** 日時は UTC で読み書きし、接続のタイムゾーンを明示する
    - `mysql2` の `timezone` の既定は、実行環境のタイムゾーン (`local`) である

### `undefined` と `null`

- **[必須]** 検索、更新、削除の条件に、`undefined` を渡さない。値があることを先に確かめる
    - ライブラリやバージョンによっては条件が無視され、全件が対象になる
    - 任意の条件は、値がある場合だけ条件を加える処理を明示する
- **[必須]** `undefined` は「指定なし」、`null` は「DB の NULL」として使い分ける

### 実行時の検証

- **[必須]** 外部から受け取った値は、Zod などで型と形式を検証してから使う
    - TypeScript の型は実行時には残らず、`as` による型の指定は値を検証しない

## SQL の組み立て

- **[必須]** 値はプレースホルダーか、ライブラリが用意したタグ付きテンプレートで渡す
    - 理由: [ADR-015](./adr.md#adr-015-入力値を連結して-sql-を組み立てない)

| 技術 | 安全な書き方 | 入力値を渡してはいけない書き方 |
|---|---|---|
| `pg` | `query('... WHERE email = $1', [email])` | 通常のテンプレートリテラルでの組み立て |
| `mysql2` | `execute('... WHERE email = ?', [email])` | 通常のテンプレートリテラルでの組み立て |
| Drizzle | `` sql`... WHERE email = ${email}` `` | `sql.raw()` |
| Prisma | マニュアルが示す、値を埋め込める生の SQL の書き方 | 名前に `Unsafe` や `raw` が付く、文字列をそのまま渡す API |

- **[必須]** タグ付きテンプレートと、通常のテンプレートリテラルを取り違えない
    - 見た目は似ているが、先頭の `sql` がないと、ただの文字列連結になる
- **[推奨]** `mysql2` では、値を渡すときに `query` ではなく `execute` を使う
    - `execute` は、SQL と値を分けて DB に送る。`query` は、値をエスケープして SQL に埋め込んでから送る
    - 古い版や `mysql` パッケージの `query` では、値にオブジェクトを渡すと条件を書き換えられることがある
- **[必須]** 文字列や数値を想定した箇所にオブジェクトや配列が渡らないように、[実行時の検証](#実行時の検証) を行う

## 非同期処理とトランザクション

- **[必須]** DB を呼び出す処理には、必ず `await` を付ける
    - 付け忘れると、エラーを検知できず、トランザクションの終了後に実行されることもある
    - ESLint の `no-floating-promises` などで検出する
- **[必須]** トランザクションの中では、渡されたトランザクション用のオブジェクト (`tx` など) だけを使う
    - 元の `db` やプールを使うと別の接続で実行され、ロールバックの対象にならない
    - ほかの関数を呼び出すときは、`tx` を引数で渡す
- **[必須]** ドライバーを直接使う場合は、1 つの接続で `BEGIN` から `COMMIT` まで実行し、`finally` で接続を返す
- **[必須]** トランザクションの中で、`fetch` などの外部への通信を待たない
- **[必須]** 件数の多い配列を、`Promise.all` で 1 件ずつ DB に渡さない
    - 並列にしても N+1 問題は残り、プールの接続も使い切る。`IN` やバルクインサートでまとめる
    - 理由: [ADR-017](./adr.md#adr-017-ループの中でクエリを発行しない)、[ADR-018](./adr.md#adr-018-大量の登録を-1-行ずつ行わない)
- **[必須]** デッドロックなどの再試行は、トランザクション全体を対象にする

## 接続

- **[必須]** プールは、プロセスごとに 1 つだけ作って使い回す。リクエストのたびに作らない
    - 開発時の自動再読み込みでプールが増える場合は、`globalThis` に保持して再利用する
- **[必須]** 「プロセスの数 × プールの最大数」が、DB の最大接続数を超えないようにする
    - 複数のプロセスで動かす場合 (cluster など) は、プロセスごとにプールが作られる
- **[必須]** サーバーレスでは、同時に動く実行環境の数だけ接続が増えることを見込む
    - 1 つの環境が持つ接続を少なくし、必要なら外部のコネクションプーラーを使う
- **[必須]** プロセスの終了時に、処理中のクエリを待ってからプールを閉じる

## 実装例

[テーブル定義の例](./design.md#テーブル定義の例) の `orders` に、`version` カラムと主キーの自動採番を加えた PostgreSQL のテーブルを使う。

### Drizzle

```ts
// schema.ts
import { bigint, numeric, pgTable, timestamp, varchar } from 'drizzle-orm/pg-core';

export const members = pgTable('members', {
  memberId: bigint('member_id', { mode: 'bigint' })
    .primaryKey()
    .generatedAlwaysAsIdentity(),
  name: varchar('name', { length: 100 }).notNull(),
});

export const orders = pgTable('orders', {
  orderId: bigint('order_id', { mode: 'bigint' })
    .primaryKey()
    .generatedAlwaysAsIdentity(),
  memberId: bigint('member_id', { mode: 'bigint' })
    .notNull()
    .references(() => members.memberId),
  orderStatusCode: varchar('order_status_code', { length: 20 }).notNull(),
  totalAmount: numeric('total_amount', { precision: 12, scale: 0 }).notNull(),
  orderedAt: timestamp('ordered_at', { withTimezone: true }).notNull(),
  version: bigint('version', { mode: 'bigint' }).notNull().default(0n),
});
```

```ts
// order-repository.ts
import { and, asc, desc, eq, sql } from 'drizzle-orm';
import type { PgDatabase, PgQueryResultHKT } from 'drizzle-orm/pg-core';
import { members, orders } from './schema.js';

// 通常の db と、トランザクションの tx のどちらも受け取れる
type Db = PgDatabase<PgQueryResultHKT, Record<string, unknown>>;
type NewOrder = typeof orders.$inferInsert;

// 並び順は固定の選択肢から選び、入力値を SQL に埋め込まない
const sortColumns = {
  id: [asc(orders.orderId)],
  amount: [desc(orders.totalAmount), asc(orders.orderId)],
} as const;

export async function searchOrders(
  db: Db,
  memberId: bigint,
  sort: keyof typeof sortColumns,
) {
  return db
    .select({
      orderId: orders.orderId,
      totalAmount: orders.totalAmount,
      memberName: members.name,
    })
    .from(orders)
    .innerJoin(members, eq(orders.memberId, members.memberId))
    .where(eq(orders.memberId, memberId))
    .orderBy(...sortColumns[sort]);
}

// バルクインサート。行数の上限で分割する
export async function insertOrders(db: Db, rows: NewOrder[], chunkSize = 500) {
  for (let i = 0; i < rows.length; i += chunkSize) {
    await db.insert(orders).values(rows.slice(i, i + chunkSize));
  }
}

// 楽観的ロック。更新した行がなければ、ほかの処理が先に更新している
export async function cancelOrder(db: Db, orderId: bigint, version: bigint) {
  const updated = await db
    .update(orders)
    .set({ orderStatusCode: 'cancelled', version: sql`${orders.version} + 1` })
    .where(and(eq(orders.orderId, orderId), eq(orders.version, version)))
    .returning({ orderId: orders.orderId });

  if (updated.length === 0) {
    throw new Error('ほかの処理が先に更新しています');
  }
}
```

全件をそろえて登録する場合は、呼び出し側でトランザクションを開始し、`tx` を渡す。

```ts
await db.transaction(async (tx) => {
  await insertOrders(tx, rows);
});
```

### ドライバーを直接使う場合

```ts
// transaction.ts
import type { Pool, PoolClient } from 'pg';

export async function withTransaction<T>(
  pool: Pool,
  run: (client: PoolClient) => Promise<T>,
): Promise<T> {
  const client = await pool.connect();
  let broken: Error | undefined;
  try {
    await client.query('BEGIN');
    const result = await run(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollbackError) {
      // ロールバックできない接続は、プールに戻さずに破棄する
      broken = rollbackError as Error;
    }
    throw error;
  } finally {
    client.release(broken);
  }
}
```

## スキーマの管理

- **[必須]** 本番では、レビュー済みのマイグレーションファイルだけを適用する ([スキーマ変更](./schema-change.md))
- **[必須]** 定義と DB の差分を直接反映する機能を、本番で使わない
    - 例: Drizzle の `push`
    - カラム名の変更が「削除と追加」と解釈され、データを失うことがある
- **[必須]** 自動生成されたマイグレーションの SQL を、適用前に読んで確かめる

## テスト

- **[必須]** SQL のテストは、Testcontainers などで本番と同じ製品の DB を使って行う
    - SQLite などのメモリ上の DB は、[ADR-020](./adr.md#adr-020-h2-を本番の-db-の代わりにテストで使わない) と同じ理由で、手元での確認の補助に限る
- **[必須]** テスト用の DB にも、本番と同じマイグレーションを適用する
- **[推奨]** 業務ロジックは、DB を呼び出す関数をモックにしてテストする
- **[推奨]** 2 の 53 乗を超える ID と、小数を含む金額で、値が変わらないことをテストする
- **[必須]** テストを並列で実行する場合は、テストごとに DB やスキーマを分けるなど、データがぶつからないようにする

## チェックリスト

- [ ] データアクセスの技術を選んだ理由を記録している
- [ ] `BIGINT` と `DECIMAL` を `number` に変換していない
- [ ] 条件に `undefined` が渡らない
- [ ] 外部から受け取った値を、実行時に検証している
- [ ] 生の SQL で、入力値を文字列として埋め込んでいない
- [ ] DB の呼び出しに `await` が付いている
- [ ] トランザクションの中で `tx` だけを使っている
- [ ] `Promise.all` で 1 件ずつクエリを発行していない
- [ ] プールを使い回し、接続の合計が上限に収まる
- [ ] 本番で、スキーマの自動反映が無効になっている

## 参考資料

- [Prisma](https://www.prisma.io/docs)
- [Drizzle ORM](https://orm.drizzle.team/docs/overview)
- [mysql2](https://sidorares.github.io/node-mysql2/docs)
- [node-postgres (pg)](https://node-postgres.com/)
- [Testcontainers for Node.js](https://node.testcontainers.org/)
