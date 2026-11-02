import pathlib
import subprocess
import tempfile
import unittest
import sys


class RepositorySafetyTest(unittest.TestCase):
    def test_tracked_private_files_are_rejected(self):
        script = pathlib.Path(__file__).parents[1] / 'check_repository.py'
        with tempfile.TemporaryDirectory(prefix='ifintract-ci-check-') as directory:
            root = pathlib.Path(directory)
            subprocess.run(['git', 'init', '--quiet', directory], check=True)
            (root / 'README.md').write_text('Source only')
            subprocess.run(['git', '-C', directory, 'add', 'README.md'], check=True)
            result = subprocess.run([sys.executable, str(script)], cwd=root, capture_output=True)
            self.assertEqual(result.returncode, 0)
            private = root / 'ai_gateway/.secrets'
            private.mkdir(parents=True)
            (private / 'ai.env').write_text('SYNTHETIC=fixture')
            subprocess.run(['git', '-C', directory, 'add', '-f', 'ai_gateway/.secrets/ai.env'], check=True)
            result = subprocess.run([sys.executable, str(script)], cwd=root, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(b'ai_gateway/.secrets/ai.env', result.stderr)


if __name__ == '__main__': unittest.main()
