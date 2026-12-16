"""Sign an APK with APK Signature Scheme v2 (what Android 7+ and modern targetSdk require).

python3 tools/sign_apk.py in-unsigned.apk out.apk export/tofudrift_key.pem

For when the Android SDK's apksigner isn't available. Makes a new RSA key + self-signed
certificate the first time (keep that .pem: an update must be signed with the same key to
install over the old one). Spec: https://source.android.com/docs/security/features/apksigning/v2
"""
import datetime
import hashlib
import os
import struct
import sys

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.x509.oid import NameOID

V2_BLOCK_ID = 0x7109871A
RSA_PKCS1_SHA256 = 0x0103
CHUNK = 1024 * 1024


def lp(b: bytes) -> bytes:
    return struct.pack("<I", len(b)) + b


def load_or_make_key(path):
    if os.path.exists(path):
        data = open(path, "rb").read()
        key = serialization.load_pem_private_key(data, None)
        cert = x509.load_pem_x509_certificate(data[data.index(b"-----BEGIN CERTIFICATE"):])
        return key, cert
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "TofuDrift dev"),
                      x509.NameAttribute(NameOID.ORGANIZATION_NAME, "StoneColdOS")])
    now = datetime.datetime(2026, 1, 1)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number()).not_valid_before(now)
            .not_valid_after(now + datetime.timedelta(days=365 * 30)).sign(key, hashes.SHA256()))
    with open(path, "wb") as f:
        f.write(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                  serialization.NoEncryption()))
        f.write(cert.public_bytes(serialization.Encoding.PEM))
    print("made new signing key", path)
    return key, cert


def chunked_digest(sections):
    digests = []
    for sec in sections:
        for i in range(0, len(sec), CHUNK):
            part = sec[i:i + CHUNK]
            digests.append(hashlib.sha256(b"\xa5" + struct.pack("<I", len(part)) + part).digest())
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(digests)) + b"".join(digests)).digest()


def main(src, dst, keyfile):
    apk = open(src, "rb").read()
    eocd = apk.rfind(b"PK\x05\x06")
    assert eocd >= 0, "no end of central directory"
    cd_size, cd_off = struct.unpack("<II", apk[eocd + 12:eocd + 20])
    assert apk[cd_off - 16:cd_off] != b"APK Sig Block 42", "already signed"
    a, c, e = apk[:cd_off], apk[cd_off:eocd], apk[eocd:]
    # For the digest the EOCD's CD offset must equal the signing block's offset: true as-is.
    digest = chunked_digest([a, c, e])

    key, cert = load_or_make_key(keyfile)
    cert_der = cert.public_bytes(serialization.Encoding.DER)
    pub_der = key.public_key().public_bytes(serialization.Encoding.DER,
                                            serialization.PublicFormat.SubjectPublicKeyInfo)
    digests = lp(lp(struct.pack("<I", RSA_PKCS1_SHA256) + lp(digest)))
    certs = lp(lp(cert_der))
    signed_data = digests + certs + lp(b"")
    sig = key.sign(signed_data, padding.PKCS1v15(), hashes.SHA256())
    signatures = lp(lp(struct.pack("<I", RSA_PKCS1_SHA256) + lp(sig)))
    signer = lp(signed_data) + signatures + lp(pub_der)
    value = lp(lp(signer))

    pair = struct.pack("<Q", 4 + len(value)) + struct.pack("<I", V2_BLOCK_ID) + value
    size = len(pair) + 8 + 16
    block = struct.pack("<Q", size) + pair + struct.pack("<Q", size) + b"APK Sig Block 42"

    new_e = e[:16] + struct.pack("<I", cd_off + len(block)) + e[20:]
    with open(dst, "wb") as f:
        f.write(a + block + c + new_e)
    print("signed", dst, len(a) + len(block) + len(c) + len(new_e), "bytes")


if __name__ == "__main__":
    main(*sys.argv[1:4])
