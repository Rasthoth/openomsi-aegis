# makes the setup: python -X utf8 installer/build.py
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
# takes the files git knows below Plugins and aegis_dispatch, plus the two programs built with their build.bat
import os, re, subprocess, sys

SOURCE = 'https://github.com/Rasthoth/openomsi-aegis'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXES = ['Plugins/aegis_cockpit.data/aegis_cockpit.exe', 'Plugins/aegis_fm.data/aegis_fm_bridge.exe']
os.chdir(ROOT)
VERSION = re.search(r'"([\d.]+)"', open('aegis_cockpit/src/version.h').read()).group(1)

if f'\n## {VERSION} - ' not in open('CHANGELOG.md', encoding='utf8').read():
    sys.exit(f'CHANGELOG.md has no section for {VERSION} yet')

if os.path.exists('.git'):
    files = subprocess.run(['git', 'ls-files', 'Plugins', 'aegis_dispatch'], capture_output=True, text=True, check=True).stdout.split()
else:       # unpacked from a zip, there everything in the two folders belongs to it
    files = [os.path.join(d, f).replace('\\', '/') for top in ('Plugins', 'aegis_dispatch') for d, _, fs in os.walk(top) if '__pycache__' not in d for f in fs]
files = sorted(f for f in files if not f.endswith('.gitkeep') and f not in EXES)
missing = [f for f in EXES if not os.path.exists(f)]
if missing:
    sys.exit('build these first: ' + ', '.join(missing))

os.makedirs('installer/build', exist_ok=True)
with open('installer/build/payload.bin', 'wb') as out:
    def put(path, data):
        out.write(('%s\n%d\n' % (path.replace('/', '\\'), len(data))).encode() + data)
    for f in files + EXES:
        data = open(f, 'rb').read()
        if f.endswith('.bat'):
            data = data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        put(f, data)
    put('aegis_uninstall/LICENSE.txt', open('LICENSE', 'rb').read())

nums = ','.join((VERSION.split('.') + ['0'])[:4])
open('installer/build/setup.manifest', 'w').write('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
<trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges><requestedExecutionLevel level="asInvoker" uiAccess="false"/></requestedPrivileges></security></trustInfo>
<dependency><dependentAssembly><assemblyIdentity type="win32" name="Microsoft.Windows.Common-Controls" version="6.0.0.0" processorArchitecture="*" publicKeyToken="6595b64144ccf1df" language="*"/></dependentAssembly></dependency>
<application xmlns="urn:schemas-microsoft-com:asm.v3"><windowsSettings><dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness></windowsSettings></application>
</assembly>''')
open('installer/build/setup.rc', 'w').write('''#include <windows.h>
1 RT_MANIFEST "setup.manifest"
1 ICON "../aegis.ico"
PAYLOAD RCDATA "payload.bin"
1 VERSIONINFO
FILEVERSION %s
PRODUCTVERSION %s
BEGIN
 BLOCK "StringFileInfo" BEGIN BLOCK "040904B0" BEGIN
  VALUE "CompanyName", "Rasthoth"
  VALUE "FileDescription", "AEGIS for OpenOMSI Setup"
  VALUE "FileVersion", "%s"
  VALUE "ProductName", "AEGIS for OpenOMSI"
  VALUE "ProductVersion", "%s"
  VALUE "LegalCopyright", "Copyright (C) 2026 Rasthoth. GPL-3.0-or-later"
 END END
 BLOCK "VarFileInfo" BEGIN VALUE "Translation", 0x409, 1200 END
END
''' % (nums, nums, VERSION, VERSION))
name = 'AEGIS-Setup-%s.exe' % VERSION
subprocess.run(['windres', '-I.', 'setup.rc', 'setup_res.o'], cwd='installer/build', check=True)
subprocess.run(['g++', '-std=c++20', '-O2', '-s', '-Wall', '-Wextra', '-municode', '-mwindows', '-static',
                '-DVERSION=L"%s"' % VERSION, '-DSOURCE_URL=L"%s"' % SOURCE, '../setup.cpp', 'setup_res.o', '-o', name,
                '-lcomctl32', '-lole32', '-luuid', '-lshell32', '-ladvapi32'], cwd='installer/build', check=True)
print('installer/build/' + name, os.path.getsize('installer/build/' + name) // 1024, 'KB,', len(files) + len(EXES), 'files')
