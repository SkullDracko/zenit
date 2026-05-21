"""
Fast classifier training with MobileNetV2
"""

import sys
import logging
import numpy as np
from pathlib import Path
from PIL import Image, ImageEnhance, ImageFilter

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend.config import MODELS_DIR, RAW_DIR, DATA_DIR
from backend.models.classifier import FaultClassifier
import tensorflow as tf
from tensorflow import keras


def load_training_data():
    training_dir = DATA_DIR / "training_images"
    images = []
    labels = []
    cat_to_idx = {c: i for i, c in enumerate(FaultClassifier.CATEGORIES)}

    for cat_dir in training_dir.iterdir():
        if not cat_dir.is_dir():
            continue
        category = cat_dir.name
        if category not in cat_to_idx:
            continue
        idx = cat_to_idx[category]

        for img_path in cat_dir.glob("*.*"):
            if img_path.suffix.lower() not in {".jpg", ".jpeg", ".png", ".webp", ".bmp"}:
                continue
            try:
                img = Image.open(img_path).convert("RGB").resize((224, 224), Image.Resampling.LANCZOS)
                images.append(np.array(img, dtype=np.float32) / 255.0)
                labels.append(idx)
            except Exception:
                pass

    # Also load original report images
    import sqlite3
    db_path = DATA_DIR / "zenit.db"
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    reports = [dict(r) for r in conn.execute("SELECT id,category FROM reports").fetchall()]
    conn.close()

    for r in reports:
        if r["category"] not in cat_to_idx:
            continue
        d = RAW_DIR / r["id"]
        for f in d.glob("*.jpg"):
            try:
                img = Image.open(f).convert("RGB").resize((224, 224), Image.Resampling.LANCZOS)
                images.append(np.array(img, dtype=np.float32) / 255.0)
                labels.append(cat_to_idx[r["category"]])
            except Exception:
                pass

    return np.array(images), np.array(labels)


def augment_data(images, labels, factor=3):
    aug_images = [images]
    aug_labels = [labels]

    for _ in range(factor):
        batch = []
        for img in images:
            pil = Image.fromarray((img * 255).astype(np.uint8))
            if np.random.random() > 0.5:
                pil = pil.transpose(Image.FLIP_LEFT_RIGHT)
            k = np.random.randint(0, 4)
            if k > 0:
                pil = pil.rotate(k * 90)
            pil = ImageEnhance.Brightness(pil).enhance(np.random.uniform(0.8, 1.2))
            pil = ImageEnhance.Contrast(pil).enhance(np.random.uniform(0.8, 1.2))
            batch.append(np.array(pil, dtype=np.float32) / 255.0)
        aug_images.append(np.array(batch))
        aug_labels.append(labels)

    return np.concatenate(aug_images), np.concatenate(aug_labels)


def main():
    logger.info("=" * 60)
    logger.info("FAST CLASSIFIER TRAINING (MobileNetV2)")
    logger.info("=" * 60)

    images, labels = load_training_data()
    logger.info(f"Total images: {len(images)}")
    unique, counts = np.unique(labels, return_counts=True)
    for idx, count in zip(unique, counts):
        logger.info(f"  {FaultClassifier.CATEGORIES[idx]}: {count}")

    logger.info("Augmenting data (factor=3)...")
    aug_images, aug_labels = augment_data(images, labels, factor=3)
    logger.info(f"Augmented total: {len(aug_images)}")

    idx = np.random.permutation(len(aug_images))
    split = int(0.8 * len(idx))
    tr, va = idx[:split], idx[split:]

    logger.info(f"Train: {len(tr)}, Val: {len(va)}")

    # Use MobileNetV2 instead of EfficientNetB0 (much faster on CPU)
    base = tf.keras.applications.MobileNetV2(
        include_top=False,
        weights="imagenet",
        input_shape=(224, 224, 3),
        pooling="avg",
    )
    base.trainable = False

    inputs = keras.Input(shape=(224, 224, 3))
    x = base(inputs, training=False)
    x = keras.layers.Dropout(0.3)(x)
    x = keras.layers.Dense(256, activation="relu")(x)
    x = keras.layers.Dropout(0.3)(x)
    outputs = keras.layers.Dense(10, activation="softmax")(x)

    model = keras.Model(inputs, outputs, name="fault_classifier_mobilenetv2")
    model.compile(
        optimizer=keras.optimizers.Adam(learning_rate=1e-4),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    logger.info("Training classification head...")
    model.fit(aug_images[tr], aug_labels[tr],
              validation_data=(aug_images[va], aug_labels[va]),
              epochs=15, batch_size=32,
              callbacks=[
                  keras.callbacks.EarlyStopping(patience=5, restore_best_weights=True),
                  keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=3),
              ])

    logger.info("Fine-tuning last 15 layers...")
    for layer in base.layers[-15:]:
        layer.trainable = True
    model.compile(
        optimizer=keras.optimizers.Adam(learning_rate=1e-5),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    model.fit(aug_images[tr], aug_labels[tr],
              validation_data=(aug_images[va], aug_labels[va]),
              epochs=5, batch_size=32,
              callbacks=[
                  keras.callbacks.EarlyStopping(patience=3, restore_best_weights=True),
              ])

    save_path = MODELS_DIR / "classifier_model.keras"
    model.save(str(save_path))
    val_loss, val_acc = model.evaluate(aug_images[va], aug_labels[va], verbose=0)
    logger.info(f"Classifier saved. Val accuracy: {val_acc:.4f}")
    logger.info(f"Saved to: {save_path}")


if __name__ == "__main__":
    main()
