"""Check that a resumed fixture reuses calculation tasks without hiding failures."""
import argparse
from collections import Counter
import csv
from pathlib import Path


EXPECTED_STAGES = {
    'PGSC_CALC_FORMAT',
    'PGSC_CALC_LOAD',
    'PGSC_CALC_CHECK_SAMPLES',
    'PGSC_CALC_MATCH',
    'PGSC_CALC_MATCH_COMBINE',
    'PGSC_CALC_SCORE',
    'PGSC_CALC_SCORE_COMBINE',
    'PGSC_CALC_CACHE_PACK',
    'PGSC_CALC_REPORT',
}


def stage(row):
    return row['name'].split(' (', 1)[0].rsplit(':', 1)[-1]


def read_trace(path):
    with Path(path).open() as handle:
        reader = csv.DictReader(handle, delimiter='\t')
        if not {'name', 'status', 'exit'}.issubset(reader.fieldnames or []):
            raise ValueError(f'{path}: trace must contain name, status and exit columns')
        rows = list(reader)
    if not rows:
        raise ValueError(f'{path}: trace contains no tasks')
    for row in rows:
        if not row['name'] or row['status'] not in {'CACHED', 'COMPLETED'} or row['exit'] != '0':
            raise ValueError(f'{path}: unsuccessful task: {row}')
    missing = EXPECTED_STAGES - {stage(row) for row in rows}
    if missing:
        raise ValueError(f'{path}: missing expected stages: {", ".join(sorted(missing))}')
    return rows


def check_resume(baseline_path, resume_path):
    if Path(baseline_path).resolve() == Path(resume_path).resolve():
        raise ValueError('Resume validation requires a fresh trace, separate from the baseline')
    baseline = read_trace(baseline_path)
    resumed = read_trace(resume_path)
    if Counter(row['name'] for row in baseline) != Counter(row['name'] for row in resumed):
        raise ValueError('Resumed trace does not contain the same tasks as the baseline')
    reports = [row for row in resumed if stage(row) == 'PGSC_CALC_REPORT']
    if len(reports) != 1:
        raise ValueError('Expected exactly one report task in the resumed trace')
    calculations = [row for row in resumed if stage(row) != 'PGSC_CALC_REPORT']
    repeated = [row['name'] for row in calculations if row['status'] != 'CACHED']
    if repeated:
        raise ValueError(f'Non-report tasks ran again instead of using the cache: {repeated}')
    report_result = 'reused' if reports[0]['status'] == 'CACHED' else 'regenerated successfully'
    return f'PASS: reused all {len(calculations)} non-report tasks; report {report_result}.'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline_trace', type=Path)
    parser.add_argument('resume_trace', type=Path)
    args = parser.parse_args()
    try:
        print(check_resume(args.baseline_trace, args.resume_trace))
    except (OSError, ValueError) as error:
        parser.exit(1, f'Resume validation failed: {error}\n')


if __name__ == '__main__':
    main()
