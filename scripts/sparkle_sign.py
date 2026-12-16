#!/usr/bin/env python3
"""Signs an update archive for Sparkle (EdDSA, Ed25519) on Linux, with the standard library only.

The release job that holds the signing key runs this file and nothing else from the repository:
no build tools, no Swift packages, no Homebrew. Sparkle's own `sign_update` came from the build
folder of the macOS job, which runs every merged change's code, so a build plugin could have
replaced it and read the key from its input.

  sparkle_sign.py sign ARCHIVE PROJECT_YML   Reads the private key from SPARKLE_KEY, prints the
                                             signature. Fails unless the key's public half is the
                                             SUPublicEDKey in PROJECT_YML and the signature verifies.
  sparkle_sign.py verify ARCHIVE SIGNATURE PUBLIC_KEY

The key is what Sparkle's `generate_keys -x` exports, in base64: the 32-byte seed, or the older
96-byte form (64-byte expanded secret, then the 32-byte public key). Ed25519 as in RFC 8032.
"""
import base64
import hashlib
import os
import re
import sys

P = 2**255 - 19
L = 2**252 + 27742317777372353535851937790883648493
D = -121665 * pow(121666, P - 2, P) % P
SQRT_M1 = pow(2, (P - 1) // 4, P)
CHUNK = 1 << 20


def _inverse(x):
    return pow(x, P - 2, P)


def _add(a, b):
    """Point addition in extended coordinates (X, Y, Z, T)."""
    x1, y1, z1, t1 = a
    x2, y2, z2, t2 = b
    pa = (y1 - x1) * (y2 - x2) % P
    pb = (y1 + x1) * (y2 + x2) % P
    pc = t1 * 2 * D * t2 % P
    pd = z1 * 2 * z2 % P
    e, f, g, h = pb - pa, pd - pc, pd + pc, pb + pa
    return (e * f % P, g * h % P, f * g % P, e * h % P)


def _multiply(scalar, point):
    result = (0, 1, 1, 0)
    while scalar > 0:
        if scalar & 1:
            result = _add(result, point)
        point = _add(point, point)
        scalar >>= 1
    return result


def _recover_x(y, sign):
    if y >= P:
        return None
    x2 = (y * y - 1) * _inverse(D * y * y + 1) % P
    if x2 == 0:
        return None if sign else 0
    x = pow(x2, (P + 3) // 8, P)
    if (x * x - x2) % P != 0:
        x = x * SQRT_M1 % P
    if (x * x - x2) % P != 0:
        return None
    if (x & 1) != sign:
        x = P - x
    return x


_BY = 4 * _inverse(5) % P
_BX = _recover_x(_BY, 0)
BASE = (_BX, _BY, 1, _BX * _BY % P)


def _compress(point):
    x, y, z, _ = point
    zi = _inverse(z)
    x, y = x * zi % P, y * zi % P
    return int.to_bytes(y | ((x & 1) << 255), 32, "little")


def _decompress(data):
    if len(data) != 32:
        return None
    y = int.from_bytes(data, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    x = _recover_x(y, sign)
    if x is None:
        return None
    return (x, y, 1, x * y % P)


def _equal(a, b):
    x1, y1, z1, _ = a
    x2, y2, z2, _ = b
    return (x1 * z2 - x2 * z1) % P == 0 and (y1 * z2 - y2 * z1) % P == 0


def _hash_with_file(prefix, path):
    """SHA-512 of prefix followed by the file, read in pieces: archives are large."""
    digest = hashlib.sha512(prefix)
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(CHUNK), b""):
            digest.update(chunk)
    return int.from_bytes(digest.digest(), "little")


def _clamp(data):
    value = int.from_bytes(data[:32], "little")
    value &= (1 << 254) - 8
    value |= 1 << 254
    return value


def secret_from_export(text):
    """(scalar, nonce prefix, public key bytes) from what `generate_keys -x` exports."""
    try:
        raw = base64.b64decode("".join(text.split()), validate=True)
    except ValueError:
        sys.exit("The signing key isn't base64.")
    if len(raw) == 32:
        expanded = hashlib.sha512(raw).digest()
        scalar, prefix = _clamp(expanded), expanded[32:]
        return scalar, prefix, _compress(_multiply(scalar, BASE))
    if len(raw) == 96:
        scalar, prefix, public = _clamp(raw[:32]), raw[32:64], raw[64:]
        if _compress(_multiply(scalar, BASE)) != public:
            sys.exit("The signing key is damaged: its public half doesn't match its secret.")
        return scalar, prefix, public
    sys.exit(f"The signing key has {len(raw)} bytes; Sparkle exports 32 (or 96 in its older form).")


def sign_file(path, scalar, prefix, public):
    r = _hash_with_file(prefix, path) % L
    big_r = _compress(_multiply(r, BASE))
    k = _hash_with_file(big_r + public, path) % L
    s = (r + k * scalar) % L
    return big_r + int.to_bytes(s, 32, "little")


def verify_file(path, signature, public):
    if len(signature) != 64:
        return False
    point_a = _decompress(public)
    point_r = _decompress(signature[:32])
    s = int.from_bytes(signature[32:], "little")
    if point_a is None or point_r is None or s >= L:
        return False
    k = _hash_with_file(signature[:32] + public, path) % L
    return _equal(_multiply(s, BASE), _add(point_r, _multiply(k, point_a)))


def public_key_in(project_yml):
    with open(project_yml, encoding="utf-8") as handle:
        found = re.findall(r"^\s*SUPublicEDKey:\s*([A-Za-z0-9+/=]+)\s*$", handle.read(), re.MULTILINE)
    if len(found) != 1:
        sys.exit(f"{project_yml} must name exactly one SUPublicEDKey; it names {len(found)}.")
    return base64.b64decode(found[0], validate=True)


def main(argv):
    if len(argv) == 4 and argv[1] == "sign":
        archive, project_yml = argv[2], argv[3]
        key = os.environ.get("SPARKLE_KEY", "")
        if not key.strip():
            sys.exit("SPARKLE_KEY is empty.")
        scalar, prefix, public = secret_from_export(key)
        if public != public_key_in(project_yml):
            sys.exit("The signing key doesn't belong to the SUPublicEDKey in project.yml: "
                     "installed copies would refuse this update.")
        signature = sign_file(archive, scalar, prefix, public)
        if not verify_file(archive, signature, public):
            sys.exit("The signature doesn't verify.")
        print(base64.b64encode(signature).decode())
        return 0
    if len(argv) == 5 and argv[1] == "verify":
        archive = argv[2]
        signature = base64.b64decode(argv[3], validate=True)
        public = base64.b64decode(argv[4], validate=True)
        if verify_file(archive, signature, public):
            print("Signature OK.")
            return 0
        print("Signature does NOT verify.", file=sys.stderr)
        return 1
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
