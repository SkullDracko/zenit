import numpy as np
from pathlib import Path
from typing import List
import tensorflow as tf

from backend.config import EMBEDDINGS_DIR


class EmbeddingGenerator:
    def __init__(self, model_url: str = None):
        if model_url:
            import tensorflow_hub as hub
            self.model = hub.load(model_url)
        else:
            self.model = tf.keras.applications.EfficientNetB0(
                include_top=False, weights="imagenet", pooling="avg"
            )
        self.model.trainable = False

    def preprocess_for_model(self, image: np.ndarray):
        img = tf.image.resize(image, (224, 224))
        img = tf.keras.applications.efficientnet.preprocess_input(img)
        return img

    def generate_embedding(self, image: np.ndarray) -> np.ndarray:
        img = self.preprocess_for_model(image)
        img = tf.expand_dims(img, axis=0)
        embedding = self.model(img, training=False)
        return embedding.numpy().flatten()

    def generate_embeddings_batch(self, images: List[np.ndarray]) -> np.ndarray:
        imgs = [self.preprocess_for_model(img) for img in images]
        batch = tf.stack(imgs, axis=0)
        embeddings = self.model(batch, training=False)
        return embeddings.numpy()

    def save_embeddings(self, embeddings: np.ndarray, filename: str = "embeddings.npy"):
        path = Path(EMBEDDINGS_DIR) / filename if isinstance(EMBEDDINGS_DIR, str) else EMBEDDINGS_DIR / filename
        np.save(str(path), embeddings)
        return path

    def load_embeddings(self, filename: str = "embeddings.npy") -> np.ndarray:
        path = Path(EMBEDDINGS_DIR) / filename if isinstance(EMBEDDINGS_DIR, str) else EMBEDDINGS_DIR / filename
        return np.load(str(path))

    def extract_features_for_clustering(self, image: np.ndarray) -> np.ndarray:
        return self.generate_embedding(image)
