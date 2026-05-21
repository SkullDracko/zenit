import numpy as np
import pandas as pd
from sklearn.cluster import DBSCAN, KMeans
from sklearn.preprocessing import StandardScaler
from sklearn.metrics import silhouette_score
from pathlib import Path
from typing import Optional
import joblib

from backend.config import CLUSTERING_CONFIG, MODELS_DIR


class ReportClusterer:
    def __init__(self, eps_km: float = None, min_samples: int = None):
        self.eps_km = eps_km or CLUSTERING_CONFIG["eps_km"]
        self.min_samples = min_samples or CLUSTERING_CONFIG["min_samples"]
        self.scaler = StandardScaler()
        self.model = None
        self.labels_ = None

    def _combine_features(
        self,
        embeddings: np.ndarray,
        coordinates: np.ndarray,
        embedding_weight: float = 1.0,
        coord_weight: float = 5.0,
    ) -> np.ndarray:
        coords_scaled = self.scaler.fit_transform(coordinates)
        combined = np.hstack(
            [embeddings * embedding_weight, coords_scaled * coord_weight]
        )
        return combined

    def fit_dbscan(
        self,
        embeddings: np.ndarray,
        coordinates: np.ndarray,
    ) -> np.ndarray:
        X = self._combine_features(embeddings, coordinates)
        self.model = DBSCAN(
            eps=self.eps_km * 0.1,
            min_samples=self.min_samples,
            metric="euclidean",
        ).fit(X)
        self.labels_ = self.model.labels_
        return self.labels_

    def fit_kmeans(
        self,
        embeddings: np.ndarray,
        coordinates: np.ndarray,
        n_clusters: int,
    ) -> np.ndarray:
        X = self._combine_features(embeddings, coordinates)
        self.model = KMeans(n_clusters=n_clusters, random_state=42, n_init="auto")
        self.labels_ = self.model.fit_predict(X)
        return self.labels_

    def find_optimal_clusters(
        self, embeddings: np.ndarray, coordinates: np.ndarray, max_k: int = 20
    ) -> int:
        X = self._combine_features(embeddings, coordinates)
        best_k = 2
        best_score = -1
        for k in range(2, min(max_k + 1, len(X))):
            km = KMeans(n_clusters=k, random_state=42, n_init="auto")
            labels = km.fit_predict(X)
            if len(set(labels)) > 1:
                score = silhouette_score(X, labels)
                if score > best_score:
                    best_score = score
                    best_k = k
        return best_k

    def get_cluster_summary(self, df: pd.DataFrame) -> pd.DataFrame:
        if self.labels_ is None:
            raise ValueError("Must fit clustering first")
        df = df.copy()
        df["cluster"] = self.labels_
        summary = (
            df.groupby("cluster")
            .agg(
                count=("cluster", "size"),
                avg_lat=("lat", "mean"),
                avg_lon=("lon", "mean"),
                report_ids=("report_id", list),
            )
            .reset_index()
        )
        summary["is_noise"] = summary["cluster"] == -1
        return summary

    def save_model(self, path: Path = None):
        path = path or MODELS_DIR / "cluster_model.pkl"
        joblib.dump(
            {"model": self.model, "scaler": self.scaler, "labels": self.labels_}, path
        )

    def load_model(self, path: Path = None):
        path = path or MODELS_DIR / "cluster_model.pkl"
        if path.exists():
            data = joblib.load(path)
            self.model = data["model"]
            self.scaler = data["scaler"]
            self.labels_ = data["labels"]
