#!/usr/bin/env bash

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS="$HERE/../scripts"
[ -f "$SCRIPTS/fr-schema-detect.sh" ] || { echo "cannot find fr-schema-detect.sh next to $HERE"; exit 2; }

PASS=0; FAIL=0
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "${TMP:?}"' EXIT
TSV="$TMP/run/packet/schema-changes.tsv"

ok()  { printf '  ok   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL %s\n       want %s / got %s\n' "$1" "$2" "$3"; FAIL=$((FAIL + 1)); }
key() { printf '%s\n' "$1" | grep "^$2:" | head -1 | sed "s/^$2: //"; }
want() { local got; got="$(key "$1" "$2")"; [ "$got" = "$3" ] && ok "$4 — $2=$3" || bad "$4" "$2=$3" "$2=$got"; }
row()  { grep -qF "$(printf '%b' "$1")" "$TSV" && ok "$2" || bad "$2" "$1" "$(cat "$TSV")"; }

fresh_run() {
  rm -rf "${TMP:?}/run"
  mkdir -p "$TMP/run/packet"
  echo "SOURCE_ROOT='$TMP/source'" > "$TMP/run/state.env"
}
scan() {
  fresh_run
  cat > "$TMP/run/packet/diff.patch"
  bash "$SCRIPTS/fr-schema-detect.sh" "$TMP/run"
}
line_in() {
  printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1,2 @@\n x\n%s\n' "$1" "$1" "$1" "$1" "$2" | scan
}
source_file() {
  mkdir -p "$TMP/source/$(dirname "$1")"
  printf '%s\n' "$2" > "$TMP/source/$1"
}
detects() { want "$(line_in "$1" "$2")" DATA_CHANGES yes "$3"; }
ignores() { want "$(line_in "$1" "$2")" DATA_CHANGES no "$3"; }

OUT="$(scan <<'EOF'
diff --git a/db/init.sql b/db/init.sql
--- a/db/init.sql
+++ b/db/init.sql
@@ -10,3 +10,4 @@
 select 1;
-ALTER TABLE orders DROP COLUMN total;
+create table if not exists refunds (
+  id bigint primary key
 );
EOF
)"
want "$OUT" DATA_CHANGES yes "sql ddl"
want "$OUT" SCHEMA_FILES 1 "one file"
row 'db/init.sql\t11\tremoved\ttable' "a removed line has the old line number"
row 'db/init.sql\t11\tadded\ttable' "an added line has the new line number"
row 'db/init.sql\t12\tadded\tcolumn' "a column line in a sql file"
grep -q "^DATA_CHANGES='yes'$" "$TMP/run/state.env" && ok "state.env has the answer" || bad "state.env" "DATA_CHANGES='yes'" "$(cat "$TMP/run/state.env")"

detects migrations/0004_backfill.py '+x = 1' "any file in a migrations folder"
detects src/main/resources/db/migration/V12__add_refunds.sql '+-- note' "flyway file"
detects db/init.sql '+  country varchar(2),' "a column in an existing create table"
detects db/init.sql '+CREATE UNIQUE INDEX i ON refunds (order_id);' "an index"
detects models/marts/fct_orders.sql '+select id from orders' "dbt model"
detects prisma/schema.prisma '+  country String?' "prisma field"
detects alembic/versions/ab12_add.py '+    op.add_column("users", sa.Column("country", sa.String()))' "alembic column"
detects app/models.py '+    __tablename__ = "refunds"' "sqlalchemy table"
detects app/models.py '+    country: Mapped[str] = mapped_column()' "sqlalchemy 2 column"
detects app/models.py '+    country = models.CharField(max_length=2)' "django field"
detects app/models.py '+class Refund(SQLModel, table=True):' "sqlmodel table"
detects src/refund.entity.ts "+@Entity('refunds')" "typeorm entity"
detects src/db/schema.ts "+export const refunds = pgTable('refunds', {" "drizzle table"
detects src/refund.js '+const refund = new mongoose.Schema({' "mongoose schema"
detects src/Refund.java '+  @Column(name = "country")' "jpa column"
detects jobs/load.py '+df.write.saveAsTable("gold.refunds")' "spark table"
detects jobs/load.py '+spark.sql("CREATE OR REPLACE TABLE gold.refunds AS SELECT 1")' "ddl in a string"
detects infra/main.tf '+resource "aws_dynamodb_table" "refunds" {' "terraform store"
detects infra/stack.ts '+    new dynamodb.Table(this, "Refunds", {' "cdk store"

detects db/init.sql '+  total INT64,' "a bigquery column"
detects db/init.sql '+  total NUMBER(10,2),' "a snowflake column"
detects db/init.sql '+  name VARCHAR2(20),' "an oracle column"
detects db/init.sql '+  score FLOAT64,' "a bigquery float column"
detects app/tables.py '+    Column("country", String),' "a column in an existing sqlalchemy core table"
detects internal/user.go '+  Country string `gorm:"size:2"`' "a column in an existing gorm model"
detects src/user.ts '+const user = new Schema<User>({' "a typed mongoose schema"

source_file src/db/tables.ts "export const users = pgTable('users', {"
detects src/db/tables.ts "+  country: text('country')," "a column in an existing drizzle table"
source_file src/db/orders.ts "import { pgTableCreator } from 'drizzle-orm/pg-core';"
detects src/db/orders.ts "+  status: orderStatus('status')," "a column in a drizzle file with a custom table creator"
source_file src/user.js 'const user = new mongoose.Schema({'
detects src/user.js '+  country: { type: String },' "a field in an existing mongoose schema"
detects src/user.js '+  country: String,' "a short field in an existing mongoose schema"
detects src/user.js '+    type: Schema.Types.ObjectId,' "a reference in an existing mongoose schema"
ignores src/user.js '+  console.log(user);' "ordinary code in a mongoose file"

source_file src/card.js 'export default { props: {'
ignores src/card.js '+  title: { type: String },' "a ui component property"
ignores src/gone.js '+  title: { type: String },' "a file that is not in the source tree"
ignores tests/test_db.py '+    conn.execute("CREATE TABLE t (id int)")' "a table in a test"
ignores docs/schema.md '+CREATE TABLE refunds (id int);' "a table in a doc"
ignores src/app.py '+# create table later' "a comment"
ignores src/app.py '+country text' "a column line outside sql"
ignores src/app.py '+total = row.column + 1' "ordinary code"
ignores src/grid.tsx '+  <Column title="Country" />' "a ui column"
ignores jobs/load.sql '+CREATE TEMPORARY TABLE t AS SELECT 1;' "a temporary table"
ignores src/app.py ' CREATE TABLE refunds (id int);' "a context line"

detects src/main/resources/db/changelog/changes/004-add-country.yaml '+databaseChangeLog:' "a liquibase file in the spring boot folder"
detects src/main/resources/db/changelog/db.changelog-master.json '+{' "a liquibase json file"
for type in mediumint longtext mediumtext longblob citext 'char(2)' 'character varying(2)' "enum('a','b')" money interval; do
  detects db/init.sql "+  country $type," "a $type column"
done

source_file app/user.py 'class User(SQLModel, table=True):'
detects app/user.py '+    country: str | None = None' "a field in an existing sqlmodel table"
source_file app/payload.py 'class Payload(BaseModel):'
ignores app/payload.py '+    country: str | None = None' "a field in a plain python class"
source_file src/Customer.java '@Entity public class Customer {'
detects src/Customer.java '+  private String country;' "a field with no annotation in an existing jpa entity"
detects src/Customer.java '+  private List<String> tags = new ArrayList<>();' "a field with a default in an existing jpa entity"
ignores src/Customer.java '+    return country;' "ordinary code in a jpa entity"
ignores src/Customer.java '+  private static final Logger LOG = LoggerFactory.getLogger();' "a constant in a jpa entity"
source_file src/CustomerView.java 'public class CustomerView {'
ignores src/CustomerView.java '+  private String country;' "a field in a plain java class"

detects migrations/0012_drop_ab_test.py '+x = 1' "a python migration named like a test"
detects db/migrate/20260101_create_load_test.rb '+x = 1' "a rails migration named like a test"
ignores tests/migrations/0001_init.py '+x = 1' "a migration in a test folder"
ignores migrations/README.md '+CREATE TABLE refunds (id int);' "a doc in a migrations folder"
ignores migrations/runner_test.go '+x := 1' "a go test in a migrations folder"
ignores src/load_test.py '+db.create_table("t")' "a test outside a migrations folder"

detects jobs/t.py '+catalog.create_table_if_not_exists("gold.refunds", schema=schema)' "a pyiceberg table"
detects jobs/t.py '+spark.sql("CALL lake.system.add_files(table => 1)")' "files added to an iceberg table"
detects jobs/t.py '+    .partitionedBy(days("ts"))' "a spark partition"
detects jobs/t.py '+    PARTITIONED BY (days(ts))' "a partition in a sql string"
detects jobs/t.py '+    USING iceberg' "an iceberg clause in a sql string"
detects jobs/t.py '+    .option("mergeSchema", "true")' "a write that changes the schema"
detects jobs/t.sql "+  'write.spark.accept-any-schema'='true'" "a table that accepts any schema"
detects jobs/t.sql '+  WRITE ORDERED BY category, id' "an iceberg sort order"
detects jobs/t.sql '+CREATE ICEBERG TABLE refunds' "a snowflake iceberg table"
detects src/T.java '+    Types.NestedField.optional(3, "country", Types.StringType.get()),' "an iceberg java field"
detects infra/main.tf '+  open_table_format_input {' "an iceberg glue table"
detects infra/main.tf '+resource "aws_s3tables_table_bucket" "lake" {' "an s3 table bucket"
detects infra/stack.ts '+    new CfnTable(this, "Refunds", {' "a cdk table imported by name"
detects infra/stack.yaml '+    Type: AWS::S3Tables::Table' "a cloudformation s3 table"

source_file jobs/evolve.py 'with table.update_schema() as update:'
detects jobs/evolve.py '+    update.union_by_name(new_schema)' "a pyiceberg schema merge"
detects jobs/evolve.py '+    update.update_column("total", LongType())' "a pyiceberg type change"
source_file jobs/spec.py 'with table.update_spec() as update:'
detects jobs/spec.py '+    update.add_field("ts", DayTransform(), "day_ts")' "a pyiceberg partition field"
source_file src/Evolve.java 'table.updateSpec()'
detects src/Evolve.java '+    .addField(bucket("id", 8))' "an iceberg java partition field"
source_file jobs/create.py 'spark.sql("""CREATE TABLE lake.gold.refunds ('
detects jobs/create.py '+    country STRING,' "a column in a sql string"
detects jobs/create.py '+    total DECIMAL(10,2) NOT NULL' "a last column in a sql string"
detects jobs/create.py '+    tags ARRAY<STRING>,' "a list column in a sql string"
ignores jobs/create.py '+import json' "an import in a file with sql"
ignores jobs/create.py '+    return number' "a return in a file with sql"

ignores src/form.py '+    form.add_field("ts", day, "day")' "a form field"
ignores jobs/read.py '+df = spark.read.format("iceberg").load("gold.refunds")' "an iceberg read"
ignores jobs/append.py '+df.write.format("iceberg").mode("append").save("gold.refunds")' "an iceberg append"
ignores jobs/window.py '+w = Window.partitionBy("customer_id")' "a spark window"
ignores jobs/window.py '+df = a.unionByName(b)' "a spark union"

mkfifo "$TMP/source/src/pipe.fifo"
ln -s pipe.fifo "$TMP/source/src/pipe.js"
line_in src/pipe.js '+  country: String,' > "$TMP/pipe.out" &
SCAN_PID=$!
for _ in $(seq 50); do kill -0 "$SCAN_PID" 2>/dev/null || break; sleep 0.1; done
if kill -0 "$SCAN_PID" 2>/dev/null; then
  bad "a source path that links to a pipe" "an answer in 5 seconds" "still waiting"
  : > "$TMP/source/src/pipe.fifo"
  wait "$SCAN_PID"
else
  want "$(cat "$TMP/pipe.out")" DATA_CHANGES no "a source path that links to a pipe"
fi

want "$(scan </dev/null)" DATA_CHANGES no "empty diff"
want "$(echo 'not a patch' | scan)" DATA_CHANGES unknown "an unknown patch format"
fresh_run
want "$(bash "$SCRIPTS/fr-schema-detect.sh" "$TMP/run")" DATA_CHANGES unknown "no diff file"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
