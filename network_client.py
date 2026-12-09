"""Minimal synchronous client for the NEXUS LAN room/chat server."""
import json
import socket
import threading


class RoomClient:
    def __init__(self, host="127.0.0.1", port=8765, on_message=print):
        self.host, self.port = host, port
        self.on_message = on_message
        self.socket = None
        self.running = False

    def connect(self, nickname, room="lobby"):
        self.socket = socket.create_connection((self.host, self.port), timeout=5)
        self.socket.settimeout(None)
        self.running = True
        threading.Thread(target=self._receive, daemon=True).start()
        self.send({"command": "join", "nickname": nickname, "room": room})

    def send(self, payload):
        if self.socket:
            self.socket.sendall((json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8"))

    def chat(self, message):
        self.send({"command": "chat", "message": message})

    def list_rooms(self):
        self.send({"command": "list"})

    def _receive(self):
        buffer = b""
        while self.running and self.socket:
            try:
                chunk = self.socket.recv(4096)
                if not chunk:
                    break
                buffer += chunk
                while b"\n" in buffer:
                    line, buffer = buffer.split(b"\n", 1)
                    try:
                        self.on_message(json.loads(line.decode("utf-8")))
                    except (UnicodeDecodeError, json.JSONDecodeError):
                        continue
            except OSError:
                break
        self.running = False

    def close(self):
        self.running = False
        if self.socket:
            try:
                self.socket.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            self.socket.close()
            self.socket = None
