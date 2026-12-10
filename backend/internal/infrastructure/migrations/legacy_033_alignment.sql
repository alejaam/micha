-- Brings a database at legacy migration 033 to the 001_initial_schema.sql baseline.
-- Runs inside the reconciliation transaction (timezone UTC), so any failure rolls back everything.

-- installments.card_id is not part of the baseline; the card lives on the parent expense.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM installments i JOIN expenses e ON e.id = i.expense_id
        WHERE i.card_id IS NOT NULL AND i.card_id IS DISTINCT FROM e.card_id
    ) THEN
        RAISE EXCEPTION 'installments.card_id differs from expenses.card_id: dropping the column would lose data';
    END IF;
END $$;
ALTER TABLE installments DROP COLUMN card_id; -- also drops fk_installments_card and idx_installments_card

ALTER TABLE households
    ALTER COLUMN currency SET DEFAULT 'MXN',
    ADD CONSTRAINT households_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE SET NULL;
CREATE INDEX idx_households_owner_id ON households(owner_id);

ALTER TABLE members ADD CONSTRAINT members_household_id_id_key UNIQUE (household_id, id);
DROP INDEX idx_members_active;
CREATE INDEX idx_members_user_id ON members(user_id) WHERE deleted_at IS NULL;

ALTER TABLE household_split_config
    DROP CONSTRAINT household_split_config_percentage_check,
    ALTER COLUMN percentage TYPE numeric(5,2),
    ADD CONSTRAINT household_split_config_percentage_check CHECK (percentage >= 0 AND percentage <= 100),
    ADD CONSTRAINT fk_split_config_member_same_household
        FOREIGN KEY (household_id, member_id) REFERENCES members (household_id, id) ON DELETE CASCADE;
DROP INDEX idx_split_config_household_id;

ALTER TABLE member_invitations ADD CONSTRAINT member_invitations_invite_code_key UNIQUE (invite_code);

ALTER TABLE categories RENAME CONSTRAINT categories_household_id_slug_key TO categories_household_slug_key;
ALTER TABLE categories ADD CONSTRAINT categories_household_id_id_key UNIQUE (household_id, id);

ALTER TABLE cards
    DROP CONSTRAINT fk_cards_household,
    DROP CONSTRAINT fk_cards_owner_member,
    ADD CONSTRAINT cards_household_id_fkey FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE,
    ADD CONSTRAINT cards_owner_member_id_fkey FOREIGN KEY (owner_member_id) REFERENCES members(id) ON DELETE SET NULL,
    ADD CONSTRAINT cards_household_id_id_key UNIQUE (household_id, id),
    ADD CONSTRAINT fk_cards_owner_same_household
        FOREIGN KEY (household_id, owner_member_id) REFERENCES members (household_id, id) ON DELETE SET NULL (owner_member_id);

ALTER TABLE periods
    DROP CONSTRAINT periods_household_id_fkey,
    ADD CONSTRAINT periods_household_id_fkey FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE,
    ADD CONSTRAINT check_period_dates CHECK (end_date >= start_date),
    ADD CONSTRAINT periods_household_id_id_key UNIQUE (household_id, id);

ALTER TABLE expenses
    DROP CONSTRAINT expenses_paid_by_member_id_fkey,
    DROP CONSTRAINT expenses_period_id_fkey,
    DROP CONSTRAINT fk_expenses_card,
    ADD CONSTRAINT expenses_household_id_fkey FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE,
    ADD CONSTRAINT expenses_paid_by_member_id_fkey FOREIGN KEY (paid_by_member_id) REFERENCES members(id) ON DELETE SET NULL,
    ADD CONSTRAINT expenses_period_id_fkey FOREIGN KEY (period_id) REFERENCES periods(id) ON DELETE SET NULL,
    ADD CONSTRAINT expenses_card_id_fkey FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE SET NULL,
    ADD CONSTRAINT fk_expenses_member_same_household
        FOREIGN KEY (household_id, paid_by_member_id) REFERENCES members (household_id, id) ON DELETE SET NULL (paid_by_member_id),
    ADD CONSTRAINT fk_expenses_category_same_household
        FOREIGN KEY (household_id, category_id) REFERENCES categories (household_id, id) ON DELETE RESTRICT,
    ADD CONSTRAINT fk_expenses_card_same_household
        FOREIGN KEY (household_id, card_id) REFERENCES cards (household_id, id) ON DELETE SET NULL (card_id),
    ADD CONSTRAINT fk_expenses_period_same_household
        FOREIGN KEY (household_id, period_id) REFERENCES periods (household_id, id) ON DELETE SET NULL (period_id);
DROP INDEX idx_expenses_household_card, idx_expenses_household_category_id, idx_expenses_period_id;
CREATE INDEX idx_expenses_period_id ON expenses(period_id) WHERE deleted_at IS NULL;

ALTER TABLE installments
    ALTER COLUMN id TYPE text,
    ALTER COLUMN expense_id TYPE text,
    ALTER COLUMN paid_by_member_id TYPE text,
    ALTER COLUMN created_at TYPE timestamptz,
    ALTER COLUMN updated_at TYPE timestamptz,
    DROP CONSTRAINT installments_paid_by_member_id_fkey,
    ADD CONSTRAINT installments_paid_by_member_id_fkey FOREIGN KEY (paid_by_member_id) REFERENCES members(id) ON DELETE CASCADE;
CREATE INDEX idx_installments_paid_by_member ON installments(paid_by_member_id);

ALTER TABLE recurring_expenses
    ALTER COLUMN category_id DROP DEFAULT,
    DROP CONSTRAINT fk_recurring_expenses_household,
    DROP CONSTRAINT fk_recurring_expenses_member,
    DROP CONSTRAINT fk_recurring_expenses_category,
    ADD CONSTRAINT recurring_expenses_household_id_fkey FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE,
    ADD CONSTRAINT recurring_expenses_paid_by_member_id_fkey FOREIGN KEY (paid_by_member_id) REFERENCES members(id) ON DELETE CASCADE,
    ADD CONSTRAINT recurring_expenses_category_id_fkey FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT,
    ADD CONSTRAINT fk_recurring_member_same_household
        FOREIGN KEY (household_id, paid_by_member_id) REFERENCES members (household_id, id) ON DELETE CASCADE,
    ADD CONSTRAINT fk_recurring_category_same_household
        FOREIGN KEY (household_id, category_id) REFERENCES categories (household_id, id) ON DELETE RESTRICT;
