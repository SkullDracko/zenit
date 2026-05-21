import pytest
import numpy as np
from backend.models.classifier import FaultClassifier


class TestFaultClassifier:
    def test_build_model(self):
        classifier = FaultClassifier(num_classes=10, model_name="efficientnet-b0")
        model = classifier.build_model()
        assert model.input_shape == (None, 224, 224, 3)
        assert model.output_shape == (None, 10)

    def test_predict_shape(self):
        classifier = FaultClassifier(num_classes=10)
        classifier.build_model()
        dummy = np.random.randn(4, 224, 224, 3).astype(np.float32)
        probs = classifier.predict_proba(dummy)
        assert probs.shape == (4, 10)

    def test_predict_class(self):
        classifier = FaultClassifier(num_classes=5)
        classifier.build_model()
        dummy = np.random.randn(2, 224, 224, 3).astype(np.float32)
        classes = classifier.predict_class(dummy)
        assert classes.shape == (2,)
        assert all(0 <= c < 5 for c in classes)

    def test_predict_with_confidence(self):
        classifier = FaultClassifier(num_classes=3)
        classifier.build_model()
        dummy = np.random.randn(1, 224, 224, 3).astype(np.float32)
        results = classifier.predict_with_confidence(dummy)
        assert len(results) == 1
        assert "class" in results[0]
        assert "confidence" in results[0]
        assert 0 <= results[0]["confidence"] <= 1
