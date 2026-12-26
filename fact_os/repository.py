"""Local-only semantic facts. Every reader pins one immutable Parquet catalog.

No HTTP, synchronization, or legacy-source dependency belongs in this module.
"""
from datetime import date, timedelta
from enum import Enum
import json
import math
import hashlib
import fcntl
import os
from pathlib import Path
import re
import shutil
import tempfile
import time
from urllib.parse import parse_qs, urlparse

import duckdb
from .contracts import Contract, ident


class PriceType(str, Enum):
    RAW_CLOSE = 'closeunadj'
    SPLIT_ADJUSTED_CLOSE = 'close'
    TOTAL_RETURN_ADJUSTED_CLOSE = 'closeadj'


class MissingData(LookupError):
    pass


class PITUnavailable(ValueError):
    pass


SECURITY_TABLES = ('SEP', 'SF1', 'SFP', 'stocks', 'fundamentals', 'funds')
INVESTOR_TABLES = ('SF3B', 'holdings_investor')
DIMENSIONS = ('ARQ', 'ARY', 'ART', 'MRQ', 'MRY', 'MRT')
SECURITY_TYPES = ('SHR', 'CLL', 'PUT', 'WNT', 'DBT', 'PRF', 'FND', 'UND')


def _date(value):
    return value if isinstance(value, date) else date.fromisoformat(str(value))


def _previous_quarter(value):
    q = _date(value)
    if (q.month, q.day) not in ((3, 31), (6, 30), (9, 30), (12, 31)):
        raise ValueError('quarter-end required')
    return q.replace(day=1, month=((q.month - 1) // 3) * 3 + 1) - timedelta(days=1)


def _literal(value):
    return "'" + str(value).replace("'", "''") + "'"


def _cik(value):
    """Only an explicit SEC URL establishes issuer/filer identity."""
    parsed = urlparse(value or '')
    if parsed.hostname not in ('sec.gov', 'www.sec.gov'):
        return None
    query = {key.lower(): val for key, val in parse_qs(parsed.query).items()}
    candidate = (query.get('cik') or [None])[0]
    if candidate is None:
        match = re.search(r'/data/(\d+)(?:/|$)', parsed.path, re.I)
        candidate = match[1] if match else None
    return str(int(candidate)) if candidate and candidate.isdigit() and int(candidate) > 0 else None


_PID_TEMP_RE = re.compile(r'^fact-query-p(\d+)-')
_LAST_TEMP_SWEEP_AT = 0.0
_TEMP_SWEEP_INTERVAL_S = 60.0
_STALE_LEGACY_TEMP_S = 1800.0


def _pid_is_alive(pid):
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        # Process exists under another UID; never touch its workspace.
        return True
    except OSError:
        return False


def cleanup_stale_query_temps(temporary_root=None, *, stale_seconds=_STALE_LEGACY_TEMP_S, force=False):
    """Best-effort reaper for orphaned DuckDB query spill directories.

    Immediately reaps PID-stamped `fact-query-p<pid>-*` dirs whose owning PID
    is dead (e.g. after SIGKILL / OOM), and reaps legacy `fact-query-*` dirs
    older than `stale_seconds`. Never removes active live-PID directories.
    """
    global _LAST_TEMP_SWEEP_AT
    now = time.time()
    if not force and (now - _LAST_TEMP_SWEEP_AT) < _TEMP_SWEEP_INTERVAL_S:
        return 0
    _LAST_TEMP_SWEEP_AT = now
    base = Path(temporary_root).resolve() if temporary_root else Path(tempfile.gettempdir())
    if not base.is_dir():
        return 0
    removed = 0
    try:
        entries = list(base.iterdir())
    except OSError:
        return 0
    for entry in entries:
        name = entry.name
        if not name.startswith('fact-query-'):
            continue
        try:
            if not entry.is_dir() or entry.is_symlink():
                continue
            match = _PID_TEMP_RE.match(name)
            if match:
                owner_pid = int(match.group(1))
                if owner_pid == os.getpid() or _pid_is_alive(owner_pid):
                    continue
                shutil.rmtree(entry, ignore_errors=True)
                removed += 1
            else:
                age = now - entry.stat().st_mtime
                if age >= stale_seconds:
                    shutil.rmtree(entry, ignore_errors=True)
                    removed += 1
        except OSError:
            continue
    return removed


def _default_duckdb_limits():
    mem = os.environ.get('FACT_OS_MEMORY_LIMIT', '').strip().upper()
    if not re.fullmatch(r'[1-9]\d{1,4}(?:MB|GB)', mem):
        low_ram = False
        try:
            low_ram = os.sysconf('SC_PAGE_SIZE') * os.sysconf('SC_PHYS_PAGES') < 4 * 1024 ** 3
        except (AttributeError, ValueError, OSError):
            low_ram = False
        mem = '256MB' if low_ram else '512MB'
    raw_threads = os.environ.get('FACT_OS_THREADS', '').strip()
    if raw_threads.isdigit() and 1 <= int(raw_threads) <= 8:
        threads = int(raw_threads)
    else:
        threads = 1 if mem == '256MB' else 2
    return mem, threads


class FactRepository:
    def __init__(self, root, *, lazy_views=False):
        self.root = Path(root).resolve()
        self._lazy_views = bool(lazy_views)
        self.db, self._reader_lock, self._query_temporary = None, None, None
        if not (self.root / 'manifests/catalog.json').exists() and not (self.root / 'fact_os.duckdb').exists():
            raise MissingData('local Fact OS has not been backfilled')
        # GC takes this lock exclusively before unlinking retired generations.
        # Hold it before reading the catalog, throughout the pinned snapshot.
        # Creating an advisory lock is the only on-disk mutation by a reader.
        # Installed releases are read-only. API leases live in a separate
        # writable directory, keyed by immutable release root, never in Parquet.
        lease_dir = Path(os.environ['FACT_OS_LEASE_ROOT']).resolve() if os.environ.get('FACT_OS_LEASE_ROOT') else self.root / 'sync'
        lease_dir.mkdir(parents=True,exist_ok=True)
        self._lease_dir = lease_dir
        lease_name = hashlib.sha256(str(self.root).encode()).hexdigest()+'.lock' if os.environ.get('FACT_OS_LEASE_ROOT') else 'readers.lock'
        self._reader_lock = (lease_dir / lease_name).open('a')
        try:
            fcntl.flock(self._reader_lock, fcntl.LOCK_SH)
            self._open_snapshot()
        except Exception:
            self.close()
            raise

    def _open_snapshot(self):
        self._contracts, self._states, self._datasets = {}, {}, set()
        self._partition_files, self._partition_buckets, self._bound_views = {}, {}, set()
        self._identities, self._investors = {}, None
        self._master_ready = False
        self._fund_research_index = False
        manifest = self.root / 'manifests' / 'catalog.json'
        if manifest.exists():
            manifest_bytes = manifest.read_bytes()
            catalog = json.loads(manifest_bytes)
            if catalog.get('version') != 1:
                raise MissingData('unsupported Fact OS catalog version')
            self.generation = hashlib.sha256(manifest_bytes).hexdigest()
            # DuckDB's default relative spill directory would try to write into
            # immutable application code on AWS. Each reader owns only its
            # temporary workspace, outside canonical and installed artifacts.
            temporary_root=os.environ.get('FACT_OS_TEMP_ROOT')
            if temporary_root:Path(temporary_root).mkdir(parents=True,exist_ok=True)
            cleanup_stale_query_temps(temporary_root)
            self._query_temporary=tempfile.TemporaryDirectory(prefix=f'fact-query-p{os.getpid()}-',dir=temporary_root)
            self.db = duckdb.connect(':memory:',config={'temp_directory':self._query_temporary.name})
            mem_limit, thread_count = _default_duckdb_limits()
            self.db.execute(f"SET memory_limit='{mem_limit}'")
            self.db.execute(f'SET threads={thread_count}')
            self.db.execute('SET enable_object_cache=true')
            self.db.execute('SET enable_progress_bar=false')
            try:
                for table, item in catalog.get('datasets', {}).items():
                    self._contracts[table] = Contract.from_ddl(table, item['ddl'])
                    self._states[table] = item.get('state') or {}
                    files, bucketed = [], []
                    for part in item.get('partitions', []):
                        relative = Path(part['path'])
                        path = (self.root / relative).resolve()
                        if relative.is_absolute() or not path.is_relative_to(self.root / 'parquet'):
                            raise MissingData('catalog partition path escapes the local Parquet store')
                        if not path.is_file():
                            raise MissingData(f'{table}: catalog partition file is missing')
                        files.append(str(path))
                        bucketed.append((part.get('bucket'), str(path)))
                    self._bind(table, files, bucketed)
            except Exception:
                self.db.close()
                raise
        else:
            # Compatibility with older archives only. New stores publish JSON
            # atomically, so ordinary readers never lock the writer's DuckDB.
            self.generation = None
            if not (self.root / 'fact_os.duckdb').exists():
                raise MissingData('local Fact OS has not been backfilled')
            self.db = duckdb.connect(str(self.root / 'fact_os.duckdb'), read_only=True)
            self.db.execute('SET enable_object_cache=true')
            self.db.execute('SET enable_progress_bar=false')
            for table, ddl in self.db.execute('SELECT dataset,ddl FROM contracts').fetchall():
                self._contracts[table] = Contract.from_ddl(table, ddl)
            self._states = {row['dataset']: row for row in self._rows('SELECT * FROM sync_state')}
            for (table,) in self.db.execute('SELECT DISTINCT dataset FROM partitions').fetchall():
                part_rows = self.db.execute(
                    'SELECT bucket, path FROM partitions WHERE dataset=? ORDER BY bucket', [table]).fetchall()
                files = [str(self.root / row[1]) for row in part_rows]
                bucketed = [(row[0], str(self.root / row[1])) for row in part_rows]
                self._bind(table, files, bucketed)

    def _bind(self, table, files, bucketed=None):
        if files:
            self._datasets.add(table)
            self._partition_files[table] = list(files)
            self._partition_buckets[table] = list(bucketed) if bucketed is not None else [(None, f) for f in files]
            if not self._lazy_views:
                self._ensure_view(table)

    def _bucket_files(self, table, *, min_bucket=None, max_bucket=None):
        """Return yearly partition paths matching [min_bucket, max_bucket], or None if unbucketed."""
        bucketed = self._partition_buckets.get(table) or []
        if (min_bucket is None and max_bucket is None) or len(bucketed) < 2:
            return None
        if not all(isinstance(b, int) and b >= 1900 for b, _ in bucketed):
            return None
        return [
            path for bucket, path in bucketed
            if (min_bucket is None or bucket >= min_bucket) and (max_bucket is None or bucket <= max_bucket)
        ]

    def _ensure_view(self, table):
        if table not in self._bound_views and table in self._partition_files:
            files = self._partition_files[table]
            self.db.execute(f'CREATE TEMP VIEW {ident(table)} AS SELECT * FROM read_parquet([' +
                            ','.join(_literal(path) for path in files) + '], union_by_name=true)')
            self._bound_views.add(table)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()

    def close(self):
        try:
            if self.db is not None:
                self.db.close()
                self.db = None
        finally:
            try:
                if self._reader_lock is not None:
                    try:
                        fcntl.flock(self._reader_lock, fcntl.LOCK_UN)
                    finally:
                        self._reader_lock.close()
                        self._reader_lock = None
            finally:
                if self._query_temporary is not None:
                    temp_path = self._query_temporary.name
                    try:
                        self._query_temporary.cleanup()
                    except OSError:
                        shutil.rmtree(temp_path, ignore_errors=True)
                    finally:
                        self._query_temporary = None

    def _rows(self, sql, params=()):
        cur = self.db.execute(sql, params)
        names = [column[0] for column in cur.description]
        return [dict(zip(names, row)) for row in cur.fetchall()]

    def _require(self, table):
        if table not in self._datasets:
            raise MissingData(f'{table}: no local dataset; network fallback is disabled')
        self._ensure_view(table)

    def _lineage(self, table, row):
        return {'source': 'Sharadar', 'table': table,
                'key': {key: row[key] for key in self._contracts[table].keys},
                'lastupdated': row.get('lastupdated'), 'ingestion_run': row['_ingestion_run'],
                'observed_at': row['_observed_at'], 'catalog_generation': self.generation,
                'quality_issues': row.get('_quality_issues') or None}

    def get_coverage(self):
        return [{'dataset': table, **state, 'locally_available': table in self._datasets}
                for table, state in sorted(self._states.items())]

    def get_insider_transactions(self, ticker, start, as_of):
        """Bounded filing-date window; a current vendor snapshot, NOT a vintage archive.

        SF2 does not contain accession IDs or original/amended filing links. Keep
        those limitations explicit instead of claiming strict historical replay.
        """
        first, cutoff = _date(start), _date(as_of)
        if first > cutoff or (cutoff - first).days > 370:
            raise ValueError('insiders requires a filing window of at most one year')
        identity = self.resolve_security(ticker)
        self._require('insiders')
        aliases = identity['aliases']
        marks = ','.join('?' for _ in aliases)
        count = self.db.execute(f'SELECT count(*) FROM insiders WHERE ticker IN ({marks}) AND date>=? AND date<=?',
                                [*aliases, first, cutoff]).fetchone()[0]
        if count > 20000:
            raise MissingData('insider filing window too large; select a shorter window')
        rows = self._security_rows('insiders', identity, 'date>=? AND date<=?',
                                   [first, cutoff], 'date DESC,ownername,formtype,rownum')
        for row in rows:
            # Do not include catalog generation or ingestion timestamps: a price
            # refresh must not change a saved financial evidence identity.
            content = {key: row.get(key) for key, _ in self._contracts['insiders'].columns}
            row['fact_id'] = hashlib.sha256(json.dumps(content, sort_keys=True, default=str,
                                                      separators=(',', ':')).encode()).hexdigest()
            row['provenance'] = self._lineage('insiders', row)
        return {'ticker': identity['ticker'], 'security_id': identity['security_id'],
                'company_id': identity['company_id'], 'generation': self.generation,
                'source_as_of': self._states['insiders'].get('max_date'),
                'pit_basis': 'filing_date_filtered_current_vendor_snapshot', 'rows': rows}

    def _master(self):
        self._require('tickers')
        if not self._master_ready:
            # Materialize this small dimension once, not one Parquet scan per
            # holding. All indexes are private to this read-only fact session.
            self.db.execute('CREATE TEMP TABLE _master AS SELECT * FROM tickers')
            self.db.execute('CREATE INDEX _master_ticker ON _master(ticker)')
            self.db.execute('CREATE INDEX _master_perm ON _master(permaticker)')
            self._master_ready = True

    def resolve_security(self, ticker):
        ticker = str(ticker).strip()
        if ticker in self._identities:
            return self._identities[ticker]
        self._master()
        clause = '"table" IN (' + ','.join('?' for _ in SECURITY_TABLES) + ')'
        by_id = ticker.startswith('sharadar:security:')
        field, value = ('permaticker', ticker.rsplit(':', 1)[1]) if by_id else ('ticker', ticker.upper())
        rows = self._rows(f'SELECT * FROM _master WHERE {field}=? AND {clause}', [value, *SECURITY_TABLES])
        alias_evidence = []
        if not rows and not by_id and 'actions' in self._datasets:
            self._require('actions')
            # Merger, spinoff and relatedticker links do NOT establish one security.
            alias_evidence = self._rows("SELECT * FROM actions WHERE contraticker=? AND action IN ('tickerchangefrom','tickerchangeto')", [value])
            candidates = sorted({row['ticker'] for row in alias_evidence})
            if candidates:
                marks = ','.join('?' for _ in candidates)
                rows = self._rows(f'SELECT * FROM _master WHERE ticker IN ({marks}) AND {clause}', [*candidates, *SECURITY_TABLES])
        identities = {str(row['permaticker']) for row in rows}
        if len(identities) != 1:
            raise MissingData('security identity missing or ambiguous; supply a verified security mapping')
        perm = next(iter(identities))
        rows = self._rows(f'SELECT * FROM _master WHERE permaticker=? AND {clause}', [perm, *SECURITY_TABLES])
        ciks = {cik for row in rows if (cik := _cik(row.get('secfilings')))}
        if len(ciks) > 1:
            raise MissingData('conflicting issuer CIK metadata for one security')
        latest = max(rows, key=lambda row: (str(row.get('lastpricedate') or ''),
                    str(row.get('lastupdated') or ''), row['ticker'] == value, row['ticker']))
        price_datasets = sorted({{'SEP':'stocks','stocks':'stocks','SFP':'funds','funds':'funds'}[row['table']]
                                for row in rows if row['table'] in ('SEP','stocks','SFP','funds')})
        result = {'security_id': f'sharadar:security:{perm}',
                  'company_id': f'sec:cik:{next(iter(ciks))}' if ciks else None,
                  'ticker': latest['ticker'], 'requested_ticker': ticker,
                  'permaticker': latest['permaticker'], 'aliases': sorted({row['ticker'] for row in rows}),
                  'company_identity_status': 'verified_cik' if ciks else 'unresolved',
                  'price_datasets': price_datasets,
                  'price_dataset': price_datasets[0] if len(price_datasets)==1 else None,
                  'identity_basis': 'current_security_master_not_historical_universe',
                  'provenance': [self._lineage('tickers', row) for row in rows] +
                                [self._lineage('actions', row) for row in alias_evidence]}
        self._identities[ticker] = result
        return result

    def get_ticker_history(self, ticker):
        identity = self.resolve_security(ticker)
        self._require('actions')
        marks = ','.join('?' for _ in identity['aliases'])
        rows = self._rows(f"SELECT * FROM actions WHERE ticker IN ({marks}) AND action IN ('tickerchangefrom','tickerchangeto') ORDER BY date,action", identity['aliases'])
        events = {}
        for row in rows:
            event = events.setdefault(row['date'], {'effective_date': row['date'], 'from_ticker': None,
                'to_ticker': None, 'security_id': identity['security_id'], 'company_id': identity['company_id'], 'provenance': []})
            field = 'from_ticker' if row['action'] == 'tickerchangefrom' else 'to_ticker'
            if event[field] not in (None, row['contraticker']):
                raise MissingData('conflicting ticker-change history')
            event[field] = row['contraticker']
            event['provenance'].append(self._lineage('actions', row))
        return list(events.values())

    def _dedupe_security_rows(self, table, rows):
        # Retained old-name archives may coexist with rewired current history.
        # Deduplicate identical facts only. Conflicts are explicit, not guessed.
        keys = [key for key in self._contracts[table].keys if key != 'ticker']
        seen, result = {}, []
        ignored = {'ticker', 'lastupdated', '_ingestion_run', '_observed_at'}
        for row in rows:
            key = tuple(row[field] for field in keys)
            comparable = {field: value for field, value in row.items() if field not in ignored}
            if key in seen:
                if seen[key] != comparable:
                    raise MissingData(f'{table}: conflicting retained ticker-alias facts')
                continue
            seen[key] = comparable
            result.append(row)
        return result

    def _table_source_sql(self, table, *, min_bucket=None, max_bucket=None):
        pruned = self._bucket_files(table, min_bucket=min_bucket, max_bucket=max_bucket)
        if pruned is None or len(pruned) >= len(self._partition_files.get(table, ())):
            return ident(table)
        if not pruned:
            return None
        return 'read_parquet([' + ','.join(_literal(path) for path in pruned) + '], union_by_name=true)'

    def _security_rows(self, table, identity, condition='', params=(), order='date', *, min_bucket=None, max_bucket=None):
        self._require(table)
        source_sql = self._table_source_sql(table, min_bucket=min_bucket, max_bucket=max_bucket)
        if source_sql is None:
            return []
        aliases = identity['aliases']
        marks = ','.join('?' for _ in aliases)
        rows = self._rows(f'SELECT * FROM {source_sql} WHERE ticker IN ({marks})' +
                         (' AND ' + condition if condition else '') + f' ORDER BY {order}', [*aliases, *params])
        return self._dedupe_security_rows(table, rows)

    def _price_basis(self, price_type):
        if isinstance(price_type, PriceType):
            return price_type
        try:
            return PriceType[str(price_type)]
        except KeyError as exc:
            raise ValueError('explicit RAW_CLOSE, SPLIT_ADJUSTED_CLOSE or TOTAL_RETURN_ADJUSTED_CLOSE required') from exc

    def _price_result(self, row, basis, identity, dataset):
        value = row[basis.value]
        if value is None or not math.isfinite(value) or value <= 0:
            raise MissingData(f'{dataset}: invalid {basis.name} observation')
        return {'date': row['date'], 'value': value, 'price_type': basis.name,
                'security_id': identity['security_id'], 'company_id': identity['company_id'],
                'ticker': identity['ticker'], 'currency': 'USD',
                'available_at': row['date'], 'availability_precision': 'session_date_end_of_day',
                'adjustment_basis': 'vendor_current_adjustment_factors' if basis != PriceType.RAW_CLOSE else 'historical_quoted_price',
                'provenance': self._lineage(dataset, row)}

    def _price_dataset(self, dataset, identity):
        if dataset == 'auto':
            dataset = identity['price_dataset']
            if dataset is None:
                raise MissingData('security master does not establish one unambiguous price dataset')
        return dataset

    def get_price_history(self, ticker, start, end, price_type, *, dataset='auto'):
        identity = self.resolve_security(ticker)
        dataset = self._price_dataset(dataset, identity)
        if dataset not in ('stocks', 'funds'):
            raise ValueError('invalid price dataset')
        basis = self._price_basis(price_type)
        s_date, e_date = _date(start), _date(end)
        if s_date > e_date:
            raise ValueError('start must not be after end')
        rows = self._security_rows(
            dataset, identity, 'date BETWEEN ? AND ?', [start, end],
            min_bucket=s_date.year, max_bucket=e_date.year,
        )
        return [self._price_result(row, basis, identity, dataset) for row in rows]

    def get_price_histories(self, spans, price_type):
        """Bounded multi-security history, one scan per canonical price table.

        Exact same identity, price and alias-conflict rules as the singular
        reader. Compact points retain source natural keys; generation + table
        locate the immutable full facts, without repeating lineage per day.
        No forward filling, provider fallback or writer database reads.
        """
        if not isinstance(spans, list) or not 1 <= len(spans) <= 512:
            raise ValueError('one to 512 historical security spans required')
        basis = self._price_basis(price_type)
        series, groups = [], {'stocks': [], 'funds': []}
        for index, span in enumerate(spans):
            start, end = _date(span['start']), _date(span['end'])
            if start > end or (end - start).days > 20000:
                raise ValueError('invalid bounded history span')
            identity = self.resolve_security(span['ticker'])
            dataset = self._price_dataset('auto', identity)
            self._require(dataset)
            groups[dataset].extend((index, alias, start, end) for alias in identity['aliases'])
            series.append({'requested': span['ticker'], 'security_id': identity['security_id'],
                           'company_id': identity['company_id'], 'ticker': identity['ticker'],
                           'aliases': identity['aliases'], 'table': dataset, 'currency': 'USD',
                           'price_type': basis.name, 'start': start, 'end': end, 'points': []})
        count = 0
        for dataset, wanted in groups.items():
            if not wanted:
                continue
            min_start, max_end = min(r[2] for r in wanted), max(r[3] for r in wanted)
            source_sql = self._table_source_sql(dataset, min_bucket=min_start.year, max_bucket=max_end.year)
            if source_sql is None:
                continue
            aliases = sorted({row[1] for row in wanted})
            # Explicit ticker/date predicates preserve Parquet pruning, while
            # the join applies each requested security's exact date bounds.
            sql = (f'SELECT w.requested, p.* FROM {source_sql} p JOIN '
                   f'(VALUES {",".join("(?,?,?,?)" for _ in wanted)}) w(requested,alias,start_date,end_date) '
                   'ON p.ticker=w.alias AND p.date BETWEEN w.start_date AND w.end_date '
                   f'WHERE p.ticker IN ({",".join("?" for _ in aliases)}) AND p.date BETWEEN ? AND ? '
                   'ORDER BY w.requested,p.date,p.ticker')
            cursor = self.db.execute(sql, [v for row in wanted for v in row] + aliases +
                                     [min_start, max_end])
            columns = [c[0] for c in cursor.description]
            ignored = {'requested', 'ticker', 'lastupdated', '_ingestion_run', '_observed_at'}
            previous_key, previous_fact = None, None
            while batch := cursor.fetchmany(4096):
                for values in batch:
                    row = dict(zip(columns, values))
                    key = (row['requested'], row['date'])
                    comparable = {k: v for k, v in row.items() if k not in ignored}
                    if key == previous_key:
                        if comparable != previous_fact:
                            raise MissingData(f'{dataset}: conflicting retained ticker-alias facts')
                        continue
                    value = row[basis.value]
                    if value is None or not math.isfinite(value) or value <= 0:
                        raise MissingData(f'{dataset}: invalid {basis.name} observation')
                    series[row['requested']]['points'].append([row['date'], value, row['ticker']])
                    previous_key, previous_fact = key, comparable
                    count += 1
                    if count > 2000000:
                        raise MissingData('historical price batch too large; narrow security spans')
        return {'version': 'canonical-price-histories-v1', 'generation': self.generation,
                'columns': ['date', 'value', 'source_ticker'],
                'availability_precision': 'session_date_end_of_day',
                'adjustment_basis': 'vendor_current_adjustment_factors' if basis != PriceType.RAW_CLOSE else 'historical_quoted_price',
                'series': series}

    def get_price(self, ticker, as_of, price_type, *, dataset='auto'):
        identity = self.resolve_security(ticker)
        dataset = self._price_dataset(dataset, identity)
        if dataset not in ('stocks', 'funds'):
            raise ValueError('invalid price dataset')
        self._require(dataset)
        basis = self._price_basis(price_type)
        marks = ','.join('?' for _ in identity['aliases'])
        cutoff_year = _date(as_of).year
        bucketed = self._partition_buckets.get(dataset) or []
        if len(bucketed) >= 2 and all(isinstance(b, int) and b >= 1900 for b, _ in bucketed):
            for bucket, path in reversed(bucketed):
                if bucket > cutoff_year:
                    continue
                last = self.db.execute(
                    f'SELECT max(date) FROM read_parquet({_literal(path)}) WHERE ticker IN ({marks}) AND date<=?',
                    [*identity['aliases'], as_of],
                ).fetchone()[0]
                if last is not None:
                    rows = self._security_rows(dataset, identity, 'date=?', [last], min_bucket=bucket, max_bucket=bucket)
                    return self._price_result(rows[0], basis, identity, dataset)
            return None
        last = self.db.execute(f'SELECT max(date) FROM {ident(dataset)} WHERE ticker IN ({marks}) AND date<=?', [*identity['aliases'], as_of]).fetchone()[0]
        if last is None:
            return None
        rows = self._security_rows(dataset, identity, 'date=?', [last])
        return self._price_result(rows[0], basis, identity, dataset)

    def get_prices(self, tickers, as_of, price_type, *, dataset='auto'):
        self._price_basis(price_type)
        if dataset == 'auto':
            requested = list(dict.fromkeys(tickers))
            grouped = {'stocks': [], 'funds': []}
            result = dict.fromkeys(requested)
            for ticker in requested:
                try:
                    known_dataset = self._price_dataset('auto', self.resolve_security(ticker))
                    grouped[known_dataset].append(ticker)
                except MissingData:
                    pass
            for known_dataset, group in grouped.items():
                if group and known_dataset in self._datasets:
                    result.update(self.get_prices(group, as_of, price_type, dataset=known_dataset))
            return result
        if dataset not in ('stocks', 'funds'):
            raise ValueError('invalid price dataset')
        self._require(dataset)
        basis = self._price_basis(price_type)
        requested = list(dict.fromkeys(tickers))
        identities = {}
        for ticker in requested:
            try:
                identities[ticker] = self.resolve_security(ticker)
            except MissingData:
                # A private/non-US or ambiguous security must not erase valid
                # observations for the remainder of a dashboard's batch.
                pass
        if not identities:
            return dict.fromkeys(requested)
        result = dict.fromkeys(requested)
        invalid = set()
        cutoff_year = _date(as_of).year

        def populate_from_window(subset_tickers, min_b, max_b):
            if not subset_tickers:
                return
            source_sql = self._table_source_sql(dataset, min_bucket=min_b, max_bucket=max_b)
            if source_sql is None:
                return
            pairs = [(t, alias) for t in subset_tickers for alias in identities[t]['aliases']]
            values = ','.join('(?,?)' for _ in pairs)
            rows = self._rows(
                f'SELECT p.*,requested FROM {source_sql} p JOIN (VALUES {values}) wanted(requested,alias) ON p.ticker=wanted.alias WHERE p.date<=? QUALIFY p.date=max(p.date) OVER (PARTITION BY requested)',
                [item for pair in pairs for item in pair] + [as_of],
            )
            for row in rows:
                ticker_key = row.pop('requested')
                if ticker_key in invalid:
                    continue
                try:
                    fact = self._price_result(row, basis, identities[ticker_key], dataset)
                    if result[ticker_key] is not None and result[ticker_key]['value'] != fact['value']:
                        raise MissingData(f'{dataset}: conflicting retained ticker-alias prices')
                    result[ticker_key] = fact
                except MissingData:
                    # Fail this security closed, not every unrelated quote in the
                    # dashboard. Singular methods retain the explicit exception.
                    result[ticker_key] = None
                    invalid.add(ticker_key)

        if self._bucket_files(dataset, min_bucket=cutoff_year - 1, max_bucket=cutoff_year) is not None:
            populate_from_window(list(identities.keys()), cutoff_year - 1, cutoff_year)
            unresolved = [t for t in identities if result[t] is None and t not in invalid]
            if unresolved:
                populate_from_window(unresolved, None, cutoff_year - 2)
        else:
            populate_from_window(list(identities.keys()), None, None)
        return result

    def get_latest_fundamentals(self, tickers, dimension='ART', *, as_of=None):
        """Batch latest report period, then latest eligible filing within it."""
        self._require('fundamentals')
        if dimension not in DIMENSIONS:
            raise ValueError('invalid dimension')
        if as_of is not None and not dimension.startswith('AR'):
            raise PITUnavailable('MR dimensions contain restatements; historical as-of requires AR')
        requested = list(dict.fromkeys(tickers))
        identities = {}
        for ticker in requested:
            try:
                identities[ticker] = self.resolve_security(ticker)
            except MissingData:
                pass
        if not identities:
            return dict.fromkeys(requested)
        pairs = [(ticker, alias) for ticker, identity in identities.items() for alias in identity['aliases']]
        values = ','.join('(?,?)' for _ in pairs)
        params = [item for pair in pairs for item in pair] + [dimension]
        condition = 'p.dimension=?'
        if dimension.startswith('AR'):
            condition += ' AND p.reportperiod<=p.date'
        if as_of is not None:
            condition += ' AND p.date<=? AND p.reportperiod<=?'
            params += [as_of, as_of]
        rows = self._rows(f'SELECT p.*,requested FROM fundamentals p JOIN (VALUES {values}) wanted(requested,alias) ON p.ticker=wanted.alias WHERE {condition} QUALIFY dense_rank() OVER (PARTITION BY requested ORDER BY p.reportperiod DESC,p.date DESC)=1', params)
        result = dict.fromkeys(requested)
        invalid = set()
        for row in rows:
            ticker = row.pop('requested')
            if ticker in invalid:
                continue
            identity = identities[ticker]
            fact = {**row, 'security_id': identity['security_id'], 'company_id': identity['company_id'],
                'period_end': row['reportperiod'], 'datekey': row['date'],
                'available_at': row['date'] if dimension.startswith('AR') else None,
                'pit_basis': 'as_reported_filing_date_day_precision' if dimension.startswith('AR') else 'restated_non_pit',
                'provenance': self._lineage('fundamentals', row)}
            if result[ticker] is not None:
                ignored = {'ticker', 'lastupdated', '_ingestion_run', '_observed_at', 'provenance'}
                if {k:v for k,v in fact.items() if k not in ignored} != {k:v for k,v in result[ticker].items() if k not in ignored}:
                    result[ticker] = None
                    invalid.add(ticker)
                    continue
            result[ticker] = fact
        return result

    _FUNDAMENTAL_RESEARCH_FIELDS = (
        'ticker', 'dimension', 'calendardate', 'date', 'reportperiod', 'fiscalperiod',
        'lastupdated', 'revenue', 'cor', 'gp', 'opex', 'opinc', 'ebit', 'intexp',
        'taxexp', 'netinc', 'netinccmn', 'rnd', 'sgna', 'sharesbas', 'shareswa',
        'shareswadil', 'dps', 'cashneq', 'receivables', 'inventory', 'assetsc',
        'ppnenet', 'intangibles', 'assets', 'payables', 'liabilitiesc', 'debt',
        'liabilities', 'equity', 'workingcapital', 'invcap', 'deposits', 'ncfo',
        'capex', 'fcf', 'ncfi', 'ncff', 'sbcomp', 'ncfcommon', 'ncfdebt',
        'ncfdiv', 'depamor', 'ncf', 'roic', 'currency',
    )

    _COMPANY_STATEMENT_FIELDS = (
        *_FUNDAMENTAL_RESEARCH_FIELDS,
        'ebitda', 'ebitdamargin', 'grossmargin', 'netmargin', 'eps', 'epsdil',
        'fcfps', 'bvps', 'roe', 'roa', 'de', 'currentratio', 'divyield',
        'payoutratio', 'price',
    )

    @staticmethod
    def _finite_number(value):
        return value if isinstance(value, (int, float)) and math.isfinite(value) else None

    @classmethod
    def _research_point(cls, row, lineage):
        point = {field: row.get(field) for field in cls._COMPANY_STATEMENT_FIELDS if field in row}
        point.update({'period_end': row['reportperiod'], 'available_at': row['date'],
                      'pit_basis': 'as_reported_filing_date_day_precision',
                      'provenance': lineage})
        return point

    @classmethod
    def _quarter_metrics(cls, points):
        """Deterministic, null-preserving metrics from comparable reported quarters."""
        # Discovery and detail use the same bounded comparison population.
        points = points[:8]
        # SQL row_number is an observation rank, not a fiscal-quarter offset.
        # Missing quarters must leave holes in TTM and YoY comparisons. Report
        # dates tolerate normal 52/53-week fiscal calendars, not short periods.
        dated = [point for point in points if point.get('reportperiod')]
        if dated:
            anchor = max(_date(point['reportperiod']) for point in dated)
            by_rank, ambiguous = {}, set()
            for point in dated:
                days = (anchor - _date(point['reportperiod'])).days
                offset = round(days / 91.3125)
                if abs(days - offset * 91.3125) > 21:
                    continue
                rank = offset + 1
                if rank in by_rank:
                    ambiguous.add(rank)
                by_rank[rank] = point
            for rank in ambiguous:
                by_rank.pop(rank, None)
        else:
            by_rank = {point['quarter_rank']: point for point in points}

        def n(rank, field):
            return cls._finite_number(by_rank.get(rank, {}).get(field))

        def sum4(start, field):
            values = [n(rank, field) for rank in range(start, start + 4)]
            return sum(values) if all(value is not None for value in values) else None

        def ratio(a, b):
            return a / b if a is not None and b is not None and b != 0 else None

        def growth(a, b):
            return a / b - 1 if a is not None and b is not None and b > 0 else None

        latest, year_ago = by_rank.get(1), by_rank.get(5)
        previous, previous_year = by_rank.get(2), by_rank.get(6)
        current = {field: sum4(1, field) for field in
                   ('revenue', 'gp', 'opinc', 'ebit', 'netinccmn', 'ncfo', 'capex',
                    'fcf', 'sbcomp', 'rnd', 'sgna', 'ncfcommon', 'ncfdiv', 'intexp')}
        prior_q = {field: sum4(2, field) for field in current}
        prior_y = {field: sum4(5, field) for field in current}
        latest_shares = n(1, 'shareswadil') or n(1, 'sharesbas')
        year_shares = n(5, 'shareswadil') or n(5, 'sharesbas')
        current_eps = ratio(current['netinccmn'], latest_shares)
        prior_eps = ratio(prior_y['netinccmn'], year_shares)
        current_invcap, prior_invcap = n(1, 'invcap'), n(5, 'invcap')
        average_invcap = (current_invcap + prior_invcap) / 2 if current_invcap is not None and prior_invcap is not None else None
        return {
            'revenueGrowth': growth(n(1, 'revenue'), n(5, 'revenue')),
            'priorRevenueGrowth': growth(n(2, 'revenue'), n(6, 'revenue')),
            'ttmRevenue': current['revenue'], 'ttmRevenuePriorQuarter': prior_q['revenue'],
            'ttmRevenuePriorYear': prior_y['revenue'],
            'grossMargin': ratio(current['gp'], current['revenue']),
            'grossMarginPriorQuarter': ratio(prior_q['gp'], prior_q['revenue']),
            'operatingMargin': ratio(current['opinc'], current['revenue']),
            'operatingMarginPriorQuarter': ratio(prior_q['opinc'], prior_q['revenue']),
            'operatingMarginPriorYear': ratio(prior_y['opinc'], prior_y['revenue']),
            'cfoMargin': ratio(current['ncfo'], current['revenue']),
            'cfoMarginPriorYear': ratio(prior_y['ncfo'], prior_y['revenue']),
            'fcfMargin': ratio(current['fcf'], current['revenue']),
            'fcfMarginPriorYear': ratio(prior_y['fcf'], prior_y['revenue']),
            'sbcMargin': ratio(current['sbcomp'], current['revenue']),
            'capexIntensity': ratio(-current['capex'] if current['capex'] is not None and current['capex'] <= 0 else None, current['revenue']),
            'capexIntensityPriorYear': ratio(-prior_y['capex'] if prior_y['capex'] is not None and prior_y['capex'] <= 0 else None, prior_y['revenue']),
            'dilutedSharesGrowth': growth(latest_shares, year_shares),
            'netIncomeGrowth': growth(current['netinccmn'], prior_y['netinccmn']),
            'perShareIncomeGrowth': growth(current_eps, prior_eps),
            'netCommonFinancing': current['ncfcommon'],
            'netDividendCashFlow': current['ncfdiv'],
            'preTaxCapitalReturn': ratio(current['ebit'], average_invcap),
            'vendorReportedRoic': n(1, 'roic'),
            'debt': n(1, 'debt'), 'cash': n(1, 'cashneq'),
            'interestCoverage': ratio(current['ebit'], abs(current['intexp']) if current['intexp'] is not None else None),
            'latestQuarterRevenue': n(1, 'revenue'),
            'latestQuarterOperatingIncome': n(1, 'opinc'),
            'latestQuarterFcf': n(1, 'fcf'),
            'latestDilutedShares': latest_shares,
            'ttmOperatingIncome': current['opinc'], 'ttmCfo': current['ncfo'],
            'ttmFcf': current['fcf'], 'ttmSbc': current['sbcomp'],
            'quarterCount': len(points),
            'annualComparisonReady': latest is not None and year_ago is not None,
            'sequentialComparisonReady': latest is not None and previous is not None,
            'priorSequentialYearReady': previous is not None and previous_year is not None,
        }

    def get_fundamental_change_universe(self, as_of, *, limit=6000):
        """One compact PIT scan for discovery; no valuation-model dependency."""
        self._require('fundamentals')
        self._require('stocks')
        self._master()
        limit = int(limit)
        if limit < 1 or limit > 10000:
            raise ValueError('fundamental universe limit must be between 1 and 10000')
        cutoff = _date(as_of)
        prior_date = cutoff - timedelta(days=365)
        price_start = prior_date - timedelta(days=35)
        fields = ','.join('f.' + ident(field) for field in self._FUNDAMENTAL_RESEARCH_FIELDS if field != 'currency')
        fields += ',f._ingestion_run,f._observed_at,f._quality_issues'
        rows = self._rows(f'''WITH revisions AS (
              SELECT {fields}, ROW_NUMBER() OVER (
                PARTITION BY f.ticker,f.reportperiod ORDER BY f.date DESC,f.lastupdated DESC
              ) revision_rank
              FROM fundamentals f
              WHERE f.dimension='ARQ' AND f.date<=? AND f.reportperiod<=f.date AND f.reportperiod<=?
            ), ranked AS (
              SELECT *,ROW_NUMBER() OVER(PARTITION BY ticker ORDER BY reportperiod DESC,date DESC) quarter_rank
              FROM revisions WHERE revision_rank=1
            ), master AS (
              SELECT ticker,name,exchange,category,sector,industry,sicsector,sicindustry,currency,location,
                permaticker,lastquarter,lastpricedate,secfilings,companysite
              FROM _master WHERE "table"='SF1' AND COALESCE(isdelisted,'N')='N'
              QUALIFY ROW_NUMBER() OVER(PARTITION BY ticker ORDER BY lastupdated DESC,permaticker DESC)=1
            ), eligible AS (
              SELECT ranked.ticker FROM ranked JOIN master USING(ticker)
              WHERE quarter_rank=1 ORDER BY reportperiod DESC,ranked.ticker LIMIT ?
            ), prices AS (
              SELECT stocks.ticker,
                arg_max(close,date) current_price,
                arg_max(close,date) FILTER (WHERE date<=?) prior_price
              FROM stocks JOIN eligible USING(ticker)
              WHERE date BETWEEN ? AND ? AND close IS NOT NULL AND close>0
              GROUP BY stocks.ticker
            )
            SELECT ranked.*,master.name,master.exchange,master.category,master.sector,master.industry,
              master.sicsector,master.sicindustry,master.currency,master.location,master.permaticker,
              master.lastquarter,master.lastpricedate,master.secfilings,master.companysite,
              prices.current_price,prices.prior_price
            FROM ranked JOIN eligible USING(ticker) LEFT JOIN master USING(ticker)
              LEFT JOIN prices USING(ticker)
            WHERE quarter_rank<=8 ORDER BY ticker,quarter_rank''',
            [as_of, as_of, limit, prior_date, price_start, cutoff])
        grouped = {}
        for row in rows:
            grouped.setdefault(row['ticker'], []).append(row)
        companies = []
        for ticker, points in grouped.items():
            latest = points[0]
            metrics = self._quarter_metrics(points)
            companies.append({
                'ticker': ticker, 'name': latest.get('name') or ticker,
                'exchange': latest.get('exchange'), 'category': latest.get('category'),
                'sector': latest.get('sector'), 'industry': latest.get('industry'),
                'sicsector': latest.get('sicsector'), 'sicindustry': latest.get('sicindustry'),
                'currency': latest.get('currency'), 'location': latest.get('location'),
                'security_id': f"sharadar:security:{latest['permaticker']}" if latest.get('permaticker') is not None else None,
                'period_end': latest['reportperiod'], 'available_at': latest['date'],
                'fiscal_period': latest.get('fiscalperiod'), 'metrics': metrics,
                'market': {'currentPrice': latest.get('current_price'),
                           'priorYearPrice': latest.get('prior_price'),
                           'priceReturn': (latest['current_price'] / latest['prior_price'] - 1)
                           if self._finite_number(latest.get('current_price')) is not None and
                              self._finite_number(latest.get('prior_price')) is not None and latest['prior_price'] > 0 else None,
                           'priceBasis': 'Sharadar split-adjusted close',
                           'comparisonDate': prior_date.isoformat()},
                'source': {'dataset': 'SF1', 'dimension': 'ARQ',
                           'period_end': latest['reportperiod'], 'available_at': latest['date'],
                           'pit_basis': 'as_reported_latest_visible_revision',
                           'catalog_generation': self.generation,
                           'provenance': self._lineage('fundamentals', latest)},
            })
        return {'version': 'fact-fundamental-universe-v1', 'as_of': str(as_of),
                'catalog_generation': self.generation, 'companies': companies}

    def _all_fundamental_companies_at(self, as_of):
        cache = getattr(self, '_company_index_cache', None)
        if cache is None:
            cache = {}
            self._company_index_cache = cache
        key = (self.generation, str(as_of))
        if key in cache:
            return cache[key]
        index_path = self._fundamental_research_index_path()
        if index_path:
            if not getattr(self, '_arq_index_ready', False):
                self.db.execute(
                    f"CREATE TEMP TABLE IF NOT EXISTS _arq_index AS "
                    f"SELECT ticker, reportperiod, date, lastupdated FROM read_parquet({_literal(index_path)}) "
                    "WHERE dimension='ARQ'"
                )
                self._arq_index_ready = True
            rows = self._rows('''WITH latest AS (
                  SELECT ticker,
                    max_by(reportperiod, (reportperiod, date, lastupdated)) AS reportperiod,
                    max_by(date, (reportperiod, date, lastupdated)) AS date
                  FROM _arq_index
                  WHERE date<=? AND reportperiod<=?
                  GROUP BY ticker
                ), master AS (
                  SELECT ticker,name,permaticker
                  FROM _master WHERE "table" IN ('SF1','stocks')
                  QUALIFY ROW_NUMBER() OVER(PARTITION BY ticker ORDER BY
                    CASE WHEN "table"='SF1' THEN 0 ELSE 1 END,lastupdated DESC,permaticker DESC)=1
                )
                SELECT latest.ticker,master.name,latest.reportperiod,latest.date,master.permaticker
                FROM latest JOIN master USING(ticker)
                ORDER BY latest.ticker''',
                [as_of, as_of])
        else:
            rows = self._rows('''WITH latest AS (
                  SELECT f.ticker,f.reportperiod,f.date,ROW_NUMBER() OVER(
                    PARTITION BY f.ticker ORDER BY f.reportperiod DESC,f.date DESC,f.lastupdated DESC
                  ) rank
                  FROM fundamentals f
                  WHERE f.dimension='ARQ' AND f.date<=? AND f.reportperiod<=f.date AND f.reportperiod<=?
                ), master AS (
                  SELECT ticker,name,permaticker
                  FROM _master WHERE "table" IN ('SF1','stocks')
                  QUALIFY ROW_NUMBER() OVER(PARTITION BY ticker ORDER BY
                    CASE WHEN "table"='SF1' THEN 0 ELSE 1 END,lastupdated DESC,permaticker DESC)=1
                )
                SELECT latest.ticker,master.name,latest.reportperiod,latest.date,master.permaticker
                FROM latest JOIN master USING(ticker) WHERE latest.rank=1
                ORDER BY latest.ticker''',
                [as_of, as_of])
        items = []
        for row in rows:
            ticker = row['ticker']
            name = row.get('name') or ticker
            entry = {
                'ticker': ticker,
                'name': name,
                'period_end': row['reportperiod'],
                'available_at': row['date'],
                'security_id': f"sharadar:security:{row['permaticker']}"
                if row.get('permaticker') is not None else None,
            }
            items.append((ticker.lower(), name.lower(), entry))
        if len(cache) >= 4:
            cache.pop(next(iter(cache)))
        cache[key] = items
        return items

    def get_fundamental_company_index(self, as_of, *, search='', limit=120):
        """Compact Fact OS company search pool; no prices, metrics or model dependency."""
        self._require('fundamentals')
        self._master()
        limit = int(limit)
        if limit < 1 or limit > 25000:
            raise ValueError('fundamental company index limit must be between 1 and 25000')
        search = str(search or '').strip().lower()
        if len(search) > 80:
            raise ValueError('fundamental company search too long')
        all_items = self._all_fundamental_companies_at(as_of)
        if not search:
            matched = [entry for _, _, entry in all_items[:limit]]
        else:
            words = [w for w in search.split() if w]
            ranked = []
            for t_low, n_low, entry in all_items:
                hay = f'{t_low} {n_low}'
                if all(w in hay for w in words):
                    rank = 0 if t_low == search else (1 if t_low.startswith(search) else (2 if n_low.startswith(search) else 3))
                    ranked.append((rank, entry['ticker'], entry))
            ranked.sort(key=lambda item: (item[0], item[1]))
            matched = [item[2] for item in ranked[:limit]]
        return {
            'version': 'fact-fundamental-company-index-v1',
            'as_of': str(as_of),
            'catalog_generation': self.generation,
            'companies': matched,
        }

    def _fundamental_research_index_path(self):
        """Build or reuse a ticker-sorted ARQ/ARY Parquet cache for fast per-company statements."""
        if self._fund_research_index is not False:
            return self._fund_research_index
        files = self._partition_files.get('fundamentals') or []
        if not self.generation or len(files) < 10:
            self._fund_research_index = None
            return None
        root_tag = hashlib.sha256(str(self.root).encode()).hexdigest()[:8]
        target = self._lease_dir / f'fund-ar-research-v2-{root_tag}-{self.generation[:24]}.parquet'
        try:
            if target.is_file() and target.stat().st_size > 0:
                self._fund_research_index = str(target)
                return self._fund_research_index
            for old in self._lease_dir.glob(f'fund-ar-research-*{root_tag}-*.parquet'):
                if old != target:
                    old.unlink(missing_ok=True)
            avail = {c[0] for c in self._contracts['fundamentals'].columns} | {
                '_ingestion_run', '_observed_at', '_quality_issues',
            }
            cols = [
                c for c in dict.fromkeys([
                    *self._COMPANY_STATEMENT_FIELDS,
                    *self._contracts['fundamentals'].keys,
                    '_ingestion_run', '_observed_at', '_quality_issues',
                ])
                if c in avail
            ]
            col_sql = ', '.join(ident(c) for c in cols)
            tmp = self._lease_dir / f'.fund-ar-research-v2-{root_tag}-{self.generation[:24]}-{os.getpid()}.tmp.parquet'
            try:
                self.db.execute(
                    f"COPY (SELECT {col_sql} FROM read_parquet(?, union_by_name=true) "
                    "WHERE dimension IN ('ARQ','ARY') AND reportperiod<=date "
                    f"ORDER BY ticker, dimension, reportperiod, date) TO {_literal(str(tmp))} "
                    "(FORMAT PARQUET, ROW_GROUP_SIZE 2048, COMPRESSION ZSTD)",
                    [files],
                )
                os.replace(tmp, target)
                self._fund_research_index = str(target)
                return self._fund_research_index
            finally:
                tmp.unlink(missing_ok=True)
        except Exception:
            self._fund_research_index = None
            return None

    def get_fundamental_research(self, ticker, as_of, *, quarters=16, years=8):
        """Bounded source facts for one company; restated dimensions are never mixed into PIT."""
        quarters, years = int(quarters), int(years)
        if not 4 <= quarters <= 40 or not 1 <= years <= 20:
            raise ValueError('invalid fundamental research history bound')
        identity = self.resolve_security(ticker)
        self._master()
        self._require('fundamentals')
        index_path = self._fundamental_research_index_path()
        if index_path:
            marks = ','.join('?' for _ in identity['aliases'])
            raw_rows = self._rows(
                f'SELECT * FROM read_parquet({_literal(index_path)}) '
                f'WHERE ticker IN ({marks}) AND date<=? AND reportperiod<=? '
                'ORDER BY dimension,reportperiod,date',
                [*identity['aliases'], as_of, as_of],
            )
            rows = self._dedupe_security_rows('fundamentals', raw_rows)
        else:
            rows = self._security_rows('fundamentals', identity,
                "dimension IN ('ARQ','ARY') AND date<=? AND reportperiod<=date AND reportperiod<=?",
                [as_of, as_of], 'dimension,reportperiod,date')
        latest = {}
        for row in rows:
            latest[(row['dimension'], row['reportperiod'])] = row
        quarterly = sorted((row for (dimension, _), row in latest.items() if dimension == 'ARQ'),
                           key=lambda row: (row['reportperiod'], row['date']), reverse=True)[:quarters]
        annual = sorted((row for (dimension, _), row in latest.items() if dimension == 'ARY'),
                        key=lambda row: (row['reportperiod'], row['date']), reverse=True)[:years]
        masters = self._rows(
            "SELECT * FROM _master WHERE permaticker=? ORDER BY CASE WHEN \"table\"='SF1' THEN 0 ELSE 1 END, lastupdated DESC",
            [identity['permaticker']],
        )
        master = masters[0] if masters else {}
        metrics = self._quarter_metrics(quarterly)
        trend = []
        for index, row in enumerate(quarterly):
            window = self._quarter_metrics(quarterly[index:])
            if window['ttmRevenue'] is not None:
                trend.append({'periodEnd': row['reportperiod'], 'availableAt': row['date'],
                    'fiscalPeriod': row.get('fiscalperiod'), 'quarterlyRevenue': row.get('revenue'),
                    **{key: window[key] for key in ('revenueGrowth','ttmRevenue','operatingMargin','fcfMargin','cfoMargin')},
                    'source': self._lineage('fundamentals', row)})
        return {
            'version': 'fact-fundamental-research-v1', 'as_of': str(as_of),
            'ticker': identity['ticker'], 'identity': identity,
            'company': {key: master.get(key) for key in ('name','exchange','category','sector','industry','sicsector','sicindustry','currency','location','companysite','secfilings')},
            'quarterly': [self._research_point(row, self._lineage('fundamentals', row)) for row in quarterly],
            'annual': [self._research_point(row, self._lineage('fundamentals', row)) for row in annual],
            'metrics': metrics, 'trend': list(reversed(trend)),
            'method_version': 'fact-os-business-change-2026-09-23-comparable-quarters',
            'reported_basis': 'ARQ/ARY latest revision visible by the requested as-of date',
            'restated_basis': 'withheld_in_historical_pit; MRQ/MRY are not mixed with as-reported facts',
            'catalog_generation': self.generation,
        }

    def get_fundamentals(self, ticker, dimension='ART', *, as_of=None):
        if dimension not in DIMENSIONS:
            raise ValueError('invalid dimension')
        if as_of is not None and not dimension.startswith('AR'):
            raise PITUnavailable('MR dimensions contain restatements; historical as-of requires AR')
        identity = self.resolve_security(ticker)
        condition, params = 'dimension=?', [dimension]
        if dimension.startswith('AR'):
            condition += ' AND reportperiod<=date'
        if as_of is not None:
            condition += ' AND date<=? AND reportperiod<=?'
            params += [as_of, as_of]
        rows = self._security_rows('fundamentals', identity, condition, params, 'date,reportperiod')
        return [{**row, 'security_id': identity['security_id'], 'company_id': identity['company_id'],
                 'period_end': row['reportperiod'], 'datekey': row['date'],
                 'available_at': row['date'] if dimension.startswith('AR') else None,
                 'pit_basis': 'as_reported_filing_date_day_precision' if dimension.startswith('AR') else 'restated_non_pit',
                 'provenance': self._lineage('fundamentals', row)} for row in rows]

    def get_dividends(self, ticker, start, end):
        identity = self.resolve_security(ticker)
        s_date, e_date = _date(start), _date(end)
        rows = self._security_rows(
            'actions', identity, "action='dividend' AND date BETWEEN ? AND ?", [start, end],
            min_bucket=s_date.year, max_bucket=e_date.year,
        )
        # Official descriptions/actiontypes/dividend: USD/share, adjusted for
        # stock splits and stock dividends. Date is EX date, not payment date.
        return [{'date': row['date'], 'ex_date': row['date'], 'payment_date': None,
                 'value': row['value'], 'unit': 'USD/share', 'currency': 'USD',
                 'basis': 'split_and_stock_dividend_adjusted_per_share',
                 'security_id': identity['security_id'], 'company_id': identity['company_id'],
                 'cash_accounting_ready': False, 'available_at': None,
                 'provenance': self._lineage('actions', row)} for row in rows]

    def _holdings_pit(self, as_of):
        if as_of is not None:
            raise PITUnavailable('SF3 has no filing availability timestamp; quarter date is not knowledge date')

    def _holding_ticker(self, ticker):
        try:
            return self.resolve_security(ticker)['ticker']
        except MissingData:
            if str(ticker).startswith('sharadar:security:'):
                raise
            # SF3 covers securities outside the price/fundamentals master too.
            # Retain their explicit vendor ticker without inventing an identity.
            return str(ticker).upper()

    def _holding(self, row):
        try:
            identity = self.resolve_security(row['ticker'])
        except MissingData:
            identity = {'security_id': None, 'company_id': None}
        return {'quarter': row['date'], 'ticker': row['ticker'],
                'security_id': identity['security_id'], 'company_id': identity['company_id'],
                'security_identity_status': 'verified' if identity['security_id'] else 'unresolved',
                'institutional_investor_id': 'sharadar:investor:' + row['investorid'],
                'investor_id': row['investorid'], 'security_type': row['securitytype'],
                'units': row['units'] * 1000 if row['units'] is not None else None,
                'value_usd': row['value'] * 1000000 if row['value'] is not None else None,
                'available_at': None, 'pit_supported': False, 'provenance': self._lineage('holdings', row)}

    def _type_filter(self, security_type):
        if security_type == 'CALL':
            security_type = 'CLL'  # Legacy caller alias; the returned fact stays CLL.
        if security_type is not None and security_type not in SECURITY_TYPES:
            raise ValueError('unsupported Sharadar security_type; use null for all types')
        return (' AND securitytype=?', [security_type]) if security_type else ('', [])

    def get_institutional_holdings(self, ticker, quarter, security_type='SHR', *, as_of=None):
        self._require('holdings')
        self._holdings_pit(as_of)
        _previous_quarter(quarter)
        ticker = self._holding_ticker(ticker)
        clause, params = self._type_filter(security_type)
        rows = self._rows('SELECT * FROM holdings WHERE ticker=? AND date=?' + clause + ' ORDER BY value DESC,investorid,securitytype', [ticker, quarter, *params])
        return [self._holding(row) for row in rows]

    def get_institutional_ownership_history(self, ticker, *, as_of=None):
        self._require('holdings_ticker')
        self._holdings_pit(as_of)
        ticker = self._holding_ticker(ticker)
        rows = self._rows('SELECT * FROM holdings_ticker WHERE ticker=? ORDER BY date', [ticker])
        result, previous = [], None
        fields = ('institutional_holder_count', 'institutional_share_units', 'institutional_share_value_usd', 'total_institutional_value_usd', 'percent_of_total')
        for row in rows:
            current = {'ticker': ticker, 'quarter': row['date'], 'institutional_holder_count': row['shrholders'],
                'institutional_share_units': None if row['shrunits'] is None else row['shrunits'] * 1000,
                'institutional_share_value_usd': None if row['shrvalue'] is None else row['shrvalue'] * 1000000,
                'total_institutional_value_usd': None if row['totalvalue'] is None else row['totalvalue'] * 1000000,
                'percent_of_total': row['percentoftotal'],
                'percent_of_total_unit': 'percent',
                'percent_basis': 'share of aggregate institutional portfolio value, not issuer ownership',
                'available_at': None, 'pit_supported': False, 'provenance': self._lineage('holdings_ticker', row)}
            prior = previous if previous and previous['quarter'] == _previous_quarter(row['date']) else None
            for field in fields:
                current['previous_' + field] = prior[field] if prior else None
                current['qoq_' + field] = current[field] - prior[field] if prior and current[field] is not None and prior[field] is not None else None
            result.append(current)
            previous = current
        return result

    def _complete_quarters(self, quarter):
        self._require('holdings')
        q, previous = _date(quarter), _previous_quarter(quarter)
        state = self._states.get('holdings', {})
        if (not state.get('backfill_complete') or not state.get('min_date') or not state.get('max_date') or
                _date(state['min_date']) > previous or _date(state['max_date']) < q):
            raise MissingData('complete current and prior SF3 quarter coverage required')
        if self.db.execute('SELECT count(DISTINCT date) FROM holdings WHERE date IN (?,?)', [previous, q]).fetchone()[0] != 2:
            raise MissingData('current or preceding SF3 quarter is absent')
        return q, previous

    def _changes(self, old, new, q, previous):
        result = []
        for key in sorted(old.keys() | new.keys()):
            before, after = old.get(key), new.get(key)
            pu, cu = before['units'] if before else 0, after['units'] if after else 0
            if pu is None or cu is None:
                raise MissingData('missing units cannot classify a holder change')
            change = 'NEW' if before is None else 'EXITED' if after is None else 'INCREASED' if cu > pu else 'DECREASED' if cu < pu else 'UNCHANGED'
            sample = after or before
            result.append({'investor_id': sample['investor_id'],
                'institutional_investor_id': sample['institutional_investor_id'], 'ticker': sample['ticker'],
                'security_id': sample['security_id'], 'company_id': sample['company_id'],
                'quarter': q, 'previous_quarter': previous, 'security_type': sample['security_type'], 'change': change,
                'previous_units': pu, 'current_units': cu, 'unit_change': cu - pu,
                'percentage_change': (cu / pu - 1) * 100 if pu else None,
                'previous_value_usd': before['value_usd'] if before else 0,
                'current_value_usd': after['value_usd'] if after else 0,
                'available_at': None, 'pit_supported': False,
                'change_basis': 'reported_units_not_split_adjusted_trading_intent',
                'provenance': [row['provenance'] for row in (before, after) if row]})
        return result

    def get_holder_changes(self, ticker, quarter, security_type='SHR', *, as_of=None):
        self._holdings_pit(as_of)
        q, previous = self._complete_quarters(quarter)
        old = {(row['investor_id'], row['security_type']): row for row in self.get_institutional_holdings(ticker, previous, security_type)}
        new = {(row['investor_id'], row['security_type']): row for row in self.get_institutional_holdings(ticker, q, security_type)}
        self._require('holdings_investor')
        ids = sorted({key[0] for key in old.keys() | new.keys()})
        names = {}
        if ids:
            rows = self._rows('SELECT investorid,investorname FROM holdings_investor WHERE date<=? AND investorid IN (' + ','.join('?' for _ in ids) + ') QUALIFY row_number() OVER (PARTITION BY investorid ORDER BY date DESC)=1', [q, *ids])
            names = {row['investorid']: row['investorname'] for row in rows}
        return [{**row, 'investor_name': names.get(row['investor_id'])} for row in self._changes(old, new, q, previous)]

    def get_investor_portfolio(self, investor_id, quarter, security_type='SHR', *, as_of=None):
        self._require('holdings')
        self._holdings_pit(as_of)
        _previous_quarter(quarter)
        investor_id = str(investor_id).removeprefix('sharadar:investor:')
        clause, params = self._type_filter(security_type)
        rows = self._rows('SELECT * FROM holdings WHERE investorid=? AND date=?' + clause + ' ORDER BY value DESC,ticker,securitytype', [investor_id, quarter, *params])
        total = sum(row['value'] for row in rows) if rows and all(row['value'] is not None for row in rows) else None
        return [{**self._holding(row), 'rank': index + 1,
                 'portfolio_weight': row['value'] / total if total else None,
                 'weight_basis': f'reported_{security_type or "all_security_types"}_value_not_entire_fund_nav'} for index, row in enumerate(rows)]

    def get_investor_changes(self, investor_id, quarter, security_type='SHR', *, as_of=None):
        self._holdings_pit(as_of)
        q, previous = self._complete_quarters(quarter)
        old = {(row['ticker'], row['security_type']): row for row in self.get_investor_portfolio(investor_id, previous, security_type)}
        new = {(row['ticker'], row['security_type']): row for row in self.get_investor_portfolio(investor_id, q, security_type)}
        return self._changes(old, new, q, previous)

    def get_investors(self):
        self._master()
        if self._investors is None:
            rows = self._rows('SELECT * FROM _master WHERE "table" IN (?,?) ORDER BY ticker', INVESTOR_TABLES)
            grouped = {}
            for row in rows:
                grouped.setdefault(row['ticker'], []).append(row)
            self._investors = []
            for investor_id, group in grouped.items():
                ciks = {cik for row in group if (cik := _cik(row.get('secfilings')))}
                if len(ciks) > 1:
                    raise MissingData(f'{investor_id}: conflicting institutional filer CIK metadata')
                latest = max(group, key=lambda row: (str(row.get('lastquarter') or ''), str(row.get('lastupdated') or '')))
                self._investors.append({'investor_id': investor_id,
                    'institutional_investor_id': 'sharadar:investor:' + investor_id,
                    'name': latest.get('name'), 'investor_name': latest.get('name'),
                    'cik': next(iter(ciks)) if ciks else None, 'permaticker': latest['permaticker'],
                    'first_quarter': latest.get('firstquarter'), 'last_quarter': latest.get('lastquarter'),
                    'provenance': [self._lineage('tickers', row) for row in group]})
        return self._investors

    def resolve_investor(self, investor_id=None, *, cik=None, name=None):
        if sum(value is not None for value in (investor_id, cik, name)) != 1:
            raise ValueError('supply exactly one investor_id, exact CIK, or exact official name')
        key = str(investor_id).removeprefix('sharadar:investor:') if investor_id is not None else None
        normalized_cik = str(int(str(cik))) if cik is not None and str(cik).isdigit() else None
        rows = [row for row in self.get_investors() if
                (key is not None and row['investor_id'] == key) or
                (normalized_cik is not None and row['cik'] == normalized_cik) or
                (name is not None and row['name'] == name)]
        if len(rows) != 1:
            raise MissingData('institutional investor mapping is missing or ambiguous; no fuzzy matching permitted')
        return rows[0]

    def get_investor_history(self, investor_id, *, as_of=None):
        self._holdings_pit(as_of)
        self._require('holdings_investor')
        investor_id = str(investor_id).removeprefix('sharadar:investor:')
        rows = self._rows('SELECT * FROM holdings_investor WHERE investorid=? ORDER BY date', [investor_id])
        return [{**row, 'quarter': row['date'], 'investor_id': investor_id,
                 'institutional_investor_id': 'sharadar:investor:' + investor_id,
                 'available_at': None, 'pit_supported': False,
                 'value_usd': row['totalvalue'] * 1000000 if row.get('totalvalue') is not None else None,
                 'share_value_usd': row['shrvalue'] * 1000000 if row.get('shrvalue') is not None else None,
                 'reported_positions': sum(row[field] for field in ('shrholdings','cllholdings','putholdings','wntholdings','dbtholdings','prfholdings','fndholdings','undholdings'))
                    if all(row.get(field) is not None for field in ('shrholdings','cllholdings','putholdings','wntholdings','dbtholdings','prfholdings','fndholdings','undholdings')) else None,
                 'provenance': self._lineage('holdings_investor', row)} for row in rows]

    def get_metric_history(self, ticker, metric_id, *, as_of=None, dimension='ART'):
        from .registry import METRICS
        if metric_id not in METRICS:
            raise ValueError('unknown canonical metric')
        metric = METRICS[metric_id]
        table = metric['table']
        if table == 'fundamentals':
            rows = self.get_fundamentals(ticker, dimension, as_of=as_of)
        elif table == 'daily':
            identity = self.resolve_security(ticker)
            rows = self._security_rows('daily', identity, 'date<=?' if as_of else '', [as_of] if as_of else [])
        elif table == 'holdings_ticker':
            self._holdings_pit(as_of)
            self._require(table)
            rows = self._rows('SELECT * FROM holdings_ticker WHERE ticker=? ORDER BY date', [self._holding_ticker(ticker)])
        else:
            raise ValueError('unsupported metric source')
        try:
            identity = self.resolve_security(ticker)
        except MissingData:
            identity = {'security_id': None, 'company_id': None}
        result = []
        for row in rows:
            if metric['field'] not in row:
                raise MissingData(f'{metric_id}: source field is absent from the local contract')
            value = row[metric['field']]
            result.append({'metric_id': metric_id, 'ticker': ticker,
                'security_id': identity['security_id'], 'company_id': identity['company_id'],
                'value': value * metric['scale'] if value is not None else None,
                'unit': metric['unit'], 'currency': 'USD' if metric['unit'] == 'USD' else None,
                'date': row['date'], 'period_end': row.get('reportperiod', row['date']),
                'available_at': None if table == 'holdings_ticker' else row.get('available_at', row['date']),
                'dimension': row.get('dimension'), 'pit_supported': table != 'holdings_ticker' and not str(row.get('dimension', '')).startswith('MR'),
                'provenance': row.get('provenance') or self._lineage(table, row)})
            if metric['unit'] == 'reporting_currency':
                # SF1 facts have native amounts but no row-level currency code.
                # Today's TICKERS currency is not historical currency evidence.
                result[-1].update({'currency_basis': 'historical_reporting_currency_unavailable',
                    'currency_pit_supported': False, 'currency_provenance': []})
        return result

    def _current_reporting_currency(self, ticker):
        identity = self.resolve_security(ticker)
        # TICKERS.currency is table-specific: SEP/SFP describe the quote currency,
        # whereas only SF1 identifies the company's reporting currency. Match
        # the exact security ID, never a similar name, related ticker or issuer.
        rows = self._rows('SELECT * FROM _master WHERE "table"=\'SF1\' AND permaticker=?',
                          [identity['permaticker']])
        currencies = {str(row.get('currency') or '').strip().upper() for row in rows}
        valid = bool(rows) and all(re.fullmatch(r'[A-Z]{3}', value) for value in currencies)
        currency = next(iter(currencies)) if valid and len(currencies) == 1 else None
        basis = ('current_sf1_master_not_historical' if currency is not None else
                 'current_sf1_master_currency_ambiguous' if valid else
                 'current_sf1_master_currency_unavailable')
        return {'currency': currency, 'currency_basis': basis, 'currency_pit_supported': False,
                'currency_provenance': [self._lineage('tickers', row) for row in rows]}

    def get_metric(self, ticker, metric_id, **kwargs):
        rows = self.get_metric_history(ticker, metric_id, **kwargs)
        # A late amendment of an old period cannot displace newer fiscal data.
        latest = max(rows, key=lambda row: (row['period_end'], row['date'])) if rows else None
        if latest and latest['unit'] == 'reporting_currency' and kwargs.get('as_of') is None:
            latest.update(self._current_reporting_currency(ticker))
        return latest
