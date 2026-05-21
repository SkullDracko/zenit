"""
Download training images from Bing
"""

import sys
import logging
from pathlib import Path

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend.config import DATA_DIR

TRAINING_DIR = DATA_DIR / "training_images"
TRAINING_DIR.mkdir(parents=True, exist_ok=True)

ZENIT_SEARCH_QUERIES = {
    "bache": ["pothole on road", "street pothole damage", "road pothole Mexico"],
    "luminaria": ["broken street light", "street lamp damaged", "luminaria rota calle"],
    "banqueta": ["broken sidewalk", "damaged sidewalk urban", "banqueta rota ciudad"],
    "senal": ["damaged traffic sign", "broken street sign", "senal vial rota"],
    "basura": ["street garbage pile", "urban trash accumulation", "basura calle acumulada"],
    "arbol": ["fallen tree urban", "damaged tree street", "arbol caido ciudad"],
    "agua": ["water leak street", "broken fire hydrant", "fuga agua calle"],
    "drenaje": ["open manhole street", "sewer drain broken", "drenaje abierto calle"],
    "grafiti": ["graffiti wall urban", "street graffiti vandalism", "grafiti pared urbano"],
    "otro": ["urban infrastructure damage", "city infrastructure problem", "infraestructura urbana"],
}


def download_category(category: str, max_images: int = 80):
    from bing_image_downloader import downloader

    cat_dir = TRAINING_DIR / category
    cat_dir.mkdir(parents=True, exist_ok=True)

    existing = len(list(cat_dir.glob("*.*")))
    if existing >= max_images:
        logger.info(f"'{category}': already has {existing} images")
        return 0

    queries = ZENIT_SEARCH_QUERIES.get(category, [])
    if not queries:
        return 0

    needed = max_images - existing
    per_query = max(needed // len(queries), 10)

    logger.info(f"Downloading '{category}' ({needed} images, {len(queries)} queries)")

    total = 0
    for query in queries:
        try:
            downloader.download(
                query,
                limit=per_query,
                output_dir=str(cat_dir.parent),
                adult_filter_off=True,
                force_replace=False,
                timeout=15,
                verbose=False,
            )
            # Move from subfolder to cat_dir
            query_dir = cat_dir.parent / query
            if query_dir.exists():
                for f in query_dir.glob("*.*"):
                    dst = cat_dir / f"{category}_{total:04d}{f.suffix}"
                    if not dst.exists():
                        f.rename(dst)
                        total += 1
                query_dir.rmdir()
        except Exception as e:
            logger.warning(f"Query '{query}' failed: {e}")

    count = len(list(cat_dir.glob("*.*")))
    logger.info(f"'{category}': now has {count} images")
    return total


def main():
    logger.info("=" * 60)
    logger.info("DOWNLOADING TRAINING IMAGES FROM BING")
    logger.info("=" * 60)

    total = 0
    for cat in ZENIT_SEARCH_QUERIES:
        total += download_category(cat, max_images=80)

    logger.info(f"Total downloaded: {total}")
    for d in sorted(TRAINING_DIR.iterdir()):
        if d.is_dir():
            n = len(list(d.glob("*.*")))
            if n > 0:
                logger.info(f"  {d.name}: {n}")


if __name__ == "__main__":
    main()
