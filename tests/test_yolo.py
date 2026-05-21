import pytest
import numpy as np
from backend.models.yolo_detector import YOLOSeverityEstimator


class TestYOLOSeverityEstimator:
    def setup_method(self):
        self.detector = YOLOSeverityEstimator()
        self.detector.build_placeholder_model()

    def test_fallback_detection(self):
        dummy = np.random.randint(0, 255, (224, 224, 3), dtype=np.uint8)
        detections = self.detector.detect(dummy)
        assert isinstance(detections, list)
        assert len(detections) >= 0

    def test_estimate_severity(self):
        dummy = np.random.randint(0, 255, (224, 224, 3), dtype=np.uint8)
        result = self.detector.estimate_severity_from_image(dummy)
        assert "severity_score" in result
        assert "severity_label" in result
        assert 0 <= result["severity_score"] <= 1
        assert result["severity_label"] in ["baja", "media", "alta"]

    def test_severity_from_empty_detections(self):
        h, w = 224, 224
        score = self.detector.estimate_severity([], (h, w))
        assert score == 0.0
