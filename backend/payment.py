"""HTTPS checkout for simulated purchases on the PC and its local hotspot."""

import argparse
import ipaddress
import os
import socket
from contextlib import ExitStack
from pathlib import Path
from typing import Literal
from uuid import uuid4

import uvicorn
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, ValidationError
from uvicorn.protocols.http.h11_impl import H11Protocol

from .payment_tls import create_context


ROOT = Path(__file__).resolve().parent.parent
PUBLIC = ROOT / "backend" / "payment_web"
TLS_FILES = ROOT / ".dart_tool" / "payment-tls"
DEMO_PRODUCT = {"name": "Le guide du Web", "amount_cents": 2000, "currency": "EUR"}
app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)


class Payment(BaseModel):
    model_config = ConfigDict(extra="forbid")

    carte_demo: Literal["demo_4242", "demo_0002"]


class TlsInfoProtocol(H11Protocol):
    """Attach the negotiated TLS details to every HTTP request on this socket."""

    def connection_made(self, transport):
        super().connection_made(transport)
        ssl_connection = transport.get_extra_info("ssl_object")
        if ssl_connection is None:
            return
        version = ssl_connection.version()
        cipher, _, bits = ssl_connection.cipher()
        application = self.app

        async def attach_tls(scope, receive, send):
            scope["state"]["tls"] = {"version": version, "cipher": cipher, "bits": bits}
            await application(scope, receive, send)

        self.app = attach_tls


@app.middleware("http")
async def security_headers(request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Content-Security-Policy"] = (
        "default-src 'self'; img-src 'self' data:; object-src 'none'; base-uri 'none'; "
        "frame-ancestors 'none'; form-action 'self'"
    )
    return response


def connection_info(request: Request) -> dict:
    tls = getattr(request.state, "tls", None)
    if not tls:
        raise HTTPException(426, "Ouvre le simulateur via son adresse HTTPS.")
    return {**tls, "client_ip": request.client.host if request.client else None}


@app.get("/")
async def checkout():
    return FileResponse(PUBLIC / "index.html")


@app.get("/api/connexion")
async def connection(request: Request):
    return {"tls": connection_info(request), "commande": DEMO_PRODUCT}


@app.post("/api/paiement")
async def payment(request: Request):
    tls = connection_info(request)
    if request.headers.get("content-type", "").split(";")[0].strip() != "application/json":
        raise HTTPException(415, "Sélectionne une carte de démonstration dans le simulateur.")
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > 256:
            raise HTTPException(413, "Requête de démonstration trop longue.")
        body.extend(chunk)
    try:
        payload = Payment.model_validate_json(body)
    except ValidationError:
        raise HTTPException(422, "Seules les cartes de démonstration sont acceptées.") from None

    approved = payload.carte_demo == "demo_4242"
    return {
        "statut": "accepte" if approved else "refuse",
        "reference": f"DEMO-{uuid4().hex[:10].upper()}" if approved else None,
        "commande": DEMO_PRODUCT,
        "tls": tls,
    }


app.mount("/assets", StaticFiles(directory=PUBLIC), name="assets")


def main():
    parser = argparse.ArgumentParser(description="Lancer la simulation de paiement HTTPS.")
    parser.add_argument("--infos", action="store_true")
    parser.add_argument("--port", type=int, default=8443, choices=range(1, 65536), metavar="PORT")
    arguments = parser.parse_args()
    try:
        hotspot = ipaddress.IPv4Address(os.getenv("CONNECTER_HOTSPOT_IP", "192.168.137.1"))
        if hotspot.is_unspecified or hotspot.is_multicast or hotspot.is_link_local:
            raise ValueError
    except ValueError:
        parser.error("CONNECTER_HOTSPOT_IP doit être l'adresse IPv4 du point d'accès du PC.")

    port = arguments.port
    with ExitStack() as stack:
        bind_port = 0 if arguments.infos else port
        listeners = []
        hotspot_active = False
        try:
            listeners.append(stack.enter_context(socket.create_server(("127.0.0.1", bind_port))))
        except OSError as error:
            if not arguments.infos:
                parser.exit(1, f"Impossible d'ouvrir le port {port} sur le PC : {error}\n")
        if not hotspot.is_loopback:
            try:
                listeners.append(stack.enter_context(socket.create_server((str(hotspot), bind_port))))
                hotspot_active = True
            except OSError as error:
                print(f"Point d'accès indisponible sur {hotspot}:{port} ({error}).", flush=True)

        print("\n=== Atelier Paiement • Simulation locale ===", flush=True)
        print(f"PC        https://localhost:{port}/", flush=True)
        print(f"iPhone    https://{hotspot}:{port}/", flush=True)
        if not hotspot_active:
            print("Active le point d'accès Windows avant de relancer pour l'iPhone.", flush=True)
        print(f"Certificat public PC : {TLS_FILES / 'racine-paiement.cer'}", flush=True)
        print(f"Profil public iPhone : {TLS_FILES / 'atelier-paiement.mobileconfig'}", flush=True)
        print("L'adresse IP de chaque navigateur apparaît lors de sa connexion.", flush=True)
        if arguments.infos:
            return

        config = uvicorn.Config(app, http=TlsInfoProtocol, ws="none", proxy_headers=False)
        config.load()
        config.ssl = create_context(TLS_FILES, hotspot)
        uvicorn.Server(config).run(sockets=listeners)


if __name__ == "__main__":
    main()
