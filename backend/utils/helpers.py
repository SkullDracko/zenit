import numpy as np
import pandas as pd
import tensorflow as tf
from pathlib import Path
from typing import List, Optional, Union, Tuple
from math import radians, sin, cos, sqrt, atan2


def haversine_distance(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    R = 6371.0
    dlat = radians(lat2 - lat1)
    dlon = radians(lon2 - lon1)
    a = sin(dlat / 2) ** 2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlon / 2) ** 2
    c = 2 * atan2(sqrt(a), sqrt(1 - a))
    return R * c


def load_report_csv(path: Union[str, Path]) -> pd.DataFrame:
    df = pd.read_csv(path)
    required_cols = {"report_id", "lat", "lon", "category", "timestamp"}
    missing = required_cols - set(df.columns)
    if missing:
        raise ValueError(f"CSV missing columns: {missing}")
    df["timestamp"] = pd.to_datetime(df["timestamp"])
    now = pd.Timestamp.now()
    df["hours_since_report"] = (now - df["timestamp"]).dt.total_seconds() / 3600
    return df


def load_images_for_reports(
    df: pd.DataFrame, image_base_path: Union[str, Path]
) -> pd.DataFrame:
    image_base = Path(image_base_path)
    for idx, row in df.iterrows():
        report_folder = image_base / str(row["report_id"])
        images = sorted(report_folder.glob("*"))
        df.at[idx, "image_paths"] = [
            str(p) for p in images if p.suffix in {".jpg", ".jpeg", ".png"}
        ]
    return df


def create_tf_dataset(
    image_paths: List[str],
    labels: np.ndarray,
    target_size: Tuple[int, int] = (224, 224),
    batch_size: int = 32,
    shuffle: bool = True,
):
    def load_and_preprocess(path: str, label: int):
        img = tf.io.read_file(path)
        img = tf.image.decode_jpeg(img, channels=3)
        img = tf.image.resize(img, target_size)
        img = tf.keras.applications.efficientnet.preprocess_input(img)
        return img, label

    paths_ds = tf.data.Dataset.from_tensor_slices(image_paths)
    labels_ds = tf.data.Dataset.from_tensor_slices(labels)
    ds = tf.data.Dataset.zip((paths_ds, labels_ds))
    ds = ds.map(
        lambda p, l: load_and_preprocess(p, l),
        num_parallel_calls=tf.data.AUTOTUNE,
    )
    if shuffle:
        ds = ds.shuffle(buffer_size=1000)
    ds = ds.batch(batch_size).prefetch(tf.data.AUTOTUNE)
    return ds


def encode_category(category: str) -> int:
    categories = [
        "bache", "luminaria", "banqueta", "senal",
        "basura", "arbol", "agua", "drenaje", "grafiti", "otro",
    ]
    try:
        return categories.index(category.lower())
    except ValueError:
        return len(categories) - 1
