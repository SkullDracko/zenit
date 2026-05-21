import uuid
import shutil
import logging
import threading
from pathlib import Path
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, UploadFile, File, Form, HTTPException, Header
from pydantic import BaseModel

from backend.config import RAW_DIR, DATA_DIR
from backend.database import (
    create_report as db_create_report,
    get_report_by_id,
    get_all_reports,
    get_total_reports,
    vote_report as db_vote_report,
    add_comment as db_add_comment,
    get_comments as db_get_comments,
    update_report_status as db_update_status,
    update_report_pipeline as db_update_report,
    find_duplicate_reports,
    deduplicate_reports as db_deduplicate,
    get_pending_review_reports,
    moderate_report,
    get_moderation_stats,
)

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/reports", tags=["reports"])

_pipeline = None
_pipeline_failed = False
_retrain_counter = 0
RETRAIN_THRESHOLD = 10

def _get_pipeline():
    global _pipeline, _pipeline_failed
    if _pipeline_failed:
        return None
    if _pipeline is None:
        try:
            from backend.pipeline import ZenitPipeline
            _pipeline = ZenitPipeline()
            logger.info("ML pipeline initialized")
        except Exception as e:
            logger.warning(f"ML pipeline unavailable: {e}")
            _pipeline_failed = True
    return _pipeline


def _check_auto_retrain():
    global _retrain_counter, _pipeline
    _retrain_counter += 1
    if _retrain_counter >= RETRAIN_THRESHOLD:
        _retrain_counter = 0
        logger.info("Auto-retraining triggered")
        try:
            import subprocess, sys
            project_root = str(Path(__file__).resolve().parent.parent.parent)
            result = subprocess.run(
                [sys.executable, "backend/retrain_classifier.py"],
                capture_output=True, text=True, timeout=600,
                cwd=project_root,
                env={**dict(__import__("os").environ), "PYTHONPATH": project_root},
            )
            if result.returncode == 0:
                _pipeline = None  # Force reload of model
                logger.info("Auto-retraining completed, model reloaded")
            else:
                logger.warning(f"Auto-retraining failed: {result.stderr[-500:]}")
        except Exception as e:
            logger.warning(f"Auto-retraining error: {e}")


class ReportResponse(BaseModel):
    id: str
    category: str
    lat: float
    lon: float
    predicted_category: Optional[str] = None
    priority_score: Optional[float] = None
    severity_label: Optional[str] = None
    created_at: str
    image_url: str
    vote_count: int = 0
    description: str = ""
    location_name: str = ""
    traffic_flow: float = 0.5
    status: str = "pendiente"


class ReportListResponse(BaseModel):
    reports: list[ReportResponse]
    total: int


class CommentResponse(BaseModel):
    id: int
    report_id: str
    author: str
    content: str
    created_at: str


class CommentInput(BaseModel):
    content: str
    author: str = "Anónimo"


class VoteInput(BaseModel):
    value: int  # 1 = upvote, -1 = downvote


@router.post("", response_model=ReportResponse)
async def create_report(
    image: UploadFile = File(...),
    category: str = Form(...),
    lat: float = Form(...),
    lon: float = Form(...),
    traffic_flow: float = Form(0.5),
    description: str = Form(""),
    location_name: str = Form(""),
    x_device_id: str = Header("anonymous"),
):
    duplicates = find_duplicate_reports(lat, lon, category)
    if duplicates:
        raise HTTPException(
            status_code=409,
            detail={
                "message": "Ya existe un reporte similar cerca",
                "duplicates": [
                    {
                        "id": d["id"],
                        "distance": d["distance"],
                        "created_at": d["created_at"],
                        "image_url": d["image_url"],
                    }
                    for d in duplicates[:3]
                ],
            },
        )

    report_id = str(uuid.uuid4())
    timestamp = datetime.utcnow()

    report_dir = RAW_DIR / report_id
    report_dir.mkdir(parents=True, exist_ok=True)

    ext = Path(image.filename).suffix if image.filename else ".jpg"
    image_path = report_dir / f"photo{ext}"
    with open(str(image_path), "wb") as f:
        shutil.copyfileobj(image.file, f)

    metadata = {
        "report_id": report_id,
        "lat": lat,
        "lon": lon,
        "category": category,
        "traffic_flow": traffic_flow,
        "hours_since_report": 0,
        "vote_count": 0,
        "timestamp": timestamp.isoformat(),
    }

    report_data = {
        "id": report_id,
        "category": category,
        "lat": lat,
        "lon": lon,
        "predicted_category": category,
        "priority_score": 50.0,
        "severity_label": "media",
        "image_url": f"/api/images/{report_id}/photo{ext}",
        "description": description,
        "location_name": location_name,
        "traffic_flow": traffic_flow,
        "status": "pending_review",
    }

    db_create_report(report_data)

    def _run_pipeline():
        try:
            pipeline = _get_pipeline()
            if pipeline is not None:
                result = pipeline.process_single_report(image_path, metadata)
                predicted = result["classification"]["class_name"]
                priority = result["priority_score"]
                severity = result["severity"]["severity_label"]
                db_update_report(report_id, predicted, priority, severity)
                logger.info(f"Pipeline completed for report {report_id}")

                # Save image to training folder for continuous learning
                training_dir = DATA_DIR / "training_images" / category
                training_dir.mkdir(parents=True, exist_ok=True)
                import shutil as sh
                img_count = len(list(training_dir.glob("*.*")))
                dst = training_dir / f"{category}_{img_count:04d}{ext}"
                sh.copy2(str(image_path), str(dst))
                logger.info(f"Saved training image: {dst}")

                # Auto-retrain every 10 new reports
                _check_auto_retrain()
            else:
                logger.info(f"Pipeline unavailable for report {report_id}")
        except Exception as e:
            logger.warning(f"Pipeline error for report {report_id}: {e}")

    thread = threading.Thread(target=_run_pipeline, daemon=True)
    thread.start()

    return await get_report_detail(report_id)


@router.post("/deduplicate")
async def deduplicate():
    removed = db_deduplicate()
    return {"removed": removed, "message": f"Se eliminaron {removed} reportes duplicados"}


@router.get("", response_model=ReportListResponse)
async def list_reports(
    limit: int = 100,
    offset: int = 0,
    category: Optional[str] = None,
    min_priority: Optional[float] = None,
):
    reports = get_all_reports(limit=limit, offset=offset, category=category, min_priority=min_priority)
    total = get_total_reports()
    return ReportListResponse(reports=[ReportResponse(**r) for r in reports], total=total)


@router.get("/{report_id}", response_model=ReportResponse)
async def get_report_detail(report_id: str):
    report = get_report_by_id(report_id)
    if report is None:
        raise HTTPException(status_code=404, detail="Report not found")
    return ReportResponse(**report)


@router.post("/{report_id}/vote", response_model=ReportResponse)
async def vote(report_id: str, vote_data: VoteInput, x_device_id: str = Header("anonymous")):
    if vote_data.value not in (-1, 1):
        raise HTTPException(status_code=400, detail="Value must be 1 or -1")
    report = db_vote_report(report_id, x_device_id, vote_data.value)
    if report is None:
        raise HTTPException(status_code=404, detail="Report not found")
    return ReportResponse(**report)


@router.get("/{report_id}/comments", response_model=list[CommentResponse])
async def list_comments(report_id: str):
    return db_get_comments(report_id)


@router.post("/{report_id}/comments", response_model=CommentResponse)
async def add_comment(report_id: str, comment: CommentInput, x_device_id: str = Header("anonymous")):
    if get_report_by_id(report_id) is None:
        raise HTTPException(status_code=404, detail="Report not found")
    result = db_add_comment(report_id, comment.content, comment.author)
    return CommentResponse(**result)


class StatusInput(BaseModel):
    status: str


@router.patch("/{report_id}/status", response_model=ReportResponse)
async def update_status(report_id: str, status_input: StatusInput):
    report = db_update_status(report_id, status_input.status)
    if report is None:
        raise HTTPException(status_code=404, detail="Report not found")
    return ReportResponse(**report)


@router.post("/classify")
async def classify_image(image: UploadFile = File(...)):
    """Classify an image and return predicted category."""
    try:
        import tempfile
        import numpy as np
        from PIL import Image as PILImage
        from backend.preprocessing.image_processing import ImageProcessor

        pipeline = _get_pipeline()
        if pipeline is None or pipeline.classifier.model is None:
            return {"category": None, "confidence": 0.0, "error": "Model not available on this server"}

        with tempfile.NamedTemporaryFile(suffix=".jpg", delete=False) as tmp:
            shutil.copyfileobj(image.file, tmp)
            tmp_path = Path(tmp.name)

        processor = ImageProcessor()
        img = processor.preprocess(tmp_path)
        img_batch = np.expand_dims(img, axis=0)
        results = pipeline.classifier.predict_with_confidence(img_batch)
        tmp_path.unlink()

        if results:
            r = results[0]
            return {
                "category": r["class_name"],
                "confidence": round(r["confidence"], 4),
                "probabilities": {
                    pipeline.classifier.CATEGORIES[i]: round(float(p), 4)
                    for i, p in enumerate(r["probabilities"])
                },
            }
        return {"category": None, "confidence": 0.0}
    except Exception as e:
        logger.warning(f"Classification error: {e}")
        return {"category": None, "confidence": 0.0, "error": str(e)}


@router.post("/retrain")
async def retrain_model():
    """Trigger model retraining with current training images."""
    import subprocess
    import sys

    try:
        result = subprocess.run(
            [sys.executable, "backend/retrain_classifier.py"],
            capture_output=True,
            text=True,
            timeout=600,
            cwd=str(Path(__file__).resolve().parent.parent.parent),
            env={**dict(__import__("os").environ), "PYTHONPATH": str(Path(__file__).resolve().parent.parent.parent)},
        )
        return {
            "status": "completed",
            "stdout": result.stdout[-2000:] if result.stdout else "",
            "stderr": result.stderr[-1000:] if result.stderr else "",
        }
    except subprocess.TimeoutExpired:
        return {"status": "timeout", "message": "Training took too long"}
    except Exception as e:
        return {"status": "error", "message": str(e)}


@router.get("/moderation/pending")
async def get_pending_moderation():
    """Get reports pending moderation."""
    reports = get_pending_review_reports()
    return {"reports": reports, "count": len(reports)}


@router.get("/moderation/stats")
async def get_moderation_statistics():
    """Get moderation statistics."""
    return get_moderation_stats()


class ModerationInput(BaseModel):
    action: str  # "approve" or "reject"
    reason: str = ""


@router.post("/{report_id}/moderate")
async def moderate_report_endpoint(report_id: str, mod_input: ModerationInput):
    """Moderate a report (approve or reject)."""
    if get_report_by_id(report_id) is None:
        raise HTTPException(status_code=404, detail="Report not found")
    try:
        report = moderate_report(report_id, mod_input.action, mod_input.reason)
        return ReportResponse(**report)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
