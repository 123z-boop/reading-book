import plistlib, struct, sys, zipfile
from pathlib import Path

ipa = Path(sys.argv[1])
with zipfile.ZipFile(ipa) as archive:
    assert archive.testzip() is None, 'ZIP CRC verification failed'
    info = plistlib.loads(archive.read('Payload/Bookshelf.app/Info.plist'))
    assert info['CFBundleDisplayName'] == '书架'
    assert tuple(map(int, info['MinimumOSVersion'].split('.'))) <= (18, 1, 1)
    assert info['CFBundleSupportedPlatforms'] == ['iPhoneOS']
    executable = archive.read('Payload/Bookshelf.app/' + info['CFBundleExecutable'])
    assert executable[:4] == b'\xcf\xfa\xed\xfe', 'Expected a thin 64-bit Mach-O device binary'
    assert struct.unpack_from('<I', executable, 4)[0] == 0x0100000c, 'Expected ARM64'
    print('PASS: ZIP integrity, Payload layout, iPhoneOS platform, ARM64 executable')
    print('Display name:', info['CFBundleDisplayName'])
    print('Bundle ID:', info['CFBundleIdentifier'])
    print('Version:', info['CFBundleShortVersionString'])
    print('Minimum iOS:', info['MinimumOSVersion'])
    print('Signing: unsigned; sign with your existing signing tool before installation.')
