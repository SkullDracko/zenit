import pytest
import numpy as np
import pandas as pd
from backend.preprocessing.clustering import ReportClusterer


class TestReportClusterer:
    def setup_method(self):
        self.clusterer = ReportClusterer(eps_km=0.05, min_samples=2)

    def test_fit_dbscan(self):
        n = 10
        embeddings = np.random.randn(n, 1280)
        coords = np.column_stack([
            np.random.uniform(19.0, 19.1, n),
            np.random.uniform(-99.2, -99.1, n),
        ])
        labels = self.clusterer.fit_dbscan(embeddings, coords)
        assert len(labels) == n
        assert labels.dtype == np.int_

    def test_get_cluster_summary(self):
        n = 10
        embeddings = np.random.randn(n, 1280)
        coords = np.column_stack([
            np.random.uniform(19.0, 19.1, n),
            np.random.uniform(-99.2, -99.1, n),
        ])
        self.clusterer.fit_dbscan(embeddings, coords)
        df = pd.DataFrame({
            "report_id": [f"R{i:03d}" for i in range(n)],
            "lat": coords[:, 0],
            "lon": coords[:, 1],
        })
        summary = self.clusterer.get_cluster_summary(df)
        assert "cluster" in summary.columns
        assert "count" in summary.columns
