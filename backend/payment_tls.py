"""Create the local HTTPS identity and the public iPhone installation profile."""

import ipaddress
import plistlib
import ssl
from datetime import UTC, datetime, timedelta
from pathlib import Path
from uuid import uuid4

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID


CERTIFICATE_NAME = "Atelier Paiement - Racine de demonstration"


def create_context(directory: Path, hotspot: ipaddress.IPv4Address) -> ssl.SSLContext:
    directory.mkdir(parents=True, exist_ok=True)
    server_pem = directory / "serveur.pem"
    server_key = directory / "serveur-cle.pem"
    loopback = ipaddress.IPv4Address("127.0.0.1")
    addresses = x509.SubjectAlternativeName([
        x509.DNSName("localhost"),
        *(x509.IPAddress(address) for address in dict.fromkeys((loopback, hotspot))),
    ])
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_3

    try:
        current = x509.load_pem_x509_certificate(server_pem.read_bytes())
        if (current.not_valid_after_utc > datetime.now(UTC) + timedelta(days=1)
                and current.extensions.get_extension_for_class(x509.SubjectAlternativeName).value == addresses
                and all((directory / name).is_file() for name in
                        ("racine-paiement.cer", "racine-paiement.pem", "atelier-paiement.mobileconfig"))):
            context.load_cert_chain(server_pem, server_key)
            return context
    except (OSError, ValueError, x509.ExtensionNotFound):
        pass

    root_name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, CERTIFICATE_NAME)])
    root_key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    leaf_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    now = datetime.now(UTC)
    root = (
        x509.CertificateBuilder()
        .subject_name(root_name)
        .issuer_name(root_name)
        .public_key(root_key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=5))
        .not_valid_after(now + timedelta(days=90))
        .add_extension(x509.BasicConstraints(ca=True, path_length=0), critical=True)
        .add_extension(x509.KeyUsage(False, False, False, False, False, True, True, False, False), critical=True)
        .add_extension(x509.SubjectKeyIdentifier.from_public_key(root_key.public_key()), critical=False)
        .sign(root_key, hashes.SHA256())
    )
    server = (
        x509.CertificateBuilder()
        .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "localhost")]))
        .issuer_name(root_name)
        .public_key(leaf_key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=5))
        .not_valid_after(now + timedelta(days=60))
        .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        .add_extension(x509.KeyUsage(True, False, False, False, False, False, False, False, False), critical=True)
        .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
        .add_extension(addresses, critical=False)
        .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(root_key.public_key()), critical=False)
        .sign(root_key, hashes.SHA256())
    )
    root_der = root.public_bytes(serialization.Encoding.DER)
    (directory / "racine-paiement.cer").write_bytes(root_der)
    (directory / "racine-paiement.pem").write_bytes(root.public_bytes(serialization.Encoding.PEM))
    (directory / "atelier-paiement.mobileconfig").write_bytes(plistlib.dumps({
        "PayloadType": "Configuration",
        "PayloadDisplayName": "Atelier Paiement",
        "PayloadDescription": "Certificat public du simulateur local de paiement.",
        "PayloadIdentifier": "local.atelier-paiement",
        "PayloadUUID": str(uuid4()),
        "PayloadVersion": 1,
        "PayloadContent": [{
            "PayloadType": "com.apple.security.root",
            "PayloadDisplayName": CERTIFICATE_NAME,
            "PayloadIdentifier": "local.atelier-paiement.racine",
            "PayloadUUID": str(uuid4()),
            "PayloadVersion": 1,
            "PayloadCertificateFileName": "racine-paiement.cer",
            "PayloadContent": root_der,
        }],
    }))
    server_pem.write_bytes(server.public_bytes(serialization.Encoding.PEM))
    server_key.write_bytes(leaf_key.private_bytes(
        serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption(),
    ))
    context.load_cert_chain(server_pem, server_key)
    return context
