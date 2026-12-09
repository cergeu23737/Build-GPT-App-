"""Tiny LAN room/chat server for the NEXUS prototype.

Protocol: one JSON object per line. Commands: join, chat, list.
This is a prototype server, not an internet-facing production service.
"""
import argparse
import asyncio
import json
from collections import defaultdict

rooms = defaultdict(set)
clients = {}


async def send(writer, payload):
    writer.write((json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8"))
    await writer.drain()


async def broadcast(room, payload):
    stale = []
    for writer in tuple(rooms[room]):
        try:
            await send(writer, payload)
        except (ConnectionError, RuntimeError):
            stale.append(writer)
    for writer in stale:
        rooms[room].discard(writer)
        clients.pop(writer, None)


async def handle(reader, writer):
    nickname, room = "Guest", "lobby"
    try:
        await send(writer, {"type": "welcome", "message": "NEXUS LAN server ready"})
        while line := await reader.readline():
            try:
                data = json.loads(line.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                await send(writer, {"type": "error", "message": "Invalid JSON"})
                continue

            command = data.get("command")
            if command == "join":
                nickname = str(data.get("nickname", "Guest"))[:20]
                new_room = str(data.get("room", "lobby"))[:24]
                if writer in rooms[room]:
                    rooms[room].discard(writer)
                    await broadcast(room, {"type": "system", "message": f"{nickname} left"})
                room = new_room or "lobby"
                rooms[room].add(writer)
                clients[writer] = {"nickname": nickname, "room": room}
                await send(writer, {"type": "joined", "room": room, "nickname": nickname})
                await broadcast(room, {"type": "system", "message": f"{nickname} joined"})
            elif command == "chat":
                message = str(data.get("message", "")).strip()[:300]
                if message and writer in rooms[room]:
                    await broadcast(room, {
                        "type": "chat", "nickname": nickname, "message": message
                    })
            elif command == "list":
                await send(writer, {
                    "type": "rooms",
                    "rooms": {name: len(members) for name, members in rooms.items()}
                })
            else:
                await send(writer, {"type": "error", "message": "Unknown command"})
    finally:
        rooms[room].discard(writer)
        clients.pop(writer, None)
        if rooms[room]:
            await broadcast(room, {"type": "system", "message": f"{nickname} left"})
        writer.close()
        try:
            await writer.wait_closed()
        except ConnectionError:
            pass


async def main(host, port):
    server = await asyncio.start_server(handle, host, port)
    addresses = ", ".join(str(sock.getsockname()) for sock in (server.sockets or []))
    print(f"NEXUS LAN server listening on {addresses}")
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="NEXUS local room and chat server")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    try:
        asyncio.run(main(args.host, args.port))
    except KeyboardInterrupt:
        print("\nNEXUS server stopped.")
