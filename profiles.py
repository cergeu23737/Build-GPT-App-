"""Local NEXUS profiles backed by SQLite. No cloud account is required."""
from pathlib import Path
import sqlite3

DATA_DIR = Path("nexus_data")
DB_PATH = DATA_DIR / "nexus.db"


def _connect():
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(DB_PATH)
    connection.execute(
        "CREATE TABLE IF NOT EXISTS profiles "
        "(nickname TEXT PRIMARY KEY, created_at TEXT DEFAULT CURRENT_TIMESTAMP)"
    )
    return connection


def create_or_load_profile(nickname: str) -> str:
    nickname = " ".join(nickname.strip().split())[:20]
    if not nickname:
        nickname = "Player"
    with _connect() as db:
        db.execute("INSERT OR IGNORE INTO profiles(nickname) VALUES (?)", (nickname,))
    return nickname


def list_profiles():
    with _connect() as db:
        return [row[0] for row in db.execute(
            "SELECT nickname FROM profiles ORDER BY created_at"
        )]
