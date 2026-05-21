"""
Zenit Model Training Script
============================
Trains the fault classifier and priority scorer using available data.

Usage:
    cd C:/Users/DELL/AppData/Local/Temp/opencode/zenit
    set PYTHONPATH=.; python backend/train_models.py
"""

import sys
import logging
import numpy as np
import pandas as pd
from pathlib import Path
from PIL import Image

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

# Add project root to path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend.config import MODELS_DIR, RAW_DIR, DATA_DIR
from backend.preprocessing.image_processing import ImageProcessor
from backend.models.classifier import FaultClassifier
from backend.models.priority import PriorityScorer

import tensorflow as tf
from tensorflow import keras


def load_data_from_db():
    """Load report data from SQLite database."""
    import sqlite3
    db_path = DATA_DIR / "zenit.db"
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    rows = conn.execute("""
        SELECT id, category, lat, lon, priority_score, severity_label,
               vote_count, traffic_flow, status
        FROM reports
    """).fetchall()
    conn.close()
    return [dict(r) for r in rows]


def prepare_classifier_data(reports):
    """Prepare image paths and labels for classifier training."""
    processor = ImageProcessor()
    images = []
    labels = []
    valid_categories = FaultClassifier.CATEGORIES
    cat_to_idx = {c: i for i, c in enumerate(valid_categories)}

    for report in reports:
        category = report["category"]
        if category not in cat_to_idx:
            continue

        report_dir = RAW_DIR / report["id"]
        image_files = sorted(report_dir.glob("*.jpg")) + sorted(report_dir.glob("*.jpeg")) + sorted(report_dir.glob("*.png"))

        if not image_files:
            continue

        img_path = image_files[0]
        try:
            img = processor.preprocess(img_path)
            images.append(img)
            labels.append(cat_to_idx[category])
        except Exception as e:
            logger.warning(f"Failed to load {img_path}: {e}")

    return np.array(images), np.array(labels)


def augment_data(images, labels, factor=20):
    """Aggressive data augmentation for small datasets."""
    augmented_images = [images]
    augmented_labels = [labels]

    for _ in range(factor):
        aug_batch = []
        for img in images:
            img_uint8 = (img * 255).astype(np.uint8)
            aug = img_uint8.copy()

            # Random horizontal flip
            if np.random.random() > 0.5:
                aug = np.fliplr(aug)

            # Random vertical flip
            if np.random.random() > 0.5:
                aug = np.flipud(aug)

            # Random rotation (0, 90, 180, 270)
            k = np.random.randint(0, 4)
            aug = np.rot90(aug, k)

            # Random brightness
            brightness = np.random.uniform(0.7, 1.3)
            aug = np.clip(aug * brightness, 0, 255).astype(np.uint8)

            # Random contrast
            contrast = np.random.uniform(0.7, 1.3)
            mean = aug.mean()
            aug = np.clip((aug - mean) * contrast + mean, 0, 255).astype(np.uint8)

            # Random noise
            if np.random.random() > 0.5:
                noise = np.random.normal(0, 10, aug.shape).astype(np.uint8)
                aug = np.clip(aug.astype(np.int16) + noise, 0, 255).astype(np.uint8)

            # Random crop and resize back
            if np.random.random() > 0.5:
                h, w = aug.shape[:2]
                crop_h = int(h * np.random.uniform(0.8, 1.0))
                crop_w = int(w * np.random.uniform(0.8, 1.0))
                start_h = np.random.randint(0, h - crop_h + 1)
                start_w = np.random.randint(0, w - crop_w + 1)
                aug = aug[start_h:start_h+crop_h, start_w:start_w+crop_w]
                aug = np.array(Image.fromarray(aug).resize((224, 224), Image.Resampling.LANCZOS))

            aug_batch.append(aug.astype(np.float32) / 255.0)

        augmented_images.append(np.array(aug_batch))
        augmented_labels.append(labels)

    return np.concatenate(augmented_images), np.concatenate(augmented_labels)


def generate_synthetic_priority_data(n_samples=1000):
    """Generate synthetic training data for priority scorer using the heuristic."""
    np.random.seed(42)

    categories = FaultClassifier.CATEGORIES
    urgent_cats = ["bache", "agua", "luminaria"]

    data = []
    for _ in range(n_samples):
        cat = np.random.choice(categories)
        lat = np.random.uniform(19.0, 20.0)
        lon = np.random.uniform(-99.5, -98.5)
        traffic_flow = np.random.uniform(0, 1)
        hours_since_report = np.random.uniform(0, 168)  # up to 7 days
        vote_count = np.random.randint(-10, 50)

        # Severity simulation
        if cat in ["bache", "agua", "drenaje"]:
            severity = np.random.uniform(0.3, 1.0)
        elif cat in ["luminaria", "banqueta", "senal"]:
            severity = np.random.uniform(0.2, 0.8)
        else:
            severity = np.random.uniform(0.1, 0.6)

        priority = PriorityScorer.compute_heuristic_priority(
            category=cat,
            severity=severity,
            traffic_flow=traffic_flow,
            hours_since_report=hours_since_report,
            vote_count=vote_count,
        )

        cat_idx = categories.index(cat)
        data.append({
            "lat": lat,
            "lon": lon,
            "category_encoded": cat_idx,
            "traffic_flow": traffic_flow,
            "hours_since_report": hours_since_report,
            "vote_count": vote_count,
            "priority_score": priority,
        })

    return pd.DataFrame(data)


def train_classifier():
    """Train the fault classifier with transfer learning + augmentation."""
    logger.info("=" * 60)
    logger.info("TRAINING FAULT CLASSIFIER (EfficientNet-B0)")
    logger.info("=" * 60)

    # Load data
    reports = load_data_from_db()
    logger.info(f"Loaded {len(reports)} reports from database")

    images, labels = prepare_classifier_data(reports)
    logger.info(f"Prepared {len(images)} images across {len(set(labels))} categories")

    if len(images) == 0:
        logger.error("No training images found. Aborting classifier training.")
        return False

    # Show distribution
    unique, counts = np.unique(labels, return_counts=True)
    for cat_idx, count in zip(unique, counts):
        logger.info(f"  {FaultClassifier.CATEGORIES[cat_idx]}: {count} images")

    # Augment
    logger.info(f"Augmenting data (factor=25)...")
    aug_images, aug_labels = augment_data(images, labels, factor=25)
    logger.info(f"Total augmented samples: {len(aug_images)}")

    # Split
    indices = np.random.permutation(len(aug_images))
    split = int(0.8 * len(indices))
    train_idx, val_idx = indices[:split], indices[split:]

    train_images, train_labels = aug_images[train_idx], aug_labels[train_idx]
    val_images, val_labels = aug_images[val_idx], aug_labels[val_idx]

    logger.info(f"Train: {len(train_images)}, Val: {len(val_images)}")

    # Build model
    classifier = FaultClassifier()
    model = classifier.build_model()
    model.summary(print_fn=logger.info)

    # Train with frozen base
    logger.info("Training classification head (base frozen)...")
    history = classifier.train(
        train_ds=(train_images, train_labels),
        val_ds=(val_images, val_labels),
        epochs=30,
        callbacks=[
            keras.callbacks.EarlyStopping(patience=8, restore_best_weights=True),
            keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=4),
        ],
    )

    # Fine-tune: unfreeze last 20 layers
    logger.info("Fine-tuning last 20 layers of base...")
    classifier.unfreeze_fine_tune(layers_to_unfreeze=20)
    history_ft = classifier.model.fit(
        train_images, train_labels,
        validation_data=(val_images, val_labels),
        epochs=15,
        callbacks=[
            keras.callbacks.EarlyStopping(patience=5, restore_best_weights=True),
            keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=3),
        ],
    )

    # Save
    save_path = MODELS_DIR / "classifier_model.keras"
    classifier.save(save_path)
    logger.info(f"Classifier saved to {save_path}")

    # Evaluate
    val_loss, val_acc = classifier.model.evaluate(val_images, val_labels, verbose=0)
    logger.info(f"Final validation accuracy: {val_acc:.4f}")

    return True


def train_priority_scorer():
    """Train the priority scorer with synthetic data from heuristic."""
    logger.info("=" * 60)
    logger.info("TRAINING PRIORITY SCORER")
    logger.info("=" * 60)

    # Generate synthetic training data
    df = generate_synthetic_priority_data(n_samples=2000)
    logger.info(f"Generated {len(df)} synthetic training samples")

    # Prepare features
    X = df[["lat", "lon", "category_encoded", "traffic_flow",
            "hours_since_report", "vote_count"]].values.astype(np.float32)
    y = (df["priority_score"].values / 100.0).astype(np.float32)  # Normalize to 0-1

    # Split
    indices = np.random.permutation(len(X))
    split = int(0.8 * len(indices))
    train_idx, val_idx = indices[:split], indices[split:]

    X_train, y_train = X[train_idx], y[train_idx]
    X_val, y_val = X[val_idx], y[val_idx]

    logger.info(f"Train: {len(X_train)}, Val: {len(X_val)}")

    # Build and train
    scorer = PriorityScorer(input_dim=6)
    model = scorer.build_model()
    model.summary(print_fn=logger.info)

    history = scorer.train(X_train, y_train, X_val, y_val, epochs=50, batch_size=32)

    # Save
    save_path = MODELS_DIR / "priority_model.keras"
    scorer.save(save_path)
    logger.info(f"Priority scorer saved to {save_path}")

    # Evaluate
    val_loss, val_mae = scorer.model.evaluate(X_val, y_val, verbose=0)
    logger.info(f"Final validation MAE: {val_mae:.4f} (in 0-1 scale, x100 for priority)")

    return True


def main():
    logger.info("Starting Zenit model training...")
    logger.info(f"Models will be saved to: {MODELS_DIR}")

    # Ensure models directory exists
    MODELS_DIR.mkdir(parents=True, exist_ok=True)

    # Train classifier
    classifier_ok = train_classifier()

    # Train priority scorer
    priority_ok = train_priority_scorer()

    # Summary
    logger.info("=" * 60)
    logger.info("TRAINING COMPLETE")
    logger.info("=" * 60)
    logger.info(f"Classifier: {'OK' if classifier_ok else 'FAILED'}")
    logger.info(f"Priority Scorer: {'OK' if priority_ok else 'FAILED'}")

    # List saved models
    for f in MODELS_DIR.glob("*.keras"):
        logger.info(f"  Saved: {f.name} ({f.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
