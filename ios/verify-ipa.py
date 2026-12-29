import hashlib, json, pathlib, plistlib, struct, sys, zipfile

if not __debug__:
    raise RuntimeError("IPA checks require Python assertions")
root = pathlib.Path(__file__).resolve().parent
expected = plistlib.loads((root / 'LabID/Info.plist').read_bytes())
archive = pathlib.Path(sys.argv[1])
if len(sys.argv) == 3:
    # CI increments both mobile build numbers without editing the source branch.
    if not sys.argv[2].isdecimal():
        raise ValueError("Expected numeric build number")
    expected['CFBundleVersion'] = sys.argv[2]
with zipfile.ZipFile(archive) as package:
    assert package.testzip() is None
    assert package.read('Payload/LabID.app/LICENSE') == (root.parent / 'LICENSE').read_bytes()
    assert all((name == 'Payload/' or name.startswith('Payload/LabID.app/')) and '..' not in pathlib.PurePosixPath(name).parts for name in package.namelist())
    info = plistlib.loads(package.read('Payload/LabID.app/Info.plist'))
    assert info['CFBundleIdentifier'] == 'ru.pixdev.labid'
    assert info['CFBundleDisplayName'] == 'Lab ID'
    assert info['CFBundleExecutable'] == 'LabID'
    assert info['MinimumOSVersion'] == '16.4'
    for key in ('CFBundleShortVersionString', 'CFBundleVersion', 'UIApplicationSceneManifest', 'CFBundleIcons'):
        assert info[key] == expected[key], key
    assert len(set(package.namelist())) == len(package.namelist())
    for resource in ['native-bridge.js', 'native-storage.js', 'Brand.png', 'PrivacyInfo.xcprivacy']:
        folder = 'LabID' if resource.endswith('.xcprivacy') else 'Resources'
        assert package.read('Payload/LabID.app/' + resource) == (root / folder / resource).read_bytes(), resource
    assert package.getinfo("Payload/LabID.app/LabID").external_attr >> 16 & 0o111
    assert info['NSFaceIDUsageDescription']
    assert not info.get('NSAppTransportSecurity', {}).get('NSAllowsArbitraryLoads', False)
    assert {'max'} == set(info['CFBundleURLTypes'][0]['CFBundleURLSchemes'])
    assert not any('embedded.mobileprovision' in name or '_CodeSignature' in name for name in package.namelist())
    binary = package.read('Payload/LabID.app/LabID')
    assert b'.pixdev.ru' not in binary
    assert b'/api/native/pair/export' not in binary
    magic, cpu, subtype, kind, count, command_size, flags, reserved = struct.unpack_from('<8I', binary)
    assert magic == 0xfeedfacf and cpu == 0x100000c and kind == 2
    position = 32
    libraries = []
    signature = False
    platform = minimum = None
    for _ in range(count):
        command, size = struct.unpack_from('<2I', binary, position)
        assert size >= 8 and position + size <= len(binary)
        if command in [0xc, 0x80000018]:
            offset = struct.unpack_from('<I', binary, position + 8)[0]
            name = binary[position + offset:position + size].split(b'\0')[0].decode()
            assert name.startswith('/System/Library/Frameworks/') or name.startswith('/usr/lib/')
            assert '/PrivateFrameworks/' not in name
            libraries.append(name)
        if command == 0x1d:
            signature = True
        if command == 0x32:
            platform, minimum, sdk = struct.unpack_from('<3I', binary, position + 8)
            assert platform == 2 and minimum == 0x100400
        position += size
    assert platform == 2 and minimum == 0x100400 and position == 32 + command_size
    for name, dimension in [('AppIcon60@2x.png', 120), ('AppIcon60@3x.png', 180)]:
        png = package.read('Payload/LabID.app/' + name)
        assert png[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>2I', png, 16) == (dimension, dimension)
    assert any('/WebKit.framework/' in name for name in libraries)
    assert any('/LocalAuthentication.framework/' in name for name in libraries)
    assert not any('/SafariServices.framework/' in name for name in libraries)
    assert 'Payload/LabID.app/native-bridge.js' in package.namelist()
    assert not signature
    print(json.dumps({'bundleId': info['CFBundleIdentifier'], 'version': info['CFBundleShortVersionString'], 'build': info['CFBundleVersion'], 'architecture': 'arm64', 'minimumIOS': info['MinimumOSVersion'], 'files': len(package.namelist()), 'embeddedProvisioning': False, 'machCodeSignature': signature, 'frameworks': libraries, 'bytes': archive.stat().st_size, 'sha256': hashlib.sha256(archive.read_bytes()).hexdigest()}, indent=2))
