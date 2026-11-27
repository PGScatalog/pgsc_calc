"""Installer guards must fail before changing a prepared production environment."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
SETUP = REPO / 'scripts/setup-conda.sh'


class CondaSetupTests(unittest.TestCase):
    def test_existing_prefix_is_never_replaced(self):
        with tempfile.TemporaryDirectory() as temporary:
            prefix = Path(temporary) / 'runtime'
            prefix.mkdir()
            marker = prefix / 'keep.txt'
            marker.write_text('production runtime')
            result = subprocess.run(['bash', str(SETUP), str(prefix)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 2)
            self.assertIn('Refusing to replace', result.stderr)
            self.assertEqual(marker.read_text(), 'production runtime')

    def test_relative_prefix_is_rejected(self):
        result = subprocess.run(['bash', str(SETUP), 'relative/runtime'], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn('absolute path', result.stderr)

    def test_solver_failure_stops_setup_and_restricts_channels(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            binaries = root / 'bin'
            binaries.mkdir()
            uname = binaries / 'uname'
            uname.write_text('#!/bin/sh\necho Linux\n')
            uname.chmod(0o755)
            conda = binaries / 'conda'
            conda.write_text('#!/bin/sh\nprintf "%s\\n" "$CONDA_CHANNEL_PRIORITY" "$CONDA_CHANNELS" "$*" >> "$SETUP_TEST_LOG"\nexit 43\n')
            conda.chmod(0o755)
            log = root / 'calls.log'
            environment = dict(os.environ, PATH=f'{binaries}:{os.environ["PATH"]}', SETUP_TEST_LOG=str(log))
            result = subprocess.run(['bash', str(SETUP), str(root / 'runtime')], env=environment, capture_output=True, text=True)
            self.assertEqual(result.returncode, 43)
            calls = log.read_text().splitlines()
            self.assertEqual(calls[:2], ['strict', 'conda-forge,bioconda'])
            self.assertTrue(calls[2].startswith('env create --prefix '))
            self.assertEqual(len(calls), 3)
            self.assertNotIn('Runtime ready', result.stdout)

    def test_environment_excludes_default_channels(self):
        source = (REPO / 'environments/alpha2.yml').read_text()
        channel_lines = source.split('channels:\n', 1)[1].split('dependencies:\n', 1)[0]
        channels = [line.removeprefix('  - ').strip() for line in channel_lines.splitlines() if line.strip()]
        self.assertEqual(channels, ['conda-forge', 'bioconda', 'nodefaults'])


if __name__ == '__main__':
    unittest.main()
