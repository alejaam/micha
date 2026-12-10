package migrations

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func TestFileChecksum(t *testing.T) {
	tmpDir := t.TempDir()
	filePath := filepath.Join(tmpDir, "test.sql")

	content := []byte("CREATE TABLE test (id INT);")
	if writeErr := os.WriteFile(filePath, content, 0644); writeErr != nil {
		t.Fatalf("failed to write test file: %v", writeErr)
	}

	sum1, err := fileChecksum(filePath)
	if err != nil {
		t.Fatalf("fileChecksum failed: %v", err)
	}
	if sum1 == "" {
		t.Error("expected non-empty checksum")
	}

	sum2, err := fileChecksum(filePath)
	if err != nil {
		t.Fatalf("fileChecksum second run failed: %v", err)
	}
	if sum1 != sum2 {
		t.Errorf("expected deterministic checksum, got %s and %s", sum1, sum2)
	}

	// Modifying content should change checksum
	if writeErr := os.WriteFile(filePath, []byte("CREATE TABLE test (id INT, name TEXT);"), 0644); writeErr != nil {
		t.Fatalf("failed to modify test file: %v", writeErr)
	}
	sum3, err := fileChecksum(filePath)
	if err != nil {
		t.Fatalf("fileChecksum modified run failed: %v", err)
	}
	if sum1 == sum3 {
		t.Error("expected checksum to change when content changes")
	}
}

// createIsolatedTestDB creates an isolated temporary PostgreSQL database
// for running destructive integration tests without risking the shared development or CI database.
// It returns a pgxpool.Pool connected to the isolated database and a cleanup function.
func createIsolatedTestDB(t *testing.T, ctx context.Context, baseDatabaseURL string) (*pgxpool.Pool, func()) {
	t.Helper()

	cfg, parseErr := pgxpool.ParseConfig(baseDatabaseURL)
	if parseErr != nil {
		t.Fatalf("parse database url: %v", parseErr)
	}

	adminPool, adminErr := pgxpool.New(ctx, baseDatabaseURL)
	if adminErr != nil {
		t.Fatalf("connect to base database: %v", adminErr)
	}

	testDBName := fmt.Sprintf("test_micha_%d", time.Now().UnixNano()%100000000)
	if _, createErr := adminPool.Exec(ctx, fmt.Sprintf("CREATE DATABASE %s", testDBName)); createErr != nil {
		adminPool.Close()
		t.Skipf("skipping test: database user lacks CREATE DATABASE privilege: %v", createErr)
		return nil, func() {}
	}

	cfg.ConnConfig.Database = testDBName
	testPool, poolErr := pgxpool.NewWithConfig(ctx, cfg)
	if poolErr != nil {
		_, _ = adminPool.Exec(ctx, fmt.Sprintf("DROP DATABASE %s WITH (FORCE)", testDBName))
		adminPool.Close()
		t.Fatalf("connect to test database: %v", poolErr)
	}

	cleanup := func() {
		testPool.Close()
		if _, dropErr := adminPool.Exec(ctx, fmt.Sprintf("DROP DATABASE %s WITH (FORCE)", testDBName)); dropErr != nil {
			t.Logf("cleanup: drop test database %s: %v", testDBName, dropErr)
		}
		adminPool.Close()
	}

	return testPool, cleanup
}

func TestApply_Integration(t *testing.T) {
	databaseURL := os.Getenv("DATABASE_URL")
	if databaseURL == "" {
		t.Skip("skipping migration integration test: DATABASE_URL not set")
	}

	ctx := context.Background()
	pool, cleanup := createIsolatedTestDB(t, ctx, databaseURL)
	defer cleanup()

	tmpDir := t.TempDir()
	mig1 := filepath.Join(tmpDir, "001_test_migration.sql")
	if writeErr := os.WriteFile(mig1, []byte("CREATE TABLE IF NOT EXISTS _test_table (id TEXT PRIMARY KEY);"), 0644); writeErr != nil {
		t.Fatalf("failed to write mig1: %v", writeErr)
	}

	if applyErr := Apply(ctx, pool, tmpDir); applyErr != nil {
		t.Fatalf("Apply failed: %v", applyErr)
	}

	// Re-applying without changes should succeed (idempotent)
	if applyErr := Apply(ctx, pool, tmpDir); applyErr != nil {
		t.Fatalf("second Apply should succeed idempotently: %v", applyErr)
	}

	// Test empty checksum: clearing checksum on non-baseline migration must fail tamper check
	if _, execErr := pool.Exec(ctx, "UPDATE schema_migrations SET checksum = '' WHERE filename = '001_test_migration.sql'"); execErr != nil {
		t.Fatalf("clear checksum failed: %v", execErr)
	}
	if applyErr := Apply(ctx, pool, tmpDir); applyErr == nil {
		t.Fatalf("Apply should reject empty checksum on unverified migration, got nil")
	}

	// Restore valid checksum
	sum, err := fileChecksum(mig1)
	if err != nil {
		t.Fatalf("fileChecksum: %v", err)
	}
	if _, execErr := pool.Exec(ctx, "UPDATE schema_migrations SET checksum = $1 WHERE filename = '001_test_migration.sql'", sum); execErr != nil {
		t.Fatalf("restore checksum failed: %v", execErr)
	}

	// Tampering with the file should trigger checksum error
	if writeErr := os.WriteFile(mig1, []byte("CREATE TABLE IF NOT EXISTS _test_table (id TEXT PRIMARY KEY, extra TEXT);"), 0644); writeErr != nil {
		t.Fatalf("failed to tamper mig1: %v", writeErr)
	}

	err = Apply(ctx, pool, tmpDir)
	if err == nil {
		t.Fatal("expected checksum mismatch error after tampering applied migration")
	}
}

// setupLegacySchema loads testdata/legacy_033_schema.sql: the schema-only pg_dump of a database
// built by running the real pre-consolidation migrations 001-033.
func setupLegacySchema(t *testing.T, ctx context.Context, conn *pgxpool.Conn) {
	t.Helper()

	schemaSQL, readErr := os.ReadFile(filepath.Join("testdata", "legacy_033_schema.sql"))
	if readErr != nil {
		t.Fatalf("read legacy schema file: %v", readErr)
	}
	mustExec(t, ctx, conn, string(schemaSQL))
}

func mustExec(t *testing.T, ctx context.Context, conn *pgxpool.Conn, sql string) {
	t.Helper()
	if _, execErr := conn.Exec(ctx, sql); execErr != nil {
		t.Fatalf("exec %q: %v", sql, execErr)
	}
}

func queryString(t *testing.T, ctx context.Context, conn *pgxpool.Conn, sql string) string {
	t.Helper()
	var value string
	if scanErr := conn.QueryRow(ctx, sql).Scan(&value); scanErr != nil {
		t.Fatalf("query %q: %v", sql, scanErr)
	}
	return value
}

func TestReconcileBaseline_Integration(t *testing.T) {
	databaseURL := os.Getenv("DATABASE_URL")
	if databaseURL == "" {
		t.Skip("skipping reconcile baseline integration test: DATABASE_URL not set")
	}

	ctx := context.Background()
	pool, cleanup := createIsolatedTestDB(t, ctx, databaseURL)
	defer cleanup()

	conn, acquireErr := pool.Acquire(ctx)
	if acquireErr != nil {
		t.Fatalf("acquire conn: %v", acquireErr)
	}
	defer conn.Release()

	if ensureErr := ensureMigrationsTable(ctx, conn); ensureErr != nil {
		t.Fatalf("ensure table: %v", ensureErr)
	}
	setupLegacySchema(t, ctx, conn)
	mustExec(t, ctx, conn, `
		INSERT INTO schema_migrations (filename, checksum)
		SELECT 'test_legacy_migration_' || n, 'dummy' FROM generate_series(1, 32) n;
		INSERT INTO schema_migrations (filename, checksum) VALUES ('033_add_name_to_users.sql', 'dummy');

		SET timezone = 'America/Mexico_City';
		INSERT INTO households (id, name, settlement_mode, currency) VALUES ('h1', 'H1', 'equal', 'MXN'), ('h2', 'H2', 'equal', 'MXN');
		INSERT INTO members (id, household_id, name, email, monthly_salary_cents) VALUES ('m1', 'h1', 'M1', 'm1@example.com', 1);
		INSERT INTO categories (id, household_id, name, slug) VALUES ('c1', 'h1', 'C1', 'c1'), ('c2', 'h2', 'C2', 'c2');
		INSERT INTO cards (id, household_id, bank_name, card_name, cutoff_day) VALUES ('card1', 'h1', 'B', 'C', 1);
		INSERT INTO expenses (id, household_id, paid_by_member_id, category_id, amount_cents) VALUES ('e1', 'h1', 'm1', 'c1', 2000);
		INSERT INTO installments (id, expense_id, paid_by_member_id, card_id, start_date, installment_amount_cents, total_amount_cents, total_installments, current_installment, created_at)
		VALUES ('i1', 'e1', 'm1', 'card1', CURRENT_DATE, 1000, 2000, 2, 1, '2026-01-01 12:00:00');
	`)

	dir := filepath.Join("..", "..", "..", "migrations")
	const legacyColumns = `SELECT string_agg(table_name || '.' || column_name || ':' || udt_name, ',' ORDER BY table_name, column_name) FROM information_schema.columns WHERE table_schema = 'public'`
	before := queryString(t, ctx, conn, legacyColumns)

	// Each case must abort, record nothing and leave the schema as it was.
	rejected := []struct{ name, breakSQL, restoreSQL, wantErr string }{
		{"installment card differs from expense", "SELECT 1", "UPDATE expenses SET card_id = 'card1' WHERE id = 'e1'", "would lose data"},
		{"extra table", "CREATE TABLE period_approvals (id TEXT)", "DROP TABLE period_approvals", "unexpected table period_approvals"},
		{"extra column", "ALTER TABLE users ADD COLUMN extra TEXT", "ALTER TABLE users DROP COLUMN extra", "unexpected column users.extra"},
		{"extra index", "CREATE INDEX idx_extra ON users (name)", "DROP INDEX idx_extra", "idx_extra"},
		{"cross-household category", "UPDATE expenses SET category_id = 'c2' WHERE id = 'e1'", "UPDATE expenses SET category_id = 'c1' WHERE id = 'e1'", "fk_expenses_category_same_household"},
	}
	for _, tc := range rejected {
		mustExec(t, ctx, conn, tc.breakSQL)
		broken := queryString(t, ctx, conn, legacyColumns)
		recErr := reconcileBaseline(ctx, conn, dir)
		if recErr == nil || !strings.Contains(recErr.Error(), tc.wantErr) {
			t.Fatalf("%s: expected error containing %q, got: %v", tc.name, tc.wantErr, recErr)
		}
		if got := queryString(t, ctx, conn, legacyColumns); got != broken {
			t.Fatalf("%s: schema changed after failed reconciliation", tc.name)
		}
		if got := queryString(t, ctx, conn, "SELECT COUNT(*)::text FROM schema_migrations WHERE filename = '001_initial_schema.sql'"); got != "0" {
			t.Fatalf("%s: baseline recorded after failed reconciliation", tc.name)
		}
		mustExec(t, ctx, conn, tc.restoreSQL)
	}
	if got := queryString(t, ctx, conn, legacyColumns); got != before {
		t.Fatalf("legacy schema not restored before the success case")
	}

	// Apply reconciles, then verifies the recorded checksum; a second run is a no-op.
	for run := 1; run <= 2; run++ {
		if applyErr := Apply(ctx, pool, dir); applyErr != nil {
			t.Fatalf("Apply run %d: %v", run, applyErr)
		}
	}

	if got := queryString(t, ctx, conn, "SELECT to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI') FROM installments WHERE id = 'i1'"); got != "2026-01-01 12:00" {
		t.Errorf("expected legacy timestamp to be read as UTC, got %s", got)
	}
	if got := queryString(t, ctx, conn, "SELECT COUNT(*)::text FROM pg_namespace WHERE nspname = 'micha_baseline_ref'"); got != "0" {
		t.Errorf("reference schema left behind")
	}
}
