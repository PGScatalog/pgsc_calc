"""Resume must cache calculations; provenance may legitimately regenerate a report."""
import copy
import csv
import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('check_conda_resume', Path(__file__).with_name('check_conda_resume.py'))
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)


class CondaResumeTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.baseline_rows = [
            {'name': f'WORKFLOW:PGSC_CALC:{name}', 'status': 'COMPLETED', 'exit': '0'}
            for name in sorted(checker.EXPECTED_STAGES)
        ]
        # Check task multiplicity, not only the set of process names.
        self.baseline_rows.append({'name': 'WORKFLOW:PGSC_CALC:PGSC_CALC_SCORE (batch2)', 'status': 'COMPLETED', 'exit': '0'})
        self.baseline = self.write('baseline.txt', self.baseline_rows)
        self.resumed_rows = [dict(row, status='CACHED') for row in self.baseline_rows]

    def write(self, name, rows):
        path = self.root / name
        with path.open('w') as handle:
            writer = csv.DictWriter(handle, fieldnames=['name', 'status', 'exit'], delimiter='\t')
            writer.writeheader()
            writer.writerows(rows)
        return path

    def test_report_can_be_cached_or_regenerated(self):
        for status, expected in [('CACHED', 'report reused'), ('COMPLETED', 'report regenerated successfully')]:
            with self.subTest(status=status):
                rows = copy.deepcopy(self.resumed_rows)
                next(row for row in rows if checker.stage(row) == 'PGSC_CALC_REPORT')['status'] = status
                result = checker.check_resume(self.baseline, self.write('resume.txt', rows))
                self.assertIn('reused all 9 non-report tasks', result)
                self.assertIn(expected, result)

    def test_repeated_scoring_is_rejected(self):
        next(row for row in self.resumed_rows if checker.stage(row) == 'PGSC_CALC_SCORE')['status'] = 'COMPLETED'
        with self.assertRaisesRegex(ValueError, 'Non-report tasks ran again'):
            checker.check_resume(self.baseline, self.write('resume.txt', self.resumed_rows))

    def test_failed_report_or_nonzero_exit_is_rejected(self):
        for status, exit_code in [('FAILED', '1'), ('COMPLETED', '1'), ('CACHED', '-')]:
            with self.subTest(status=status, exit_code=exit_code):
                rows = copy.deepcopy(self.resumed_rows)
                next(row for row in rows if checker.stage(row) == 'PGSC_CALC_REPORT').update(status=status, exit=exit_code)
                with self.assertRaisesRegex(ValueError, 'unsuccessful task'):
                    checker.check_resume(self.baseline, self.write('resume.txt', rows))

    def test_empty_or_incomplete_traces_are_rejected(self):
        for rows, error in [([], 'no tasks'), (self.resumed_rows[:-1], 'same tasks'), (self.resumed_rows[1:], 'missing expected stages')]:
            with self.subTest(error=error):
                with self.assertRaisesRegex(ValueError, error):
                    checker.check_resume(self.baseline, self.write('resume.txt', rows))
        with self.assertRaisesRegex(ValueError, 'fresh trace'):
            checker.check_resume(self.baseline, self.baseline)


if __name__ == '__main__':
    unittest.main()
