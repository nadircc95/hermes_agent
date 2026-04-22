---
name: metabase
description: Query dan analisis data dari Metabase. Gunakan skill ini ketika user meminta data dari database, ingin query SQL, melihat tabel, atau menganalisis data via Metabase. Contoh permintaan: "tampilkan 5 data customer", "cek tabel orders", "berapa total revenue bulan ini".
version: 2.0.0
metadata:
  hermes:
    tags: [metabase, analytics, database, sql, data, query, tabel]
---

# Metabase Analytics Skill

Query dan analisis data dari Metabase yang terhubung ke Hermes.

## Environment Variables

```
MB_URL          = http://localhost:3000
MB_API_KEY      = x-api-key untuk Metabase v49+
MB_DATABASE_ID  = 1 (Sample Database default)
```

## Cara Kerja Skill Ini

Ketika user meminta data, ikuti langkah ini:

### 1. Lihat tabel yang tersedia

```bash
python3 ~/.hermes/skills/metabase/scripts/metabase_client.py --tables
```

### 2. Lihat schema database

```bash
python3 ~/.hermes/skills/metabase/scripts/metabase_client.py --schema
```

### 3. Jalankan SQL query langsung

```bash
python3 ~/.hermes/skills/metabase/scripts/metabase_client.py --sql "SELECT * FROM people LIMIT 5"
```

### 4. Untuk pertanyaan natural language

Ambil schema dulu, lalu generate SQL yang sesuai:

```bash
# Step 1: ambil schema
python3 ~/.hermes/skills/metabase/scripts/metabase_client.py --schema

# Step 2: generate SQL dari schema + pertanyaan user
# Step 3: jalankan SQL
python3 ~/.hermes/skills/metabase/scripts/metabase_client.py --sql "<generated_sql>"
```

## Tabel Sample Database (ID: 1)

| Tabel | Isi |
|-------|-----|
| `people` | Data customer/account |
| `orders` | Data transaksi |
| `products` | Data produk |
| `reviews` | Review produk |

## Contoh Query Umum

```sql
-- 5 data account/people
SELECT * FROM people LIMIT 5;

-- Total orders
SELECT COUNT(*) as total_orders FROM orders;

-- Revenue per produk
SELECT p.title, SUM(o.total) as revenue
FROM orders o JOIN products p ON o.product_id = p.id
GROUP BY p.title ORDER BY revenue DESC LIMIT 10;

-- Customer dengan order terbanyak
SELECT p.name, COUNT(o.id) as order_count, SUM(o.total) as total_spent
FROM orders o JOIN people p ON o.user_id = p.id
GROUP BY p.name ORDER BY order_count DESC LIMIT 10;

-- Orders bulan ini
SELECT * FROM orders
WHERE MONTH(created_at) = MONTH(NOW())
AND YEAR(created_at) = YEAR(NOW())
LIMIT 20;
```

## SQL Dialect

Database menggunakan **H2** (bukan PostgreSQL/MySQL). Perhatikan:

- Tanggal: `MONTH(date)`, `YEAR(date)`, `DAY(date)`
- Bukan `EXTRACT(MONTH FROM date)` — itu PostgreSQL
- String: `CONCAT()`, `UPPER()`, `LOWER()`
- Limit: `LIMIT n` (sama dengan MySQL)

## Catatan

- Semua query bersifat **read-only**
- Hasil ditampilkan dalam format tabel teks yang rapi
- Maksimal 15 baris ditampilkan per query
- Untuk query kompleks, break down menjadi beberapa query sederhana
