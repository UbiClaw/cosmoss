"""Pinned identity guards must fail before importing or signing a different key."""
import importlib.util
import base64
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('persistent_signing_test',ROOT/'scripts/persistent_signing.py')
signing=importlib.util.module_from_spec(spec);spec.loader.exec_module(signing)


class PersistentSigningTests(unittest.TestCase):
    def setUp(self):
        temporary=tempfile.TemporaryDirectory(prefix='cosmoss-signing-guards-')
        self.addCleanup(temporary.cleanup)
        self.root=Path(temporary.name)
        for relative in ('scripts/release.json','macos/UpdatePublicKey.txt','macos/signing/identity.json',
                         'macos/signing/certificate.der','scripts/signing-archive.swift'):
            target=self.root/relative;target.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(ROOT/relative,target)
        self.archive=self.root/'macos/signing/identity.p12.aesgcm'
        self.archive.write_bytes(b'test-only archive placeholder')
        signing_env=patch.dict(os.environ,{'APP_SIGNING_ARCHIVE_FILE':str(self.archive)})
        signing_env.start()
        self.addCleanup(signing_env.stop)

    def test_changed_certificate_or_app_identifier_is_rejected(self):
        self.assertIsNotNone(signing.metadata(self.root))
        cert=self.root/'macos/signing/certificate.der';original=cert.read_bytes()
        cert.write_bytes(original+b'changed')
        with self.assertRaises(ValueError):signing.metadata(self.root)
        cert.write_bytes(original)
        path=self.root/'macos/signing/identity.json';saved=json.loads(path.read_text())
        saved['bundle_identifier']='some.other.app';path.write_text(json.dumps(saved))
        with self.assertRaises(ValueError):signing.metadata(self.root)

    def test_missing_or_wrong_update_key_never_imports_a_key_or_changes_pin(self):
        config=json.loads((self.root/'scripts/release.json').read_text())
        before=(self.root/'macos/signing/identity.json').read_bytes()
        wrong=self.root/'wrong-key';wrong.write_text('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=')
        for path in (self.root/'missing',wrong):
            with self.subTest(path=path.name),patch.dict(os.environ,{config['key_env']:str(path)}),patch.object(signing,'run',wraps=signing.run) as run:
                with self.assertRaises(RuntimeError):
                    with signing.identity(self.root):pass
                self.assertFalse(any(str(call.args[0][0])=='security' for call in run.call_args_list))
                self.assertEqual((self.root/'macos/signing/identity.json').read_bytes(),before)

    def test_corrupted_encrypted_archive_never_reaches_keychain(self):
        config=json.loads((self.root/'scripts/release.json').read_text())
        update_key=self.root/'test-update-key'
        update_key.write_bytes(base64.b64encode(bytes(range(32))))
        public_key=subprocess.check_output([
            'swift','-e',
            'import CryptoKit; import Foundation; '
            'let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(0..<32)); '
            'print(key.publicKey.rawRepresentation.base64EncodedString())',
        ])
        (self.root/config['public_key_file']).write_bytes(public_key)
        fixture=self.root/'test-identity'
        fixture.write_bytes(b'test-only signing identity')
        self.archive.unlink()
        with patch.dict(os.environ,{config['key_env']:str(update_key)}):
            signing.run(['swift',self.root/'scripts/signing-archive.swift','encrypt',
                         self.root,fixture,self.archive])
            content=bytearray(self.archive.read_bytes())
            content[-1]^=1
            self.archive.write_bytes(content)
            with patch.object(signing,'run',wraps=signing.run) as run:
                with self.assertRaises(RuntimeError):
                    with signing.identity(self.root):pass
                self.assertFalse(any(str(call.args[0][0])=='security' for call in run.call_args_list))

    def test_search_list_is_restored_after_import_or_signing_failure(self):
        saved=signing.metadata(self.root)
        for import_fails in (True,False):
            calls=[]
            def command(arguments,**options):
                args=list(map(str,arguments));calls.append(args)
                if args[0]=='swift':
                    Path(args[-1]).write_text(json.dumps(dict(certificate_sha256=saved['certificate_sha256'],
                        pkcs12=base64.b64encode(b'test identity').decode(),password='test-only')))
                elif args[1:]==['list-keychains','-d','user']:
                    return b'"/existing/login.keychain-db"\n'
                elif args[1]=='import' and import_fails:
                    raise RuntimeError('import failed')
                elif args[0]=='openssl':
                    return (self.root/'macos/signing/certificate.der').read_bytes()
                return b''
            with self.subTest(import_fails=import_fails),patch.object(signing,'run',side_effect=command),patch.object(signing.subprocess,'run') as cleanup:
                with self.assertRaises(RuntimeError):
                    with signing.identity(self.root):
                        raise RuntimeError('signing failed')
                lists=[args for args in calls if args[:5]==['security','list-keychains','-d','user','-s']]
                self.assertEqual(lists[-1],['security','list-keychains','-d','user','-s','/existing/login.keychain-db'])
                self.assertIn('identity.keychain-db',lists[0][5])
                self.assertEqual(cleanup.call_args.args[0][:2],['security','delete-keychain'])
