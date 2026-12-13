import pathlib
import subprocess
import tempfile
import unittest
import sys


class RepositorySafetyTest(unittest.TestCase):
    def test_tracked_private_and_generated_files_are_rejected(self):
        script = pathlib.Path(__file__).parents[1] / 'check_repository.py'
        with tempfile.TemporaryDirectory(prefix='ifintract-ci-check-') as directory:
            root = pathlib.Path(directory)
            subprocess.run(['git', 'init', '--quiet', directory], check=True)
            (root / 'README.md').write_text('Source only')
            subprocess.run(['git', '-C', directory, 'add', 'README.md'], check=True)
            result = subprocess.run([sys.executable, str(script)], cwd=root, capture_output=True)
            self.assertEqual(result.returncode, 0)
            for path in ['ai_gateway/.secrets/ai.env',
                         'flutter_app/android/app/.cxx/Debug/CMakeCache.txt',
                         'flutter_app/android/app/.externalNativeBuild/cache.json',
                         'ai_gateway/.dev.vars', 'ai_gateway/.wrangler/state/db',
                         'ai_gateway/.worker-build/worker.js']:
                with self.subTest(path=path):
                    artifact = root / path
                    artifact.parent.mkdir(parents=True, exist_ok=True)
                    artifact.write_text('SYNTHETIC=fixture')
                    subprocess.run(['git', '-C', directory, 'add', '-f', path], check=True)
                    result = subprocess.run([sys.executable, str(script)], cwd=root, capture_output=True)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(path.encode(), result.stderr)


if __name__ == '__main__': unittest.main()
