-- Schema-only pg_dump (PostgreSQL 16) of a database built with the legacy migrations 001-033 (commit 0d68cef).

CREATE TABLE public.cards (
    id text NOT NULL,
    household_id text NOT NULL,
    bank_name text NOT NULL,
    card_name text NOT NULL,
    cutoff_day integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    owner_member_id text,
    CONSTRAINT cards_cutoff_day_check CHECK (((cutoff_day >= 1) AND (cutoff_day <= 31)))
);

CREATE TABLE public.categories (
    id text NOT NULL,
    household_id text NOT NULL,
    name text NOT NULL,
    slug text NOT NULL,
    is_default boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.expenses (
    id text NOT NULL,
    household_id text NOT NULL,
    amount_cents bigint NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    paid_by_member_id text,
    is_shared boolean DEFAULT true NOT NULL,
    currency character(3) DEFAULT 'MXN'::bpchar NOT NULL,
    payment_method text DEFAULT 'cash'::text NOT NULL,
    expense_type text DEFAULT 'variable'::text NOT NULL,
    card_name text DEFAULT ''::text NOT NULL,
    category_id text NOT NULL,
    total_installments integer DEFAULT 0 NOT NULL,
    card_id text,
    period_id text,
    CONSTRAINT expenses_amount_cents_check CHECK ((amount_cents > 0)),
    CONSTRAINT expenses_expense_type_check CHECK ((expense_type = ANY (ARRAY['fixed'::text, 'variable'::text, 'msi'::text]))),
    CONSTRAINT expenses_payment_method_check CHECK ((payment_method = ANY (ARRAY['cash'::text, 'card'::text, 'transfer'::text, 'voucher'::text]))),
    CONSTRAINT expenses_total_installments_check CHECK ((total_installments >= 0))
);

CREATE TABLE public.household_split_config (
    household_id text NOT NULL,
    member_id text NOT NULL,
    percentage integer NOT NULL,
    CONSTRAINT household_split_config_percentage_check CHECK (((percentage > 0) AND (percentage <= 100)))
);

CREATE TABLE public.households (
    id text NOT NULL,
    name text NOT NULL,
    settlement_mode text NOT NULL,
    currency character(3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    owner_id text,
    closing_day integer DEFAULT 15 NOT NULL,
    period_frequency text DEFAULT 'monthly'::text NOT NULL,
    CONSTRAINT households_closing_day_check CHECK (((closing_day >= 1) AND (closing_day <= 31))),
    CONSTRAINT households_period_frequency_check CHECK ((period_frequency = ANY (ARRAY['monthly'::text, 'biweekly'::text]))),
    CONSTRAINT households_settlement_mode_check CHECK ((settlement_mode = ANY (ARRAY['equal'::text, 'proportional'::text])))
);

CREATE TABLE public.installments (
    id character varying(255) NOT NULL,
    expense_id character varying(255) NOT NULL,
    paid_by_member_id character varying(255) NOT NULL,
    start_date date NOT NULL,
    installment_amount_cents bigint NOT NULL,
    total_amount_cents bigint NOT NULL,
    total_installments integer NOT NULL,
    current_installment integer NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    card_id text,
    CONSTRAINT installments_check CHECK (((current_installment > 0) AND (current_installment <= total_installments))),
    CONSTRAINT installments_installment_amount_cents_check CHECK ((installment_amount_cents > 0)),
    CONSTRAINT installments_total_amount_cents_check CHECK ((total_amount_cents > 0)),
    CONSTRAINT installments_total_installments_check CHECK ((total_installments > 0))
);

CREATE TABLE public.member_invitations (
    id text NOT NULL,
    household_id text NOT NULL,
    member_id text NOT NULL,
    email text NOT NULL,
    invite_code text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.members (
    id text NOT NULL,
    household_id text NOT NULL,
    name text NOT NULL,
    email text NOT NULL,
    monthly_salary_cents bigint NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    user_id text,
    deleted_at timestamp with time zone,
    CONSTRAINT members_monthly_salary_cents_check CHECK ((monthly_salary_cents >= 0))
);

CREATE TABLE public.periods (
    id text NOT NULL,
    household_id text NOT NULL,
    start_date timestamp with time zone NOT NULL,
    end_date timestamp with time zone NOT NULL,
    status text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT periods_status_check CHECK ((status = ANY (ARRAY['open'::text, 'review'::text, 'closed'::text])))
);

CREATE TABLE public.recurring_expense_catalog_links (
    recurring_expense_id text NOT NULL,
    catalog_service_id text NOT NULL,
    custom_price_cents bigint,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT recurring_expense_catalog_links_custom_price_cents_check CHECK (((custom_price_cents IS NULL) OR (custom_price_cents > 0)))
);

CREATE TABLE public.recurring_expenses (
    id text NOT NULL,
    household_id text NOT NULL,
    paid_by_member_id text,
    amount_cents bigint NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    category_id text DEFAULT ''::text NOT NULL,
    expense_type text DEFAULT 'fixed'::text NOT NULL,
    recurrence_pattern text NOT NULL,
    start_date date NOT NULL,
    end_date date,
    next_generation_date date NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    is_agnostic boolean DEFAULT false NOT NULL,
    CONSTRAINT check_end_date_after_start CHECK (((end_date IS NULL) OR (end_date >= start_date))),
    CONSTRAINT check_recurring_expenses_agnostic_consistency CHECK ((((is_agnostic = true) AND (expense_type = 'fixed'::text) AND (paid_by_member_id IS NULL)) OR ((is_agnostic = false) AND (paid_by_member_id IS NOT NULL) AND (btrim(paid_by_member_id) <> ''::text)))),
    CONSTRAINT recurring_expenses_amount_cents_check CHECK ((amount_cents > 0)),
    CONSTRAINT recurring_expenses_expense_type_check CHECK ((expense_type = ANY (ARRAY['fixed'::text, 'variable'::text, 'msi'::text]))),
    CONSTRAINT recurring_expenses_recurrence_pattern_check CHECK ((recurrence_pattern = ANY (ARRAY['monthly'::text, 'biweekly'::text, 'weekly'::text])))
);

CREATE TABLE public.subscription_services (
    id text DEFAULT (gen_random_uuid())::text NOT NULL,
    name text NOT NULL,
    slug text NOT NULL,
    region text DEFAULT 'MX'::text NOT NULL,
    currency text DEFAULT 'MXN'::text NOT NULL,
    standalone_price_cents bigint NOT NULL,
    icon_url text,
    is_bundle boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT subscription_services_standalone_price_cents_check CHECK ((standalone_price_cents > 0))
);

CREATE TABLE public.users (
    id text NOT NULL,
    email text NOT NULL,
    password_hash text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    name text NOT NULL
);

ALTER TABLE ONLY public.cards
    ADD CONSTRAINT cards_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_household_id_slug_key UNIQUE (household_id, slug);

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.household_split_config
    ADD CONSTRAINT household_split_config_pkey PRIMARY KEY (household_id, member_id);

ALTER TABLE ONLY public.households
    ADD CONSTRAINT households_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.member_invitations
    ADD CONSTRAINT member_invitations_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.members
    ADD CONSTRAINT members_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.periods
    ADD CONSTRAINT periods_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.recurring_expense_catalog_links
    ADD CONSTRAINT recurring_expense_catalog_links_pkey PRIMARY KEY (recurring_expense_id, catalog_service_id);

ALTER TABLE ONLY public.recurring_expenses
    ADD CONSTRAINT recurring_expenses_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.subscription_services
    ADD CONSTRAINT subscription_services_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.subscription_services
    ADD CONSTRAINT subscription_services_slug_key UNIQUE (slug);

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);

CREATE INDEX idx_cards_household ON public.cards USING btree (household_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_cards_owner_member ON public.cards USING btree (owner_member_id) WHERE (owner_member_id IS NOT NULL);

CREATE INDEX idx_catalog_links_service ON public.recurring_expense_catalog_links USING btree (catalog_service_id);

CREATE INDEX idx_categories_household_id ON public.categories USING btree (household_id);

CREATE INDEX idx_expenses_card ON public.expenses USING btree (card_id) WHERE ((card_id IS NOT NULL) AND (deleted_at IS NULL));

CREATE INDEX idx_expenses_category_id ON public.expenses USING btree (category_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_household_card ON public.expenses USING btree (household_id, card_name) WHERE ((deleted_at IS NULL) AND (card_name <> ''::text));

CREATE INDEX idx_expenses_household_category_id ON public.expenses USING btree (household_id, category_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_household_created ON public.expenses USING btree (household_id, created_at DESC) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_household_period ON public.expenses USING btree (household_id, created_at) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_household_shared ON public.expenses USING btree (household_id, is_shared, created_at DESC) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_paid_by_member ON public.expenses USING btree (paid_by_member_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_expenses_period_id ON public.expenses USING btree (period_id);

CREATE INDEX idx_households_created_at ON public.households USING btree (created_at DESC);

CREATE INDEX idx_installments_card ON public.installments USING btree (card_id) WHERE (card_id IS NOT NULL);

CREATE INDEX idx_installments_expense_id ON public.installments USING btree (expense_id);

CREATE INDEX idx_installments_period_lookup ON public.installments USING btree (start_date, paid_by_member_id);

CREATE INDEX idx_installments_start_date ON public.installments USING btree (start_date);

CREATE INDEX idx_member_invitations_household_email ON public.member_invitations USING btree (household_id, email, created_at DESC);

CREATE INDEX idx_members_active ON public.members USING btree (household_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_members_household_created ON public.members USING btree (household_id, created_at DESC);

CREATE UNIQUE INDEX idx_members_household_email_active ON public.members USING btree (household_id, email) WHERE (deleted_at IS NULL);

CREATE INDEX idx_periods_household_id ON public.periods USING btree (household_id);

CREATE INDEX idx_periods_status ON public.periods USING btree (status);

CREATE INDEX idx_recurring_expenses_household ON public.recurring_expenses USING btree (household_id) WHERE (deleted_at IS NULL);

CREATE INDEX idx_recurring_expenses_next_generation ON public.recurring_expenses USING btree (next_generation_date) WHERE ((deleted_at IS NULL) AND (is_active = true));

CREATE INDEX idx_split_config_household_id ON public.household_split_config USING btree (household_id);

CREATE INDEX idx_subscription_services_slug ON public.subscription_services USING btree (slug);

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_household_id_fkey FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(id) ON DELETE RESTRICT;

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_paid_by_member_id_fkey FOREIGN KEY (paid_by_member_id) REFERENCES public.members(id);

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_period_id_fkey FOREIGN KEY (period_id) REFERENCES public.periods(id);

ALTER TABLE ONLY public.cards
    ADD CONSTRAINT fk_cards_household FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.cards
    ADD CONSTRAINT fk_cards_owner_member FOREIGN KEY (owner_member_id) REFERENCES public.members(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT fk_expenses_card FOREIGN KEY (card_id) REFERENCES public.cards(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.installments
    ADD CONSTRAINT fk_installments_card FOREIGN KEY (card_id) REFERENCES public.cards(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.recurring_expenses
    ADD CONSTRAINT fk_recurring_expenses_category FOREIGN KEY (category_id) REFERENCES public.categories(id) ON DELETE SET DEFAULT;

ALTER TABLE ONLY public.recurring_expenses
    ADD CONSTRAINT fk_recurring_expenses_household FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.recurring_expenses
    ADD CONSTRAINT fk_recurring_expenses_member FOREIGN KEY (paid_by_member_id) REFERENCES public.members(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.household_split_config
    ADD CONSTRAINT household_split_config_household_id_fkey FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.household_split_config
    ADD CONSTRAINT household_split_config_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.members(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_expense_id_fkey FOREIGN KEY (expense_id) REFERENCES public.expenses(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.installments
    ADD CONSTRAINT installments_paid_by_member_id_fkey FOREIGN KEY (paid_by_member_id) REFERENCES public.members(id);

ALTER TABLE ONLY public.member_invitations
    ADD CONSTRAINT member_invitations_household_id_fkey FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.member_invitations
    ADD CONSTRAINT member_invitations_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.members(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.members
    ADD CONSTRAINT members_household_id_fkey FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.members
    ADD CONSTRAINT members_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.periods
    ADD CONSTRAINT periods_household_id_fkey FOREIGN KEY (household_id) REFERENCES public.households(id);

ALTER TABLE ONLY public.recurring_expense_catalog_links
    ADD CONSTRAINT recurring_expense_catalog_links_catalog_service_id_fkey FOREIGN KEY (catalog_service_id) REFERENCES public.subscription_services(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.recurring_expense_catalog_links
    ADD CONSTRAINT recurring_expense_catalog_links_recurring_expense_id_fkey FOREIGN KEY (recurring_expense_id) REFERENCES public.recurring_expenses(id) ON DELETE CASCADE;

