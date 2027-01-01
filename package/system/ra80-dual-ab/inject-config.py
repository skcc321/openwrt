#!/usr/bin/env python3
# Install the deployment-specific trust root, unit serial and peer address into
# the package root. Fails closed: no value has a default, and nothing is ever
# read from a secret key. Mirrors scripts/stage-dual-package.sh of the source
# export so the staged tree and the built package carry identical bytes.
import base64, ipaddress, os, pathlib, re, sys

root, pub, serial, gateway = sys.argv[1:5]
if not re.fullmatch(r'[1-9][0-9]{0,8}', serial):
    raise SystemExit('RA80_OTA_SERIAL must be a positive integer of at most 9 digits')
lines = pathlib.Path(pub).read_text(encoding='ascii').splitlines()
if len(lines) != 2 or not lines[0].startswith('untrusted comment:'):
    raise SystemExit('RA80_OTA_PUBKEY: expected a usign public key')
data = base64.b64decode(lines[1], validate=True)
if len(data) != 42 or data[:2] != b'Ed':
    raise SystemExit('RA80_OTA_PUBKEY: not a usign public key')
addr = ipaddress.IPv4Address(gateway)
if addr.is_unspecified or addr.is_loopback or addr.is_multicast or addr.is_reserved or addr.is_link_local:
    raise SystemExit('RA80_GATEWAY must be a usable dedicated wired peer address')

def put(rel, content, mode=0o644):
    path = pathlib.Path(root, rel)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)
    os.chmod(path, mode)

put('etc/ota/keys/release.pub', pathlib.Path(pub).read_bytes())
put('etc/ota/serial', (serial + '\n').encode())
put('etc/ra80-ab/gateway', (gateway + '\n').encode())
