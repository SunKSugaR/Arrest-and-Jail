import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import nexus_auth as auth
import nexus_release as nx


class CredentialTests(unittest.TestCase):
    def test_first_setup_retries_and_saves_only_after_success(self):
        vault = Mock()
        vault.read.return_value = None
        prompt = Mock(side_effect=['invalid fixture', 'valid-fixture'])
        def validate(value):
            vault.write.assert_not_called()
            return value == 'valid-fixture'
        self.assertEqual(auth.authenticated_key(vault, prompt=prompt, validate=validate), 'valid-fixture')
        vault.write.assert_called_once_with('valid-fixture')
        self.assertEqual(prompt.call_count, 2)

    def test_existing_key_is_validated_without_prompt_or_rewrite(self):
        vault = Mock()
        vault.read.return_value = 'fixture'
        prompt = Mock()
        with patch.object(auth, 'api_request', return_value={'user_id': 123}) as api:
            auth.authenticated_key(vault, prompt=prompt)
        api.assert_called_once_with('/v1/users/validate.json', 'fixture')
        prompt.assert_not_called()
        vault.write.assert_not_called()

    def test_expired_credential_prompts_for_correction(self):
        vault = Mock()
        vault.read.return_value = 'old'
        with patch.object(auth, 'api_request', side_effect=[auth.HTTPFailure(401), {'user_id': 1}]):
            auth.authenticated_key(vault, prompt=Mock(return_value='new'))
        vault.write.assert_called_once_with('new')

    def test_invalid_replacement_then_cancel_preserves_old(self):
        vault = Mock()
        with patch.object(auth, 'api_request', side_effect=auth.HTTPFailure(401)):
            with self.assertRaisesRegex(auth.NexusError, 'cancelled'):
                auth.authenticated_key(vault, True, prompt=Mock(side_effect=['wrong', None]))
        vault.write.assert_not_called()

    def test_network_permission_and_rate_errors_do_not_replace_key(self):
        for err in (auth.NexusError('network'), auth.HTTPFailure(403), auth.HTTPFailure(429)):
            with self.subTest(err=err):
                vault, prompt = Mock(), Mock()
                vault.read.return_value = 'fixture'
                with patch.object(auth, 'api_request', side_effect=err), self.assertRaises(auth.NexusError):
                    auth.authenticated_key(vault, prompt=prompt)
                prompt.assert_not_called()
                vault.write.assert_not_called()

    def test_redirects_disabled(self):
        self.assertIsNone(auth.NoRedirect().redirect_request(None))


class ContentTests(unittest.TestCase):
    def test_description_round_trip_uses_editor_newlines(self):
        old = '[b]Title[/b]\n<br />\n<br />[color=#ffff00]Old[/color] &gt;'
        new = old.replace('Old', 'New')
        with patch.object(nx, 'remote_mod', side_effect=[{'description': old}, {'description': new}]), \
                patch.object(nx, 'api_request') as send:
            nx.update_description(old, new, 'fixture')
        send.assert_called_once_with(nx.MOD, 'fixture', 'PATCH', {
            'description': '[b]Title[/b]\n\n[color=#ffff00]New[/color] &gt;'})

    def test_optional_patch_preserves_online_edits_and_detects_conflicts(self):
        original = (nx.ROOT / nx.BASELINE).read_bytes().decode()
        # The live baseline will change after publication. Use an independent fixture.
        self.assertIn('[color=', original)
        live = 'online intro\nold line\nfooter\n'
        delta = ('--- a/docs/nexus/description-baseline.bbcode\n+++ b/docs/nexus/description-baseline.bbcode\n'
                 '@@ -2,2 +2,2 @@\n-old line\n+new line\n footer\n')
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'change.patch'
            path.write_bytes(delta.encode())
            self.assertEqual(nx.proposed_description(live, None), live)
            updated = nx.proposed_description(live, path)
            self.assertEqual(updated, live.replace('old line', 'new line'))
            self.assertEqual(nx.proposed_description(updated, path), updated)
            with self.assertRaisesRegex(nx.NexusError, 'changed online'):
                nx.proposed_description(live.replace('old line', 'website edit'), path)

    def test_documentation_merges_only_missing_version(self):
        source = 'Intro\r\n\r\n## 0.1.0 — original\r\n\r\nWebsite-only text\r\n'
        chapter = f'## {nx.VERSION} — Current\n\nNew gameplay'
        merged = nx.merge_documentation(source, chapter)
        self.assertTrue(merged.startswith('Intro\r\n\r\n' + chapter.replace('\n', '\r\n')))
        self.assertTrue(merged.endswith(source[source.index('## '):]))
        self.assertEqual(nx.merge_documentation(merged, chapter), merged)
        with self.assertRaisesRegex(nx.NexusError, 'differs'):
            nx.merge_documentation(merged, chapter + ' revised')

    def test_bbcode_documentation_preserves_history(self):
        source = '[size=5][b]History[/b][/size]\r\n\r\n[size=4][b]0.1.0 — Original[/b][/size]\r\n\r\nOld notes\r\n'
        chapter = f'[size=4][b]{nx.VERSION} — Current[/b][/size]\n\n[list]\n[*]New gameplay[/*]\n[/list]'
        merged = nx.merge_documentation(source, chapter)
        self.assertTrue(merged.endswith(source[source.index('[size=4]'):]))
        self.assertEqual(nx.merge_documentation(merged, chapter), merged)
        with self.assertRaisesRegex(nx.NexusError, 'differs'):
            nx.merge_documentation(merged, chapter + ' revised')

    def test_plain_text_documentation_preserves_history(self):
        source = 'History\r\n\r\nVersion 0.1.0 — Original\r\n\r\nOld notes\r\n\r\nEarlier development\r\n\r\nOriginal notes\r\n'
        chapter = f'Version {nx.VERSION} — Current\n\nChanges\n• New gameplay'
        merged = nx.merge_documentation(source, chapter)
        self.assertEqual(merged, source.replace('Version 0.1.0', chapter.replace('\n', '\r\n') + '\r\n\r\nVersion 0.1.0', 1))
        self.assertEqual(nx.merge_documentation(merged, chapter), merged)
        with self.assertRaisesRegex(nx.NexusError, 'differs'):
            nx.merge_documentation(merged, chapter + ' revised')

    def test_storage_request_has_no_api_credentials(self):
        with patch.object(nx, 'transfer') as send:
            nx.signed_transfer('https://storage.example/a', 'PUT', b'data', 'application/octet-stream')
            request = send.call_args.args[0]
            self.assertEqual(dict(request.header_items()), {'Content-type': 'application/octet-stream'})
            with self.assertRaises(nx.NexusError):
                nx.signed_transfer('http://storage.example/a', 'PUT', b'', 'application/octet-stream')

    def test_multipart_changed_archive_never_finalises(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'release.zip'
            path.write_bytes(b'abc')
            release = nx.Release(path, hashlib.sha256(b'other').hexdigest(), 'short', 'chapter')
            info = {'part_presigned_urls': ['https://storage.example/part'], 'part_size_bytes': 3}
            with patch.object(nx, 'api_request', return_value={'data': info}) as api, \
                    patch.object(nx, 'signed_transfer', return_value=(b'', {'ETag': 'tag'})), \
                    self.assertRaisesRegex(nx.NexusError, 'changed'):
                nx.upload(release, 'fixture')
            self.assertEqual(api.call_count, 1)


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.object(nx, 'STATE', self.root))
        self.release = nx.Release(self.root / 'file.zip', 'sha', 'short notes', 'long notes')
        self.primary = 'old'
        self.versions = []
        self.notes = []
        self.create_calls = self.note_calls = 0
        self.enterContext(patch.object(nx, 'remote_mod', side_effect=self.mod))
        self.enterContext(patch.object(nx, 'main_file_info', side_effect=self.info))
        self.enterContext(patch.object(nx, 'short_entries', side_effect=lambda: list(self.notes)))
        self.enterContext(patch.object(nx, 'api_request', side_effect=self.api))
        self.upload = self.enterContext(patch.object(nx, 'upload', return_value='upload'))
        self.lost_response = False
        self.description = 'AAJ\n\nInstall'

    def mod(self):
        return {'version': '0.1.0' if self.primary == 'old' else nx.VERSION, 'description': 'original',
                'main_file_version': {'id': self.primary, 'supports_mod_managers': True}}

    def info(self, version_id):
        return dict(version=self.mod()['version'], category='MAIN', description=self.description.replace('\n', '<br />'),
                    requirementsAlert=1, changelogText=self.notes)

    def api(self, path, key, method='GET', body=None):
        if path == '/v3/mod-file-versions/old':
            return {'data': {'version': '0.1.0', 'file': {'id': 'stable'}}}
        if path == '/v3/mod-files/stable/versions' and method == 'GET':
            return {'data': {'versions': self.versions}}
        if path == '/v3/mod-files/stable/versions' and method == 'POST':
            self.create_calls += 1
            self.assertEqual(body['name'], f'Arrest and Jail {nx.VERSION}')
            self.description = body['description']
            self.assertTrue(body['update_mod_version'])
            self.archive_previous = body['archive_existing_file']
            self.primary = 'new'
            self.versions.append(dict(version=nx.VERSION, id='new', game_scoped_id='321'))
            if self.lost_response:
                raise nx.NexusError('Network error')
            return {'data': {'version': {'id': 'new'}}}
        if path == nx.MOD + '/changelogs' and method == 'POST':
            self.note_calls += 1
            self.notes.append(body['changelog'])
            return {}
        self.fail(f'Unexpected request {method} {path}')

    def publish(self):
        nx.publish(self.release, None, 'fixture')

    def test_resume_preserves_single_file_and_note(self):
        self.publish()
        self.publish()
        self.assertEqual((self.create_calls, self.note_calls, self.upload.call_count), (1, 1, 1))
        receipt = json.loads((self.root / f'{nx.VERSION}.json').read_bytes())
        self.assertEqual(receipt['version_id'], 'new')
        self.assertNotIn('fixture', str(receipt))
        self.assertIs(self.archive_previous, True)
        self.assertEqual(self.description, 'AAJ\n\nInstall')

    def test_override_fixed_description_for_stable_release(self):
        nx.publish(self.release, None, 'fixture', fixed_description='CET is optional.')
        self.assertEqual(self.description, 'CET is optional.')
        with self.assertRaisesRegex(nx.NexusError, 'differs from receipt'):
            nx.publish(self.release, None, 'fixture', fixed_description='Other text')

    def test_keep_previous_version(self):
        with self.assertRaisesRegex(nx.NexusError, 'requested for retention'):
            nx.publish(self.release, None, 'fixture', '0.2.0')
        self.upload.assert_not_called()
        nx.publish(self.release, None, 'fixture', '0.1.0')
        self.assertIs(self.archive_previous, False)
        with self.assertRaisesRegex(nx.NexusError, 'retention differs'):
            self.publish()

    def test_lost_create_response_checks_archive_before_resuming(self):
        self.lost_response = True
        with self.assertRaises(nx.NexusError):
            self.publish()
        with patch.object(nx, 'check_archive') as verify:
            self.publish()
        verify.assert_called_once_with(self.release, '321', 'fixture')
        self.assertEqual((self.create_calls, self.note_calls), (1, 1))

    def test_conflicting_note_blocks_upload(self):
        self.notes.append('website edit')
        with self.assertRaisesRegex(nx.NexusError, 'Conflicting'):
            self.publish()
        self.upload.assert_not_called()


if __name__ == '__main__':
    unittest.main()
