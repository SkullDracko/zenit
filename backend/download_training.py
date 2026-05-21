"""
Download from Wikimedia Commons only
"""

import sys
import json
import logging
import urllib.request
import urllib.parse
import re
from pathlib import Path

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend.config import DATA_DIR

TRAINING_DIR = DATA_DIR / "training_images"
TRAINING_DIR.mkdir(parents=True, exist_ok=True)

WIKI_API = "https://commons.wikimedia.org/w/api.php"

CATEGORIES = {
    "bache": ["pothole street", "pothole road"],
    "luminaria": ["street light broken", "lamp post damaged"],
    "banqueta": ["damaged sidewalk", "broken sidewalk"],
    "senal": ["damaged road sign", "broken traffic sign"],
    "basura": ["street garbage", "trash pile"],
    "arbol": ["fallen tree street", "fallen tree road"],
    "agua": ["water leak street", "fire hydrant broken"],
    "drenaje": ["manhole open street", "clogged drain"],
    "grafiti": ["graffiti vandalism", "graffiti wall"],
    "otro": ["urban infrastructure damage", "road damage"],
}


def search_wiki_images(query: str, limit: int = 20) -> list:
    """Search Wikimedia Commons for images."""
    params = {
        "action": "query",
        "generator": "search",
        "gsrsearch": f"filetype:bitmap {query}",
        "gsrnamespace": "6",
        "gsrlimit": str(limit),
        "prop": "imageinfo",
        "iiprop": "url|size",
        "iiurlwidth": "800",
        "format": "json",
    }
    url = f"{WIKI_API}?{urllib.parse.urlencode(params)}"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "zenit-training/1.0"})
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = json.loads(resp.read())
            pages = data.get("query", {}).get("pages", {})
            urls = []
            for page in pages.values():
                info = page.get("imageinfo", [{}])[0]
                img_url = info.get("thumburl") or info.get("url")
                width = info.get("width", 0)
                if img_url and width >= 300:
                    urls.append(img_url)
            return urls
    except Exception as e:
        logger.warning(f"Wiki search '{query}' failed: {e}")
        return []


def download_image(url: str, dest: Path) -> bool:
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "zenit-training/1.0"})
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = resp.read()
            if len(data) < 5000:
                return False
            with open(str(dest), "wb") as f:
                f.write(data)
        return True
    except Exception:
        return False


def download_category(category: str, target: int = 60):
    cat_dir = TRAINING_DIR / category
    cat_dir.mkdir(parents=True, exist_ok=True)

    existing = len(list(cat_dir.glob("*.*")))
    if existing >= target:
        return 0

    queries = CATEGORIES.get(category, [])
    logger.info(f"Downloading '{category}'...")

    count = existing
    for query in queries:
        if count >= target:
            break
        urls = search_wiki_images(query, limit=25)
        for url in urls:
            if count >= target:
                break
            dst = cat_dir / f"{category}_{count:04d}.jpg"
            if download_image(url, dst):
                count += 1

    logger.info(f"  '{category}': {count} images")
    return count - existing


def main():
    logger.info("=" * 60)
    logger.info("DOWNLOADING FROM WIKIMEDIA COMMONS")
    logger.info("=" * 60)

    total = 0
    for cat in CATEGORIES:
        total += download_category(cat, target=60)

    logger.info(f"Total: {total} new images")
    for d in sorted(TRAINING_DIR.iterdir()):
        if d.is_dir():
            n = len(list(d.glob("*.*")))
            logger.info(f"  {d.name}: {n}")


if __name__ == "__main__":
    main()
