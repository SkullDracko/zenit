import math
import sqlite3
import json
from datetime import datetime, timedelta
from pathlib import Path
from typing import Optional, List
from contextlib import contextmanager

from backend.config import DATA_DIR

DB_PATH = DATA_DIR / "zenit.db"


def get_connection():
    conn = sqlite3.connect(str(DB_PATH))
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA foreign_keys=ON")
    return conn


def init_db():
    conn = get_connection()
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS reports (
            id TEXT PRIMARY KEY,
            category TEXT NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            predicted_category TEXT,
            priority_score REAL DEFAULT 50.0,
            severity_label TEXT DEFAULT 'media',
            image_url TEXT,
            description TEXT DEFAULT '',
            location_name TEXT DEFAULT '',
            vote_count INTEGER DEFAULT 0,
            traffic_flow REAL DEFAULT 0.5,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS votes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            report_id TEXT NOT NULL,
            device_id TEXT NOT NULL,
            value INTEGER NOT NULL CHECK(value IN (-1, 1)),
            created_at TEXT NOT NULL,
            UNIQUE(report_id, device_id),
            FOREIGN KEY (report_id) REFERENCES reports(id)
        );

        CREATE TABLE IF NOT EXISTS comments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            report_id TEXT NOT NULL,
            author TEXT DEFAULT 'Anónimo',
            content TEXT NOT NULL,
            created_at TEXT NOT NULL,
            FOREIGN KEY (report_id) REFERENCES reports(id)
        );
    """)
    try:
        conn.execute("ALTER TABLE reports ADD COLUMN location_name TEXT DEFAULT ''")
    except sqlite3.OperationalError:
        pass
    try:
        conn.execute("ALTER TABLE reports ADD COLUMN status TEXT DEFAULT 'pendiente'")
    except sqlite3.OperationalError:
        pass
    conn.commit()
    conn.close()


@contextmanager
def get_db():
    conn = get_connection()
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def reverse_geocode(lat: float, lon: float) -> str:
    try:
        from geopy.geocoders import Nominatim
        geolocator = Nominatim(user_agent="zenit_app")
        location = geolocator.reverse(f"{lat}, {lon}", timeout=5)
        if location and location.address:
            parts = location.address.split(",")
            return ",".join(parts[:3]).strip()
    except Exception:
        pass
    return ""


def _haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    R = 6371000
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = math.sin(dlat / 2) ** 2 + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def find_duplicate_reports(lat: float, lon: float, category: str, max_distance: float = 100.0, max_days: int = 7) -> List[dict]:
    cutoff = (datetime.utcnow() - timedelta(days=max_days)).isoformat()
    with get_db() as conn:
        rows = conn.execute(
            "SELECT * FROM reports WHERE category = ? AND created_at >= ? ORDER BY created_at DESC",
            (category, cutoff),
        ).fetchall()
    nearby = []
    for row in rows:
        r = _row_to_dict(row)
        dist = _haversine(lat, lon, r["lat"], r["lon"])
        if dist <= max_distance:
            r["distance"] = round(dist, 1)
            nearby.append(r)
    return nearby


def deduplicate_reports(max_distance: float = 100.0, max_days: int = 365) -> int:
    cutoff = (datetime.utcnow() - timedelta(days=max_days)).isoformat()
    with get_db() as conn:
        rows = conn.execute(
            "SELECT * FROM reports WHERE created_at >= ? ORDER BY category, created_at DESC",
            (cutoff,),
        ).fetchall()
        reports = [_row_to_dict(r) for r in rows]

    by_category: dict[str, list] = {}
    for r in reports:
        by_category.setdefault(r["category"], []).append(r)

    to_remove: list[str] = []
    for cat, group in by_category.items():
        for i in range(len(group)):
            for j in range(i + 1, len(group)):
                a, b = group[i], group[j]
                dist = _haversine(a["lat"], a["lon"], b["lat"], b["lon"])
                if dist <= max_distance:
                    older = a if a["created_at"] < b["created_at"] else b
                    if older["id"] not in to_remove:
                        to_remove.append(older["id"])

    if not to_remove:
        return 0

    with get_db() as conn:
        placeholders = ",".join("?" for _ in to_remove)
        conn.execute(f"DELETE FROM votes WHERE report_id IN ({placeholders})", to_remove)
        conn.execute(f"DELETE FROM comments WHERE report_id IN ({placeholders})", to_remove)
        conn.execute(f"DELETE FROM reports WHERE id IN ({placeholders})", to_remove)

    from pathlib import Path
    from backend.config import RAW_DIR
    for rid in to_remove:
        folder = RAW_DIR / rid
        if folder.exists():
            import shutil
            shutil.rmtree(str(folder))

    return len(to_remove)


def create_report(report_data: dict) -> dict:
    location_name = report_data.get("location_name", "")
    if not location_name:
        location_name = reverse_geocode(
            report_data["lat"], report_data["lon"]
        )

    with get_db() as conn:
        now = datetime.utcnow().isoformat()
        conn.execute(
            """INSERT INTO reports (id, category, lat, lon, predicted_category,
               priority_score, severity_label, image_url, description,
               location_name, traffic_flow, created_at, updated_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (
                report_data["id"],
                report_data["category"],
                report_data["lat"],
                report_data["lon"],
                report_data.get("predicted_category", report_data["category"]),
                report_data.get("priority_score", 50.0),
                report_data.get("severity_label", "media"),
                report_data.get("image_url", ""),
                report_data.get("description", ""),
                location_name,
                report_data.get("traffic_flow", 0.5),
                now,
                now,
            ),
        )
    return get_report_by_id(report_data["id"])


def get_report_by_id(report_id: str) -> Optional[dict]:
    with get_db() as conn:
        row = conn.execute(
            "SELECT * FROM reports WHERE id = ?", (report_id,)
        ).fetchone()
        if row is None:
            return None
        return _row_to_dict(row)


def get_all_reports(
    limit: int = 100, offset: int = 0, category: str = None, min_priority: float = None
) -> List[dict]:
    with get_db() as conn:
        query = "SELECT * FROM reports"
        params = []
        conditions = []
        if category:
            conditions.append("category = ?")
            params.append(category)
        if min_priority is not None:
            conditions.append("priority_score >= ?")
            params.append(min_priority)
        if conditions:
            query += " WHERE " + " AND ".join(conditions)
        query += " ORDER BY priority_score DESC, created_at DESC LIMIT ? OFFSET ?"
        params.extend([limit, offset])
        rows = conn.execute(query, params).fetchall()
        return [_row_to_dict(r) for r in rows]


def get_total_reports() -> int:
    with get_db() as conn:
        return conn.execute("SELECT COUNT(*) FROM reports").fetchone()[0]


def vote_report(report_id: str, device_id: str, value: int) -> Optional[dict]:
    with get_db() as conn:
        existing = conn.execute(
            "SELECT value FROM votes WHERE report_id = ? AND device_id = ?",
            (report_id, device_id),
        ).fetchone()

        now = datetime.utcnow().isoformat()
        if existing:
            old_value = existing["value"]
            if old_value == value:
                conn.execute(
                    "DELETE FROM votes WHERE report_id = ? AND device_id = ?",
                    (report_id, device_id),
                )
                conn.execute(
                    "UPDATE reports SET vote_count = vote_count - ?, updated_at = ? WHERE id = ?",
                    (old_value, now, report_id),
                )
            else:
                conn.execute(
                    "UPDATE votes SET value = ?, created_at = ? WHERE report_id = ? AND device_id = ?",
                    (value, now, report_id, device_id),
                )
                conn.execute(
                    "UPDATE reports SET vote_count = vote_count + ?, updated_at = ? WHERE id = ?",
                    (value * 2, now, report_id),
                )
        else:
            conn.execute(
                "INSERT INTO votes (report_id, device_id, value, created_at) VALUES (?, ?, ?, ?)",
                (report_id, device_id, value, now),
            )
            conn.execute(
                "UPDATE reports SET vote_count = vote_count + ?, updated_at = ? WHERE id = ?",
                (value, now, report_id),
            )

    return get_report_by_id(report_id)


def add_comment(report_id: str, content: str, author: str = "Anónimo") -> Optional[dict]:
    with get_db() as conn:
        now = datetime.utcnow().isoformat()
        cursor = conn.execute(
            "INSERT INTO comments (report_id, author, content, created_at) VALUES (?, ?, ?, ?)",
            (report_id, author, content, now),
        )
        comment = {
            "id": cursor.lastrowid,
            "report_id": report_id,
            "author": author,
            "content": content,
            "created_at": now,
        }
        return comment


def get_comments(report_id: str) -> List[dict]:
    with get_db() as conn:
        rows = conn.execute(
            "SELECT * FROM comments WHERE report_id = ? ORDER BY created_at DESC",
            (report_id,),
        ).fetchall()
        return [dict(r) for r in rows]


def update_report_pipeline(
    report_id: str, predicted_category: str, priority_score: float, severity_label: str
) -> None:
    with get_db() as conn:
        now = datetime.utcnow().isoformat()
        conn.execute(
            """UPDATE reports SET predicted_category = ?, priority_score = ?,
               severity_label = ?, updated_at = ? WHERE id = ?""",
            (predicted_category, priority_score, severity_label, now, report_id),
        )


def update_report_status(report_id: str, status: str) -> Optional[dict]:
    valid = {"pendiente", "en_proceso", "resuelto", "pending_review", "approved", "rejected"}
    if status not in valid:
        raise ValueError(f"Status must be one of {valid}")
    with get_db() as conn:
        now = datetime.utcnow().isoformat()
        conn.execute(
            "UPDATE reports SET status = ?, updated_at = ? WHERE id = ?",
            (status, now, report_id),
        )
    return get_report_by_id(report_id)


def get_pending_review_reports(limit: int = 50) -> list:
    with get_db() as conn:
        rows = conn.execute(
            "SELECT * FROM reports WHERE status = 'pending_review' ORDER BY created_at DESC LIMIT ?",
            (limit,),
        ).fetchall()
        return [_row_to_dict(r) for r in rows]


def moderate_report(report_id: str, action: str, reason: str = "") -> Optional[dict]:
    valid_actions = {"approve", "reject"}
    if action not in valid_actions:
        raise ValueError(f"Action must be one of {valid_actions}")
    status = "approved" if action == "approve" else "rejected"
    with get_db() as conn:
        now = datetime.utcnow().isoformat()
        conn.execute(
            "UPDATE reports SET status = ?, updated_at = ? WHERE id = ?",
            (status, now, report_id),
        )
        if reason:
            conn.execute(
                "UPDATE reports SET description = description || ' [Moderado: ' || ? || ']' WHERE id = ?",
                (reason, report_id),
            )
    return get_report_by_id(report_id)


def get_moderation_stats() -> dict:
    with get_db() as conn:
        pending = conn.execute("SELECT COUNT(*) FROM reports WHERE status = 'pending_review'").fetchone()[0]
        approved = conn.execute("SELECT COUNT(*) FROM reports WHERE status = 'approved'").fetchone()[0]
        rejected = conn.execute("SELECT COUNT(*) FROM reports WHERE status = 'rejected'").fetchone()[0]
        total = conn.execute("SELECT COUNT(*) FROM reports").fetchone()[0]
        return {
            "pending_review": pending,
            "approved": approved,
            "rejected": rejected,
            "total": total,
        }


def _row_to_dict(row: sqlite3.Row) -> dict:
    return dict(row)


init_db()
try:
    n = deduplicate_reports()
    if n > 0:
        import logging
        logging.getLogger(__name__).info(f"Cleaned up {n} duplicate reports on startup")
except Exception:
    pass
