# Base de Datos por Ambiente (micha v1)

El arranque de la API (`backend/cmd/api`) ejecuta de forma automática las migraciones en `backend/migrations/` protegidas por un `pg_advisory_lock` y verificación de `checksum`.

Este proceso es idempotente y apto para bases de datos limpias (zero-state) en local, staging (Dokploy) y producción.

## Estructura de Migraciones

- `backend/migrations/001_initial_schema.sql`: Esquema canónico v1 (tablas, constraints, llaves foráneas e índices). Es **100% DDL estructural**. La API nunca se bloquea por datos de catálogo o fixtures.
- `backend/catalogs/reference/001_subscription_services_mx.sql`: Archivo SQL de referencia con el catálogo oficial de servicios de streaming y bundles en México (MXN) con precios actualizados.

### Bases de Datos Existentes y Reconciliación Baseline

Al consolidar las 33 migraciones anteriores en `001_initial_schema.sql`:
1. **Bases limpias (zero-state)**: Aplican `001_initial_schema.sql` y registran su checksum SHA-256 automáticamente.
2. **Bases con las 33 migraciones históricas previas**: Si la base de datos ya aplicó todas las migraciones anteriores hasta `033_add_name_to_users.sql`, el motor reconcilia el baseline en **una sola transacción**: alinea tipos, defaults, constraints e índices (`backend/internal/infrastructure/migrations/legacy_033_alignment.sql`), compara el resultado (tablas, columnas, constraints e índices) con `001_initial_schema.sql` ejecutado en un esquema temporal y, solo si coinciden, registra el baseline. La alineación elimina `installments.card_id` (la tarjeta queda en `expenses.card_id`) y aborta si algún valor difiere del gasto padre. El usuario de la base necesita permiso `CREATE` sobre ella para el esquema temporal.
3. **Bases parcialmente migradas (< 033) o con divergencias de esquema o de datos**: Si el esquema difiere o los datos violan una constraint del baseline (p. ej. un gasto con categoría de otro hogar), el runner aborta el arranque con un error explícito y sin modificar la base. En estos casos se requiere corregir los datos o recrear la base de datos (`docker compose down -v` o `dropdb`).

## Arranque de la API

```bash
cd backend
DATABASE_URL=postgres://micha:micha_dev_password@localhost:5432/micha?sslmode=disable \
JWT_SECRET=dev_secret_key_at_least_32_characters_long \
ENVIRONMENT=development \
go run ./cmd/api
```

La API aplica las migraciones estructurales en el primer arranque. En arranques subsecuentes, verifica los checksums y continúa inmediatamente.

## Política de Seguridad: Sin Seeds

- **Cero seeds en código y binarios**: No existe ningún comando `seed`, fixtures ni usuarios demo en el repositorio ni en los binarios de la aplicación.
- Toda cuenta, hogar, miembro y gasto se crea exclusivamente a través del flujo normal de la aplicación (registro y onboarding vía API).
- Para cargar o actualizar el catálogo de servicios de suscripción de manera opcional y manual, se ejecuta directamente el archivo SQL mediante cualquier cliente de PostgreSQL:
  ```bash
  psql $DATABASE_URL -f backend/catalogs/reference/001_subscription_services_mx.sql
  ```

## Despliegue en Dokploy

En el servicio de Dokploy (staging / producción) configurar únicamente las variables normales de la aplicación:
- `DATABASE_URL`
- `JWT_SECRET`
- `ENVIRONMENT` (`production` o `staging`)
- `HTTP_PORT` (por defecto `8080`)
- `ALLOWED_ORIGINS`

No se requiere ningún paso manual adicional para que la API arranque y opere con normalidad.
