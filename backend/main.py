from pathlib import Path

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles
from fastapi.middleware.cors import CORSMiddleware

from backend.config import SERVER_CONFIG, RAW_DIR
from backend.routes.reports import router as reports_router
from backend.database import reverse_geocode as rg, get_total_reports, get_all_reports

app = FastAPI(
    title="Zenit API",
    description="Urban fault reporting system with ML pipeline",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(reports_router)

images_dir = Path(RAW_DIR)
images_dir.mkdir(parents=True, exist_ok=True)
app.mount("/api/images", StaticFiles(directory=str(images_dir)), name="images")


@app.get("/api/health")
async def health_check():
    return {"status": "ok", "service": "zenit-api"}


@app.get("/api/stats")
async def get_stats():
    reports = get_all_reports(limit=10000)
    total = len(reports)
    total_votes = sum(r.get("vote_count", 0) for r in reports)
    urgent = sum(1 for r in reports if (r.get("priority_score") or 0) >= 70)
    return {
        "total_reports": total,
        "total_votes": total_votes,
        "urgent_reports": urgent,
    }

@app.get("/api/geocode/reverse")
async def reverse_geocode(lat: float, lon: float):
    address = rg(lat, lon)
    return {"address": address}


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "backend.main:app",
        host=SERVER_CONFIG["host"],
        port=SERVER_CONFIG["port"],
        reload=True,
    )
