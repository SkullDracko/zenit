import os
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent

DATA_DIR = PROJECT_ROOT / "data"
RAW_DIR = DATA_DIR / "raw"
PROCESSED_DIR = DATA_DIR / "processed"
EMBEDDINGS_DIR = DATA_DIR / "embeddings"
MODELS_DIR = PROJECT_ROOT / "models_saved"

RAW_DIR.mkdir(parents=True, exist_ok=True)
PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
EMBEDDINGS_DIR.mkdir(parents=True, exist_ok=True)
MODELS_DIR.mkdir(parents=True, exist_ok=True)

CLUSTERING_CONFIG = {
    "eps_km": 0.05,
    "min_samples": 2,
    "embedding_model": "efficientnet-b0",
}

IMAGE_CONFIG = {
    "target_size": (224, 224),
    "batch_size": 32,
    "max_images_per_report": 3,
}

CLASSIFIER_CONFIG = {
    "model_name": "efficientnet-b0",
    "num_classes": 10,
    "learning_rate": 1e-4,
    "epochs": 50,
    "patience": 7,
    "confidence_threshold": 0.8,
}

PRIORITY_CONFIG = {
    "max_priority": 100,
    "min_priority": 0,
    "input_features": [
        "lat",
        "lon",
        "category_encoded",
        "traffic_flow",
        "hours_since_report",
        "vote_count",
    ],
}

YOLO_CONFIG = {
    "confidence_threshold": 0.5,
    "nms_threshold": 0.4,
    "input_size": 416,
}

PIPELINE_CONFIG = {
    "classifier_model_path": MODELS_DIR / "classifier_model.keras",
    "priority_model_path": MODELS_DIR / "priority_model.keras",
    "cluster_model_path": MODELS_DIR / "cluster_model.pkl",
}

SERVER_CONFIG = {
    "host": "0.0.0.0",
    "port": 8000,
    "upload_dir": RAW_DIR,
}
