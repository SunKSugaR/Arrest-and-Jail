"""Release AAJ through the Nexus API. See AGENTS.md for the author workflow."""
import argparse
from contextlib import contextmanager
from dataclasses import dataclass
import difflib
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit
from urllib.request import Request
import xml.etree.ElementTree as ET

from deploy import read_package
from nexus_auth import HTTPFailure, NexusError, WindowsVault, api_request, authenticated_key, transfer
from release import ROOT, VERSION


MOD = '/v3/mods/14315126038278'
BASELINE = Path('docs/nexus/description-baseline.bbcode')
STATE = ROOT / 'build/nexus'


def require(condition, message):
    if not condition:
        raise NexusError(message)


def version_order(version):
    match = re.fullmatch(r'(\d+)\.(\d+)\.(\d+)(?:-preview\.(\d+))?', version)
    require(match, f'Unrecognised AAJ version: {version}')
    major, minor, patch, preview = match.groups()
    return int(major), int(minor), int(patch), preview is None, int(preview or 0)


@dataclass
class Release:
    archive: Path
    digest: str
    short: str
    chapter: str

    @classmethod
    def load(cls):
        folder = ROOT / 'dist/nexus' / VERSION
        manifest = json.loads((folder / 'release.json').read_bytes())
        filename = f'Arrest-and-Jail-{VERSION}.zip'
        require(manifest['version'] == VERSION and manifest['installer'] == filename,
                'Package version mismatch. Run tools/package_release.py.')
        sums = dict(line.split('  ', 1)[::-1] for line in
                    (folder / 'SHA256SUMS.txt').read_text(encoding='utf-8').splitlines())
        changelog_name = next((name for name in ('CHANGELOG.txt', 'CHANGELOG.bbcode', 'CHANGELOG.md')
                               if name in sums), 'CHANGELOG.txt')
        for name in [filename, 'release.json', 'NEXUS-FILE-DESCRIPTION.txt', changelog_name]:
            require(hashlib.sha256((folder / name).read_bytes()).hexdigest() == sums.get(name),
                    f'Checksum mismatch: {name}')
        archive = folder / filename
        require(len(read_package(archive)) == manifest['runtime_files'], 'Runtime file count mismatch.')
        short = (folder / 'NEXUS-FILE-DESCRIPTION.txt').read_text(encoding='utf-8').strip()
        require(bool(short) and len(short) <= 65535, 'Missing or oversized short changelog.')
        history = (folder / changelog_name).read_text(encoding='utf-8')
        prefix = {'CHANGELOG.txt': 'Version ', 'CHANGELOG.bbcode': r'\[size=4\]\[b\]',
                  'CHANGELOG.md': '## '}[changelog_name]
        sections = re.split(r'(?m)(?=^(?:' + prefix + r'|Earlier development$))', history)
        chapters = [s.strip() for s in sections if re.match('^' + prefix + re.escape(VERSION) + r'(?=\s|$)', s)]
        require(len(chapters) == 1, 'Expected one complete changelog chapter for this version.')
        return cls(archive, sums[filename], short, chapters[0])


def proposed_description(live, patch):
    if patch is None:
        return live
    # Apply only to the named document in an isolated directory, preserving its bytes.
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / BASELINE
        target.parent.mkdir(parents=True)
        target.write_bytes(live.encode())
        cmd = ['git', '-c', 'core.autocrlf=false', 'apply', '--whitespace=nowarn',
               '--include=' + BASELINE.as_posix()]
        source = patch.resolve()
        stats = subprocess.run(['git', 'apply', '--numstat', str(source)], cwd=tmp,
                               capture_output=True, text=True, check=True).stdout.splitlines()
        require(len(stats) == 1 and stats[0].split('\t')[-1] == BASELINE.as_posix(),
                'Expected a unified diff for the Nexus description baseline only.')
        if subprocess.run([*cmd, str(source)], cwd=tmp, capture_output=True).returncode:
            already = subprocess.run([*cmd, '--reverse', '--check', str(source)],
                                     cwd=tmp, capture_output=True)
            require(already.returncode == 0, 'Description changed online. Regenerate the patch.')
            return live
        return target.read_bytes().decode()


def short_entries():
    page = 1
    while True:
        result = api_request(f'{MOD}/changelogs?page={page}&page_size=100')
        for item in result['data']:
            if item['version'] == VERSION:
                return item['entries']
        if page * 100 >= result['meta']['total_count']:
            return []
        page += 1


def main_file_info(version_id):
    query = ('{modFiles(modId:"40710",gameId:"3333")'
             '{uid name version category description requirementsAlert changelogText}}')
    files = api_request('/v2/graphql', method='POST', body={'query': query})['data']['modFiles']
    matches = [item for item in files if str(item['uid']) == str(version_id)]
    require(len(matches) == 1, 'Could not identify the current AAJ primary file.')
    return matches[0]


def file_description(text):
    return re.sub(r'(?i)<br\s*/?>', '\n', text).replace('\r\n', '\n')


def check_archive(release, game_file_id, key):
    # The Nexus v1 archive lookup uses MD5. Local package integrity uses SHA-256.
    with release.archive.open('rb') as archive:
        md5 = hashlib.file_digest(archive, 'md5').hexdigest()
    hits = api_request(f'/v1/games/cyberpunk2077/mods/md5_search/{md5}.json', key)
    require(any(str(hit['mod']['mod_id']) == '40710' and
                str(hit['file_details']['file_id']) == str(game_file_id) for hit in hits),
            'Nexus does not associate this archive with the selected AAJ file version.')


def signed_transfer(url, method, content, content_type):
    parsed = urlsplit(url)
    require(parsed.scheme == 'https' and parsed.hostname and not parsed.username,
            'Invalid signed upload destination.')
    return transfer(Request(url, data=content, method=method, headers={'Content-Type': content_type}))


def upload(release, key):
    info = api_request('/v3/uploads/multipart', key, 'POST',
                       {'filename': release.archive.name, 'size_bytes': release.archive.stat().st_size})['data']
    xml = ET.Element('CompleteMultipartUpload')
    digest = hashlib.sha256()
    with release.archive.open('rb') as archive:
        for number, url in enumerate(info['part_presigned_urls'], 1):
            part = archive.read(info['part_size_bytes'])
            require(part, 'Unexpected multipart upload layout.')
            digest.update(part)
            _, headers = signed_transfer(url, 'PUT', part, 'application/octet-stream')
            etag = headers.get('ETag')
            require(etag, 'Upload part missing ETag.')
            elem = ET.SubElement(xml, 'Part')
            ET.SubElement(elem, 'PartNumber').text = str(number)
            ET.SubElement(elem, 'ETag').text = etag.strip('"')
        require(not archive.read(1) and digest.hexdigest() == release.digest,
                'Archive changed before upload completed.')
    response, _ = signed_transfer(info['complete_presigned_url'], 'POST', ET.tostring(xml), 'application/xml')
    if response:
        require(ET.fromstring(response).tag.rsplit('}', 1)[-1] != 'Error', 'Storage rejected multipart upload.')
    path = '/v3/uploads/' + info['id']
    api_request(path + '/finalise', key, 'POST')
    for _ in range(60):
        if api_request(path, key)['data']['state'] == 'available':
            return info['id']
        time.sleep(5)
    raise NexusError('Nexus has not finished processing the uploaded archive.')


def persist(path, data):
    temporary = path.with_suffix('.tmp')
    temporary.write_text(json.dumps(data, indent=2), encoding='utf-8')
    temporary.replace(path)


@contextmanager
def publisher_lock():
    import msvcrt
    STATE.mkdir(parents=True, exist_ok=True)
    with (STATE / 'publish.lock').open('a+b') as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            raise NexusError('Another AAJ publish is running.') from None
        yield  # Closing the file releases the Windows lock, including after a crash.


def remote_mod():
    return api_request(MOD)['data']


def update_description(old, new, key):
    if new == old:
        return
    require(remote_mod()['description'] == old, 'Description changed online. Run plan again.')
    # Nexus GET inserts a structural <br /> after each newline. The editor API
    # expects the newline alone and adds the break again when serving the page.
    editor_text = new.replace('\n<br />', '\n')
    api_request(MOD, key, 'PATCH', {'description': editor_text})
    require(remote_mod()['description'] == new, 'Description read-back mismatch.')


def merge_documentation(source, chapter):
    # Preserve the editor's introduction, historical chapters, and newline convention.
    if chapter.startswith('Version '):
        prefix = 'Version '
    elif chapter.startswith('[size=4][b]'):
        prefix = r'\[size=4\]\[b\]'
    else:
        prefix = '## '
    headings = list(re.finditer(r'(?m)^(?:' + prefix + r'[^\r\n]+|Earlier development\r?$)', source))
    require(headings and re.match('^' + prefix + r'\d+\.\d+', headings[0].group()),
            'Expected a history with matching version headings. Inspect the actual author editor format.')
    target = re.compile('^' + prefix + re.escape(VERSION) + r'(?=\s|$)')
    matches = [i for i, h in enumerate(headings) if target.match(h.group())]
    if matches:
        require(len(matches) == 1, 'Duplicate version headings in online Documentation.')
        i = matches[0]
        end = headings[i+1].start() if i+1 < len(headings) else len(source)
        current = source[headings[i].start():end].strip().replace('\r\n', '\n')
        require(current == chapter, 'Online chapter differs. Review the existing text before editing.')
        return source
    newline = '\r\n' if '\r\n' in source else '\n'
    offset = headings[0].start()
    return source[:offset] + chapter.replace('\n', newline) + newline * 2 + source[offset:]


def publish(release, patch, key, keep_previous=None, fixed_description=None):
    mod = remote_mod()
    require(version_order(VERSION) >= version_order(mod['version']), 'The live version is newer.')
    current = mod['main_file_version']
    info = main_file_info(current['id'])
    old = mod['description']
    new = proposed_description(old, patch)
    entries = short_entries()
    require(not entries or entries == release.short.splitlines(), 'Conflicting online short changelog.')
    path = STATE / f'{VERSION}.json'
    receipt = json.loads(path.read_bytes()) if path.exists() else {}
    require(not receipt or receipt['sha256'] == release.digest, 'Release checksum differs from receipt.')
    if fixed_description is not None and receipt:
        require(receipt['description'] == fixed_description, 'Fixed file description differs from receipt.')
    if keep_previous:
        require((receipt.get('previous_version') if receipt else info['version']) == keep_previous,
                'The previous file version differs from the version requested for retention.')
    require(not receipt or receipt.get('keep_previous') == keep_previous,
            'Previous-file retention differs from the saved publish receipt.')
    if not receipt:
        require(info['version'] != VERSION and mod['version'] != VERSION,
                'Version already exists without a local upload receipt. Use verify; refusing a duplicate.')
        previous = api_request('/v3/mod-file-versions/' + current['id'], key)['data']
        require(previous['version'] == info['version'] and info['category'] == 'MAIN',
                'The active main file changed. Run plan again.')
        description = file_description(info['description']) if fixed_description is None else fixed_description
        require(0 < len(description) <= 255, 'Invalid fixed file description.')
        receipt = dict(sha256=release.digest, file_id=previous['file']['id'], previous_id=current['id'],
                       previous_version=info['version'], keep_previous=keep_previous, description=description,
                       manager=current['supports_mod_managers'], requirements=bool(info['requirementsAlert']))
        persist(path, receipt)
    versions_path = '/v3/mod-files/' + receipt['file_id'] + '/versions'
    versions = api_request(versions_path, key)['data']['versions']
    existing = [v for v in versions if v['version'] == VERSION]
    if receipt.get('creating') and len(existing) == 1:
        check_archive(release, existing[0]['game_scoped_id'], key)
        receipt.update(version_id=existing[0]['id'], creating=False)
        persist(path, receipt)
    if 'version_id' not in receipt:
        require(not existing and not receipt.get('creating'),
                'Version creation outcome requires reconciliation in Nexus Files before retrying.')
        require(current['id'] == receipt['previous_id'], 'The primary file changed before publishing.')
        upload_id = receipt.get('upload_id') or upload(release, key)
        receipt.update(upload_id=upload_id)
        persist(path, receipt)
        require(remote_mod()['main_file_version']['id'] == receipt['previous_id'],
                'The primary file changed during upload. Review before publishing.')
        receipt['creating'] = True
        persist(path, receipt)
        body = dict(upload_id=upload_id, name=f'Arrest and Jail {VERSION}', version=VERSION,
                    file_category='main', description=receipt['description'], archive_existing_file=not keep_previous,
                    previous_version_id=receipt['previous_id'], primary_mod_manager_download=True,
                    allow_mod_manager_download=receipt['manager'], show_requirements_pop_up=receipt['requirements'],
                    update_mod_version=True)
        try:
            created = api_request(versions_path, key, 'POST', body)['data']
        except HTTPFailure as error:
            if error.status in (400, 401, 403, 404, 422, 429):
                receipt['creating'] = False
                persist(path, receipt)
            raise
        receipt.update(version_id=created['version']['id'], creating=False)
        persist(path, receipt)
    version_id = receipt['version_id']
    for _ in range(30):
        live = remote_mod()
        if live['version'] == VERSION and (live.get('main_file_version') or {}).get('id') == version_id:
            break
        time.sleep(4)
    else:
        raise NexusError('Waiting for the new primary file to become public. Run publish again later.')
    active = main_file_info(version_id)
    require(active['version'] == VERSION and file_description(active['description']) == receipt['description'],
            'Published file version or fixed description mismatch.')
    update_description(old, new, key)
    entries = short_entries()
    if not entries:
        require(not receipt.get('adding_notes'), 'Previous short changelog submission is unconfirmed.')
        receipt['adding_notes'] = True
        persist(path, receipt)
        try:
            api_request(MOD + '/changelogs', key, 'POST', {'version': VERSION, 'changelog': release.short})
        except HTTPFailure as error:
            if error.status in (400, 401, 403, 404, 422, 429):
                receipt['adding_notes'] = False
                persist(path, receipt)
            raise
        entries = short_entries()
    require(entries == release.short.splitlines(), 'Short changelog read-back mismatch.')
    require(main_file_info(version_id)['changelogText'] == entries, 'Files tab short changelog is not current yet.')
    receipt['adding_notes'] = False
    persist(path, receipt)
    print(f'Primary file {version_id}, version {VERSION}, description and short changelog checked.')


def run():
    if hasattr(sys.stdout, 'reconfigure') and not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser(description=__doc__)
    cmds = parser.add_subparsers(dest='command', required=True)
    auth = cmds.add_parser('auth', help='Validate or set up the Windows credential.')
    auth.add_argument('--replace', action='store_true', help='Validate a replacement key before saving.')
    for name in ['plan', 'verify', 'publish']:
        cmd = cmds.add_parser(name)
        cmd.add_argument('--description-patch', type=Path, help='Optional approved BBCode unified diff.')
        cmd.add_argument('--fixed-description', help='Fixed text for the new primary file (up to 255 characters).')
        if name == 'publish':
            cmd.add_argument('--keep-previous', metavar='VERSION', help='Keep this previous file unarchived.')
        if name == 'verify':
            cmd.add_argument('--archive', action='store_true', help='Also verify the ZIP against Nexus by MD5.')
    snapshot = cmds.add_parser('snapshot', help='Save current public raw BBCode.')
    snapshot.add_argument('output', type=Path)
    description = cmds.add_parser('description', help='Apply an approved description patch on its own.')
    description.add_argument('--description-patch', required=True, type=Path)
    docs = cmds.add_parser('documentation', help='Merge the release chapter with an online Markdown source export.')
    docs.add_argument('source', type=Path, help='Current Documentation editor text, exported as UTF-8.')
    docs.add_argument('output', type=Path, help='A separate candidate file for the author editor.')
    args = parser.parse_args()
    if getattr(args, 'fixed_description', None) is not None:
        require(0 < len(args.fixed_description.strip()) <= 255 and args.fixed_description == args.fixed_description.strip(),
                'Invalid fixed file description.')
    if args.command == 'auth':
        authenticated_key(WindowsVault(), replace=args.replace)
        print('Nexus credential validated and available in Windows Credential Manager.')
        return
    if args.command == 'snapshot':
        data = remote_mod()['description'].encode()
        args.output.write_bytes(data)
        print(f'Saved current online description to {args.output}')
        return
    if args.command == 'description':
        with publisher_lock():
            old = remote_mod()['description']
            new = proposed_description(old, args.description_patch)
            if old != new:
                update_description(old, new, authenticated_key(WindowsVault()))
        print('Description checked.')
        return
    release = Release.load()
    if args.command == 'documentation':
        require(args.source.resolve() != args.output.resolve(), 'Choose a separate output file.')
        source = args.source.read_bytes().decode('utf-8')
        merged = merge_documentation(source, release.chapter)
        args.output.write_bytes(merged.encode('utf-8'))
        print('Documentation matches.' if merged == source else 'Prepared Documentation chapter insertion.')
        return
    if args.command == 'publish':
        with publisher_lock():
            publish(release, args.description_patch, authenticated_key(WindowsVault()), args.keep_previous, args.fixed_description)
        print('Documentation chapter to reconcile:\n' + release.chapter)
        return
    mod = remote_mod()
    info = main_file_info(mod['main_file_version']['id'])
    old = mod['description']
    new = proposed_description(old, args.description_patch)
    entries = short_entries()
    print(f'Online: {mod["version"]} | Package: {VERSION} | {release.archive.name}\nSHA-256: {release.digest}')
    print('Current primary file: ' + info['name'] + f'\nRelease file: Arrest and Jail {VERSION}\nFixed file description:\n'
          + (args.fixed_description or file_description(info['description'])))
    print('Short changelog:\n' + release.short)
    if new != old:
        print('\n'.join(difflib.unified_diff(old.splitlines(), new.splitlines(), lineterm='')))
    else:
        print('Description: no edit.')
    print('Documentation chapter to reconcile:\n' + release.chapter)
    if args.command == 'verify':
        require(info['name'] == f'Arrest and Jail {VERSION}' and (args.fixed_description is None
                or file_description(info['description']) == args.fixed_description), 'Online file name or fixed description differs.')
        require(mod['version'] == info['version'] == VERSION and entries == release.short.splitlines()
                and info['changelogText'] == entries and old == new,
                'Online version, short changelog or proposed description differs.')
        print('Public release metadata verified.')
        if args.archive:
            check_archive(release, mod['main_file_version']['game_scoped_id'], authenticated_key(WindowsVault()))
            print('Archive matched the live AAJ file.')


if __name__ == '__main__':
    try:
        run()
    except KeyboardInterrupt:
        sys.exit('Cancelled.')
    except (NexusError, OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        # Only controlled diagnostics may reach an agent or terminal.
        sys.exit(str(exc) if isinstance(exc, NexusError) else f'Operation failed ({type(exc).__name__}).')
