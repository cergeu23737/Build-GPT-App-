# NEXUS — AI Models Progress Experiment

**Project for the demonstration “How far have AI models progressed?!”**

NEXUS is an experimental, local-first 3D multiplayer sandbox prototype written in Python. The goal is to grow it in public, documenting what AI-assisted development can and cannot deliver.

## Current prototype

- 3D obstacle-course (obby) scene built with Panda3D.
- Third-person movement, jumping and checkpoints.
- Dynamic platforms: moving platforms and timed disappearing platforms.
- Local profile storage with SQLite.
- A small LAN room/chat server using Python's standard library.
- Windows packaging workflow (EXE).

## Planned

- Arena game mode.
- In-game level creator.
- Room browser and player presence.
- Android APK packaging and touch controls.
- More robust multiplayer synchronization.

> This is an evolving prototype. Android APK and full multiplayer are planned, not claimed as completed.

## Run from source

Python 3.10+ is recommended.

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate
# Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
python main.py
```

On first launch, a local `Player` profile is created automatically and stored in `nexus_data/nexus.db`. The prototype uses a default nickname so the windowed EXE does not wait for hidden console input.

## LAN room server

Start the server on the host computer:

```bash
python server.py --host 0.0.0.0 --port 8765
```

Clients on the same Wi-Fi/LAN can connect using the host's local IP. The protocol is newline-delimited JSON; see `network_client.py`.

## Controls

- WASD: move
- Space: jump
- Escape: quit

## Project structure

- `main.py` — 3D game and obby prototype
- `profiles.py` — local profile database
- `server.py` — LAN rooms and chat server
- `network_client.py` — simple TCP client
- `.github/workflows/build-windows.yml` — Windows EXE build

## AI development experiment

Each milestone should be committed separately. The project intentionally distinguishes implemented features from planned features so the demonstration is honest and reproducible.
