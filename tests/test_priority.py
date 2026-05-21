import pytest
import numpy as np
import pandas as pd
from backend.models.priority import PriorityScorer


class TestPriorityScorer:
    def test_build_model(self):
        scorer = PriorityScorer(input_dim=6)
        model = scorer.build_model()
        assert model.input_shape == (None, 6)
        assert model.output_shape == (None, 1)

    def test_predict(self):
        scorer = PriorityScorer(input_dim=6)
        scorer.build_model()
        X = np.random.randn(5, 6).astype(np.float32)
        scores = scorer.predict(X)
        assert scores.shape == (5,)
        assert all(0 <= s <= 100 for s in scores)

    def test_prepare_features(self):
        df = pd.DataFrame({
            "lat": [19.4],
            "lon": [-99.1],
            "category_encoded": [3],
            "traffic_flow": [0.8],
            "hours_since_report": [24.0],
            "vote_count": [5],
        })
        X = PriorityScorer.prepare_features(df)
        assert X.shape == (1, 6)

    def test_normalize_priority(self):
        scores = np.array([-10, 50, 150])
        normalized = PriorityScorer.normalize_priority(scores)
        assert list(normalized) == [0, 50, 100]

    def test_heuristic_priority(self):
        priority = PriorityScorer.compute_heuristic_priority(
            category="bache", severity=0.8, traffic_flow=0.9,
            hours_since_report=48, vote_count=5
        )
        assert 0 <= priority <= 100
        assert priority > 50
