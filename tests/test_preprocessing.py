import pytest
import numpy as np
from backend.preprocessing.image_processing import ImageProcessor
from backend.preprocessing.embeddings import EmbeddingGenerator


class TestImageProcessor:
    def setup_method(self):
        self.processor = ImageProcessor(target_size=(224, 224))

    def test_resize(self):
        dummy = np.random.randint(0, 255, (480, 640, 3), dtype=np.uint8)
        resized = self.processor.resize(dummy)
        assert resized.shape == (224, 224, 3)

    def test_normalize(self):
        dummy = np.random.randint(0, 255, (224, 224, 3), dtype=np.uint8)
        norm = self.processor.normalize(dummy)
        assert norm.min() >= 0.0 and norm.max() <= 1.0
        assert norm.dtype == np.float32

    def test_augment(self):
        dummy = np.random.randint(0, 255, (224, 224, 3), dtype=np.uint8)
        augs = self.processor.augment(dummy)
        assert len(augs) == 4


class TestEmbeddingGenerator:
    def test_generate_embedding_shape(self):
        generator = EmbeddingGenerator()
        dummy = np.random.randint(0, 255, (224, 224, 3), dtype=np.uint8)
        emb = generator.generate_embedding(dummy)
        assert emb.shape == (1280,)
        assert emb.dtype == np.float32
