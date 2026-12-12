# Frontend

Frontend mínimo en React + Vite para probar el backend de gastos.

## Requisitos

- Node.js 20+
- Backend corriendo en `http://localhost:8080`

## Ejecutar en desarrollo

```bash
cd frontend
npm install
npm run dev
```

La app levanta en `http://localhost:5173` y usa proxy de Vite para llamar al backend:

- `GET /health`
- `POST /v1/expenses`
- `GET /v1/expenses?household_id=...`
- `PATCH /v1/expenses/{id}`
- `DELETE /v1/expenses/{id}`

## Build

```bash
cd frontend
npm run build
npm run preview
```

Las rutas se cargan con `lazy` (`src/router.jsx`). `npm run build` ejecuta `scripts/check-bundle-budget.mjs` y falla si el bundle inicial (entry de `dist/index.html`) supera 110 kB gzip. Medido al introducirlo: 260 kB gzip antes (861 kB) → 91.5 kB gzip después (la página de gastos, con recharts, queda en su propio chunk). CI ya ejecuta `npm run build`.
