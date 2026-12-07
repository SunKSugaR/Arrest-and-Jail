"""Private Windows credential handling for the AAJ Nexus publisher."""
import ctypes
from ctypes import wintypes
import json
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener


TARGET = 'AAJ/NexusMods/Publish'
API = 'https://api.nexusmods.com'


class NexusError(RuntimeError):
    pass


class HTTPFailure(NexusError):
    def __init__(self, status):
        self.status = status
        super().__init__(f'Nexus request returned HTTP {status}.')


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def transfer(request):
    # Redirects, raw exceptions, response bodies and signed URLs can expose secrets.
    try:
        with build_opener(NoRedirect()).open(request, timeout=60) as response:
            return response.read(), response.headers
    except HTTPError as error:
        error.close()
        raise HTTPFailure(error.code) from None
    except (OSError, URLError, ValueError):
        raise NexusError('Network or TLS failure. Check connectivity and retry.') from None


def api_request(path, key=None, method='GET', body=None):
    headers = {'User-Agent': 'Arrest-and-Jail-Publisher/1', 'Accept': 'application/json'}
    if key:
        headers['apikey'] = key
    data = None
    if body is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(body).encode()
    raw, _ = transfer(Request(API + path, data=data, headers=headers, method=method))
    return json.loads(raw) if raw else {}


class Credential(ctypes.Structure):
    _fields_ = [
        ('Flags', wintypes.DWORD), ('Type', wintypes.DWORD),
        ('TargetName', wintypes.LPWSTR), ('Comment', wintypes.LPWSTR),
        ('LastWritten', wintypes.FILETIME), ('CredentialBlobSize', wintypes.DWORD),
        ('CredentialBlob', ctypes.c_void_p), ('Persist', wintypes.DWORD),
        ('AttributeCount', wintypes.DWORD), ('Attributes', ctypes.c_void_p),
        ('TargetAlias', wintypes.LPWSTR), ('UserName', wintypes.LPWSTR),
    ]


class WindowsVault:
    def __init__(self):
        self.api = ctypes.WinDLL('Advapi32', use_last_error=True)
        self.api.CredReadW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                                      ctypes.POINTER(ctypes.POINTER(Credential))]
        self.api.CredWriteW.argtypes = [ctypes.POINTER(Credential), wintypes.DWORD]
        self.api.CredFree.argtypes = [ctypes.c_void_p]
        self.api.CredFree.restype = None

    def read(self):
        ptr = ctypes.POINTER(Credential)()
        if not self.api.CredReadW(TARGET, 1, 0, ctypes.byref(ptr)):
            code = ctypes.get_last_error()
            if code == 1168:  # ERROR_NOT_FOUND
                return None
            raise NexusError(f'Windows Credential Manager read failed ({code}).')
        try:
            entry = ptr.contents
            return ctypes.string_at(entry.CredentialBlob, entry.CredentialBlobSize).decode('utf-16-le')
        finally:
            self.api.CredFree(ptr)

    def write(self, key):
        raw = key.encode('utf-16-le')
        blob = ctypes.create_string_buffer(raw)
        entry = Credential(Type=1, TargetName=TARGET, CredentialBlobSize=len(raw),
                           CredentialBlob=ctypes.addressof(blob), Persist=2, UserName='Nexus Mods')
        try:
            if not self.api.CredWriteW(ctypes.byref(entry), 0):
                raise NexusError(f'Windows Credential Manager write failed ({ctypes.get_last_error()}).')
        finally:
            ctypes.memset(blob, 0, len(blob))


def prompt_key(message):
    import tkinter as tk
    from tkinter import simpledialog
    root = tk.Tk()
    root.withdraw()
    try:
        root.attributes('-topmost', True)
        return simpledialog.askstring('AAJ · Nexus Mods', message, show='*', parent=root)
    finally:
        root.destroy()


def valid_key(key):
    if not key or len(key) > 1280 or not key.isascii() or not all(32 < ord(c) < 127 for c in key):
        return False
    try:
        # This endpoint returns the key as part of the account object. Never log that object.
        account = api_request('/v1/users/validate.json', key)
    except HTTPFailure as error:
        if error.status == 401:
            return False
        raise
    if not isinstance(account, dict) or not account.get('user_id'):
        raise NexusError('Unexpected response to the Nexus credential check.')
    return True


def authenticated_key(vault, replace=False, prompt=prompt_key, validate=valid_key):
    saved = vault.read()
    message = '请输入 Nexus Mods API key。验证通过后才会保存到 Windows 凭据管理器。'
    if saved is not None and not replace:
        if validate(saved):
            return saved
        message = 'Nexus 拒绝了已保存的密钥。请输入新的 API key。'
    while True:
        value = prompt(message)
        if value is None:
            raise NexusError('Credential setup cancelled.')
        value = value.strip()
        if validate(value):
            vault.write(value)
            return value
        message = '密钥无效。请检查并重新输入，或取消。'
