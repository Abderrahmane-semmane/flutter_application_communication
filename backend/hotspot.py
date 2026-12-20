"""Expose la version Web et le serveur de messagerie sur le point d’accès."""

import argparse
import asyncio
from contextlib import suppress
from ipaddress import IPv4Address
from pathlib import Path

import uvicorn
from fastapi import FastAPI
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.staticfiles import StaticFiles


WEB_BUILD = Path(__file__).resolve().parents[1] / "build" / "web"
API_PORT = 8000
WEB_PORT = 8765


class WebFiles(StaticFiles):
    async def get_response(self, path, scope):
        response = await super().get_response(path, scope)
        if path == "." or path.endswith((".html", ".js", ".json")):
            response.headers["Cache-Control"] = "no-cache"
        return response


def web_app():
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    app.add_middleware(GZipMiddleware, minimum_size=1024, compresslevel=4)
    app.mount("/", WebFiles(directory=WEB_BUILD, html=True))
    return app


async def copy_stream(source: asyncio.StreamReader, target: asyncio.StreamWriter):
    while data := await source.read(64 * 1024):
        target.write(data)
        await target.drain()
    if target.can_write_eof():
        target.write_eof()


async def relay(client_reader: asyncio.StreamReader, client_writer: asyncio.StreamWriter):
    try:
        api_reader, api_writer = await asyncio.open_connection("127.0.0.1", API_PORT)
        try:
            async with asyncio.TaskGroup() as tasks:
                tasks.create_task(copy_stream(client_reader, api_writer))
                tasks.create_task(copy_stream(api_reader, client_writer))
        except* OSError:
            pass
        finally:
            api_writer.close()
            with suppress(OSError):
                await api_writer.wait_closed()
    except OSError:
        pass
    finally:
        client_writer.close()
        with suppress(OSError):
            await client_writer.wait_closed()


async def serve(address: str):
    web = uvicorn.Server(uvicorn.Config(
        web_app(), host=address, port=WEB_PORT, ws="none", log_level="warning",
    ))
    async with await asyncio.start_server(relay, address, API_PORT):
        print(f"Ouvre http://{address}:{WEB_PORT}/ sur le téléphone.", flush=True)
        await web.serve()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("address", type=IPv4Address, help="Adresse IPv4 du PC sur le point d’accès")
    address = parser.parse_args().address
    if not address.is_private or address.is_unspecified:
        parser.error("Saisis l’adresse IPv4 locale du point d’accès.")
    if not (WEB_BUILD / "index.html").is_file():
        parser.error("Compile d’abord l’application avec flutter build web --no-web-resources-cdn.")

    try:
        asyncio.run(serve(str(address)))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
