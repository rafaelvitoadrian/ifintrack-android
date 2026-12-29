import importlib.util
import pathlib
import unittest

spec = importlib.util.spec_from_file_location('release', pathlib.Path(__file__).parents[1] / 'android_release.py')
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)


class ReleaseConfigTest(unittest.TestCase):
    def test_origin_rejects_credentials_paths_and_http(self):
        for value in ['http://example.org', 'https://user:secret@example.org',
                      'https://example.org/v1', 'https://example.org/?key=secret',
                      'https://example.org/#fragment', '']:
            with self.assertRaises(ValueError): release.origin(value)
        self.assertEqual(release.origin('https://example.org/'), 'https://example.org')

    def test_properties_escape_secret_without_changing_value(self):
        self.assertEqual(release.property_value(' x:y=\\z\n'), '\\ x\\:y\\=\\\\z\\n')
        self.assertEqual(release.property_value('é'), '\\u00e9')

    def test_github_version_code_uses_workflow_run_number(self):
        github = {'GITHUB_ACTIONS': 'true', 'GITHUB_RUN_NUMBER': '42',
                  'CI_PIPELINE_IID': '17', 'ANDROID_VERSION_CODE_BASE': ''}
        self.assertEqual(release.version_code(github), 5042)
        self.assertEqual(release.version_code(dict(github, ANDROID_VERSION_CODE_BASE='9000')), 9042)

    def test_shared_version_code_for_universal_apk_and_bundle(self):
        self.assertEqual(release.version_code({'CI_PIPELINE_IID': '42'}), 5042)
        with self.assertRaises(ValueError): release.version_code({'CI_PIPELINE_IID': '-5000'})


if __name__ == '__main__': unittest.main()
