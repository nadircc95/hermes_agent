#!/usr/bin/env python3
"""
Metabase client untuk Hermes skill.
Menghandle query, schema, dan format hasil ke tabel teks.
"""

import os
import json
import sys
import re
import urllib.request
import urllib.error
from typing import Optional

try:
    import requests
    USE_REQUESTS = True
except ImportError:
    USE_REQUESTS = False


class MetabaseClient:
    def __init__(self):
        self.url = os.getenv('MB_URL', 'http://localhost:3000').rstrip('/')
        self.api_key = os.getenv('MB_API_KEY', '')
        self.database_id = int(os.getenv('MB_DATABASE_ID', '1'))

    def _headers(self):
        return {
            'x-api-key': self.api_key,
            'Content-Type': 'application/json'
        }

    def _get(self, path: str) -> dict:
        full_url = f"{self.url}{path}"
        if USE_REQUESTS:
            resp = requests.get(full_url, headers=self._headers(), timeout=15)
            if resp.status_code == 200:
                return resp.json()
            raise Exception(f"GET {path} failed: {resp.status_code} - {resp.text[:200]}")
        else:
            req = urllib.request.Request(full_url, headers=self._headers(), method='GET')
            with urllib.request.urlopen(req, timeout=15) as r:
                return json.loads(r.read())

    def _post(self, path: str, data: dict) -> dict:
        full_url = f"{self.url}{path}"
        payload = json.dumps(data).encode('utf-8')
        if USE_REQUESTS:
            resp = requests.post(full_url, headers=self._headers(), json=data, timeout=30)
            if resp.status_code in [200, 202]:
                return resp.json()
            raise Exception(f"POST {path} failed: {resp.status_code} - {resp.text[:200]}")
        else:
            req = urllib.request.Request(full_url, data=payload, headers=self._headers(), method='POST')
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.loads(r.read())

    def get_tables(self) -> list:
        """Ambil semua tabel dari database."""
        data = self._get('/api/table')
        return [t for t in data if t.get('db_id') == self.database_id]

    def get_table_schema(self, table_id: int) -> list:
        """Ambil schema (kolom) dari sebuah tabel."""
        data = self._get(f'/api/table/{table_id}/query_metadata')
        fields = data.get('fields', [])
        return [{'name': f.get('name'), 'base_type': f.get('base_type', '')} for f in fields]

    def get_all_schemas(self) -> list:
        """Ambil schema semua tabel sekaligus."""
        tables = self.get_tables()
        schemas = []
        for table in tables:
            table_id = table.get('id')
            table_name = table.get('name')
            try:
                schema = self.get_table_schema(table_id)
            except Exception:
                schema = []
            schemas.append({
                'table_id': table_id,
                'table_name': table_name,
                'schema': schema
            })
        return schemas

    def get_schema_context(self) -> str:
        """Generate schema context string untuk prompt AI."""
        schemas = self.get_all_schemas()
        lines = ['Database Schema (H2 SQL dialect):']
        for s in schemas:
            lines.append(f"\nTable: {s['table_name']}")
            for f in s['schema']:
                lines.append(f"  - {f['name']}: {f['base_type']}")
        return '\n'.join(lines)

    def run_query(self, sql: str) -> dict:
        """Jalankan native SQL query."""
        return self._post('/api/dataset', {
            'type': 'native',
            'native': {'query': sql},
            'database': self.database_id
        })

    @staticmethod
    def format_result(result: dict, max_rows: int = 15) -> str:
        """Format hasil query ke tabel teks yang rapi."""
        if not result or not result.get('data'):
            return 'Tidak ada data.'

        rows = result['data'].get('rows', [])
        cols = result['data'].get('cols', [])

        if not rows:
            return 'Tidak ada data.'

        col_names = [c['name'] if isinstance(c, dict) else str(c) for c in cols]

        # Hitung lebar kolom
        col_widths = [len(c) for c in col_names]
        for row in rows[:max_rows]:
            for i, v in enumerate(row):
                col_widths[i] = max(col_widths[i], len(str(v) if v is not None else ''))

        def _is_num(val):
            try:
                float(str(val).replace(',', ''))
                return True
            except Exception:
                return False

        is_numeric = [_is_num(rows[0][i]) if rows[0][i] is not None else False
                      for i in range(len(col_names))]

        def fmt_row(vals):
            parts = []
            for i, v in enumerate(vals):
                s = str(v) if v is not None else ''
                parts.append(s.rjust(col_widths[i]) if is_numeric[i] else s.ljust(col_widths[i]))
            return ' | '.join(parts)

        separator = '-+-'.join('-' * w for w in col_widths)
        lines = [fmt_row(col_names), separator]

        for idx, row in enumerate(rows[:max_rows], 1):
            lines.append(f"{idx:>2}. {fmt_row(row)}")

        total = len(rows)
        if total > max_rows:
            lines.append(f"\nTotal: {total} baris | Menampilkan {max_rows}")
        else:
            lines.append(f"\nTotal: {total} baris")

        return '\n'.join(lines)


def extract_sql(text: str) -> Optional[str]:
    """Ekstrak SQL query dari teks AI response."""
    match = re.search(r'```sql\s*(.*?)\s*```', text, re.DOTALL | re.IGNORECASE)
    if match:
        return match.group(1).strip()
    match = re.search(r'(SELECT\s+.+?)(?:;|$)', text, re.DOTALL | re.IGNORECASE)
    if match:
        return match.group(1).strip()
    return None


def main():
    """
    Entry point untuk Hermes skill.
    Hermes akan panggil script ini dengan pertanyaan user sebagai argumen.

    Usage:
        python3 metabase_client.py "tampilkan 5 data customer"
        python3 metabase_client.py --schema
        python3 metabase_client.py --sql "SELECT * FROM people LIMIT 5"
    """
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument('question', nargs='?', help='Pertanyaan dalam bahasa natural')
    parser.add_argument('--schema', action='store_true', help='Tampilkan schema database')
    parser.add_argument('--sql', help='Jalankan SQL langsung')
    parser.add_argument('--tables', action='store_true', help='List semua tabel')
    args = parser.parse_args()

    client = MetabaseClient()

    # Mode: tampilkan schema
    if args.schema:
        print(client.get_schema_context())
        return

    # Mode: list tabel
    if args.tables:
        tables = client.get_tables()
        for t in tables:
            print(f"  - {t['name']} (ID: {t['id']})")
        return

    # Mode: jalankan SQL langsung
    if args.sql:
        result = client.run_query(args.sql)
        print(MetabaseClient.format_result(result))
        return

    # Mode: pertanyaan natural language
    # Hermes akan generate SQL dari context schema + pertanyaan user
    if args.question:
        schema_ctx = client.get_schema_context()
        print(f"[SCHEMA]\n{schema_ctx}\n")
        print(f"[QUESTION]\n{args.question}\n")
        print("[INSTRUCTION]")
        print("Generate SQL query untuk menjawab pertanyaan di atas.")
        print("Gunakan H2 SQL syntax (bukan PostgreSQL/MySQL).")
        print("Return ONLY SQL query dalam format: ```sql ... ```")
        return

    parser.print_help()


if __name__ == '__main__':
    main()
