import cv2
import numpy as np
from PIL import Image
from pathlib import Path
from typing import List, Union

from backend.config import IMAGE_CONFIG


class ImageProcessor:
    def __init__(self, target_size: tuple = None):
        self.target_size = target_size or IMAGE_CONFIG["target_size"]

    def load_image(self, path: Union[str, Path]) -> np.ndarray:
        path = Path(path)
        if not path.exists():
            raise FileNotFoundError(f"Image not found: {path}")
        img = Image.open(path).convert("RGB")
        return np.array(img)

    def resize(self, image: np.ndarray) -> np.ndarray:
        return np.array(
            Image.fromarray(image).resize(self.target_size, Image.Resampling.LANCZOS)
        )

    def normalize(self, image: np.ndarray) -> np.ndarray:
        return image.astype(np.float32) / 255.0

    def preprocess(self, path: Union[str, Path]) -> np.ndarray:
        img = self.load_image(path)
        img = self.resize(img)
        return self.normalize(img)

    def preprocess_batch(self, paths: List[Union[str, Path]]) -> np.ndarray:
        batch = [self.preprocess(p) for p in paths]
        return np.array(batch)

    def augment(self, image: np.ndarray) -> List[np.ndarray]:
        h, w = image.shape[:2]
        augmented = [image]
        augmented.append(cv2.flip(image, 1))
        augmented.append(cv2.rotate(image, cv2.ROTATE_90_CLOCKWISE))
        augmented.append(cv2.rotate(image, cv2.ROTATE_90_COUNTERCLOCKWISE))
        return augmented

    def compute_grayscale_histogram(self, image: np.ndarray) -> np.ndarray:
        gray = cv2.cvtColor(image, cv2.COLOR_RGB2GRAY)
        hist = cv2.calcHist([gray], [0], None, [256], [0, 256])
        return cv2.normalize(hist, hist).flatten()
