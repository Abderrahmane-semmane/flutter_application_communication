"""Serveur local de ClipSync. Les messages sont relayés sans être enregistrés."""

import asyncio
import json
import os
import re
import secrets
import sqlite3
from contextlib import asynccontextmanager, closing, suppress
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path

import bcrypt
from fastapi import Depends, FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import OAuth2PasswordRequestForm
from jose import JWTError, jwt
from pydantic import BaseModel

SECRET_KEY = os.environ.get("SECRET_KEY") or secrets.token_urlsafe(48)
DB_PATH = Path(os.environ.get("CLIPSYNC_DB", Path(__file__).with_name("accounts.sqlite3")))
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_CIPHERTEXT = ((MAX_IMAGE_BYTES + 1 + 28 + 2) // 3) * 4
USERNAME = re.compile(r"[\w.-]{3,32}")
B64 = re.compile(r"[A-Za-z0-9+/]+={0,2}")


@asynccontextmanager
async def lifespan(_app: FastAPI):
    with closing(sqlite3.connect(DB_PATH)) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS accounts (username TEXT PRIMARY KEY, hash BLOB NOT NULL)")
    yield


app = FastAPI(title="connecter-a-l'aise", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_methods=["GET", "POST"],
    allow_headers=["Content-Type"],
)


@dataclass
class Client:
    socket: WebSocket
    username: str
    public_key: str
    session: str
    outgoing: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(maxsize=16))
    writer: asyncio.Task | None = None

    def profile(self):
        return {"username": self.username, "public_key": self.public_key, "session": self.session}

    def enqueue(self, message, receipt=None):
        try:
            self.outgoing.put_nowait((message, receipt))
            return True
        except asyncio.QueueFull:
            if self.writer:
                self.writer.cancel()
            return False


clients: dict[str, Client] = {}


class RegisterRequest(BaseModel):
    username: str
    password: str


@app.get("/")
async def home():
    return {"status": "ClipSync Secure", "connected_users": len({peer.username for peer in clients.values()})}


def token_response(username: str):
    expires = datetime.now(timezone.utc) + timedelta(hours=24)
    return {
        "access_token": jwt.encode({"sub": username, "exp": expires}, SECRET_KEY, algorithm="HS256"),
        "token_type": "bearer",
    }


def contact_names():
    with closing(sqlite3.connect(DB_PATH)) as db:
        return [username for username, in db.execute("SELECT username FROM accounts")]


@app.post("/register")
def register(req: RegisterRequest):
    if not USERNAME.fullmatch(req.username):
        raise HTTPException(400, "Utilisez 3 à 32 lettres, chiffres, points, tirets ou underscores.")
    password = req.password.encode()
    if len(req.password) < 8 or len(password) > 72:
        raise HTTPException(400, "Le mot de passe doit compter au moins 8 caractères et au plus 72 octets.")
    hashed = bcrypt.hashpw(password, bcrypt.gensalt())
    try:
        with closing(sqlite3.connect(DB_PATH)) as db, db:
            db.execute("INSERT INTO accounts VALUES (?, ?)", (req.username, hashed))
    except sqlite3.IntegrityError:
        raise HTTPException(409, "Nom d’utilisateur déjà pris") from None
    return {"message": "Compte créé", **token_response(req.username)}


@app.post("/login")
def login(form: OAuth2PasswordRequestForm = Depends()):
    with closing(sqlite3.connect(DB_PATH)) as db:
        account = db.execute("SELECT hash FROM accounts WHERE username = ?", (form.username,)).fetchone()
    password = form.password.encode()
    if not account or len(password) > 72 or not bcrypt.checkpw(password, account[0]):
        raise HTTPException(401, "Identifiants invalides")
    return token_response(form.username)


async def receive(ws: WebSocket):
    raw = await ws.receive_text()
    if len(raw) <= MAX_CIPHERTEXT + 2048:
        with suppress(ValueError):
            message = json.loads(raw)
            if isinstance(message, dict):
                return message
    raise WebSocketDisconnect(1008)


async def write_messages(client: Client):
    while True:
        message, receipt = await client.outgoing.get()
        sent = False
        try:
            await asyncio.wait_for(client.socket.send_json(message), timeout=8)
            sent = True
        finally:
            if receipt is not None and not receipt.done():
                receipt.set_result(sent)


def announce(username: str, event: dict):
    for peer in clients.values():
        if peer.username != username:
            peer.enqueue(event)


async def relay(client: Client, message: dict):
    recipient_name = message.get("to")
    session = message.get("to_session")
    message_id = message.get("id")
    key = message.get("encrypted_session_key")
    data = message.get("data")
    if (
        message.get("type") != "message"
        or not isinstance(message_id, str) or not 1 <= len(message_id) <= 40
        or not isinstance(recipient_name, str) or recipient_name == client.username
        or not isinstance(session, str) or len(session) > 40
        or not isinstance(key, str) or len(key) != 344 or not B64.fullmatch(key)
        or not isinstance(data, str) or not 40 <= len(data) <= MAX_CIPHERTEXT
    ):
        raise WebSocketDisconnect(1008)

    recipient = clients.get(session)
    delivered = False
    if recipient and recipient.username == recipient_name:
        receipt = asyncio.get_running_loop().create_future()
        if recipient.enqueue({
            "type": "message", "from": client.username, "id": message_id,
            "encrypted_session_key": key, "data": data,
        }, receipt):
            with suppress(TimeoutError):
                delivered = await asyncio.wait_for(receipt, timeout=8)
    client.enqueue({"type": "message_ack", "id": message_id, "relayed": delivered})


async def read_messages(client: Client):
    while True:
        await relay(client, await receive(client.socket))


@app.websocket("/ws")
async def websocket_endpoint(ws: WebSocket):
    try:
        claims = jwt.decode(ws.query_params.get("token", ""), SECRET_KEY, algorithms=["HS256"])
        username = claims["sub"]
    except (JWTError, KeyError):
        await ws.accept()
        await ws.close(4001)
        return

    await ws.accept()
    client = None
    tasks = set()
    close_code = 1000
    try:
        registration = await asyncio.wait_for(receive(ws), timeout=15)
        key = registration.get("public_key")
        if registration.get("type") != "register_key" or not isinstance(key, str) or not 1 <= len(key) <= 1024:
            raise WebSocketDisconnect(1008)
        contacts = await asyncio.to_thread(contact_names)
        client = Client(ws, username, key, secrets.token_urlsafe(16))
        client.enqueue({
            "type": "welcome",
            "contacts": [name for name in contacts if name != username],
            "users": [peer.profile() for peer in clients.values() if peer.username != username],
        })
        clients[client.session] = client
        client.writer = asyncio.create_task(write_messages(client))
        tasks = {client.writer, asyncio.create_task(read_messages(client))}
        announce(username, {"type": "user_joined", **client.profile()})

        completed, _ = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        for task in completed:
            if not task.cancelled():
                task.result()
    except WebSocketDisconnect as exc:
        close_code = 1008 if exc.code == 1008 else 1000
    except TimeoutError:
        close_code = 1008
    except (RuntimeError, OSError):
        close_code = 1011
    finally:
        if client:
            clients.pop(client.session, None)
            remaining = any(peer.username == username for peer in clients.values())
            announce(username, {
                "type": "device_left" if remaining else "user_left",
                "username": username, "session": client.session,
            })
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        if client:
            while not client.outgoing.empty():
                _, receipt = client.outgoing.get_nowait()
                if receipt is not None and not receipt.done():
                    receipt.set_result(False)
        with suppress(RuntimeError, OSError, WebSocketDisconnect):
            await ws.close(close_code)


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host="0.0.0.0", port=8000, log_level="warning")
