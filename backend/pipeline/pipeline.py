import pandas as pd
import numpy as np
from pathlib import Path
from typing import Optional
import logging

from backend.config import PIPELINE_CONFIG
from backend.preprocessing import ImageProcessor, EmbeddingGenerator, ReportClusterer
from backend.models import FaultClassifier, PriorityScorer, YOLOSeverityEstimator

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class ZenitPipeline:
    def __init__(self):
        self.image_processor = ImageProcessor()
        self._embedding_gen = None
        self.clusterer = ReportClusterer()
        self.classifier = FaultClassifier()
        self.priority_scorer = PriorityScorer()
        self.yolo = YOLOSeverityEstimator()
        self._load_models()

    @property
    def embedding_gen(self):
        if self._embedding_gen is None:
            self._embedding_gen = EmbeddingGenerator()
        return self._embedding_gen

    def _load_models(self):
        classifier_path = PIPELINE_CONFIG["classifier_model_path"]
        priority_path = PIPELINE_CONFIG["priority_model_path"]
        cluster_path = PIPELINE_CONFIG["cluster_model_path"]

        if classifier_path.exists():
            self.classifier.load(classifier_path)
            logger.info(f"Classifier loaded from {classifier_path}")
        else:
            logger.warning(f"No saved classifier found at {classifier_path}")

        if priority_path.exists():
            self.priority_scorer.load(priority_path)
            logger.info(f"Priority model loaded from {priority_path}")
        else:
            logger.warning(f"No saved priority model at {priority_path}")

        if cluster_path.exists():
            self.clusterer.load_model(cluster_path)
            logger.info(f"Cluster model loaded from {cluster_path}")
        else:
            logger.warning(f"No saved cluster model at {cluster_path}")

    def _deduplicate_reports(
        self, df: pd.DataFrame, image_base: Path
    ) -> pd.DataFrame:
        logger.info("Generating embeddings for deduplication...")
        embeddings = []
        valid_indices = []
        for idx, row in df.iterrows():
            report_folder = image_base / str(row["report_id"])
            images = sorted(report_folder.glob("*"))
            image_paths = [p for p in images if p.suffix in {".jpg", ".jpeg", ".png"}]
            if not image_paths:
                continue
            first_img = self.image_processor.load_image(image_paths[0])
            emb = self.embedding_gen.generate_embedding(first_img)
            embeddings.append(emb)
            valid_indices.append(idx)

        if not embeddings:
            raise ValueError("No valid images found for clustering")

        embeddings_arr = np.array(embeddings)
        coords = df.loc[valid_indices, ["lat", "lon"]].values

        logger.info("Running DBSCAN clustering...")
        self.clusterer.fit_dbscan(embeddings_arr, coords)
        summary = self.clusterer.get_cluster_summary(df.loc[valid_indices])

        df["cluster"] = -1
        df.loc[valid_indices, "cluster"] = self.clusterer.labels_
        df["is_duplicate"] = df["cluster"].apply(lambda c: c != -1)

        n_duplicates = (df["is_duplicate"]).sum()
        n_unique = len(df) - n_duplicates
        logger.info(
            f"Clustering done: {n_unique} unique faults, "
            f"{n_duplicates} duplicates merged"
        )
        return df

    def _classify_reports(
        self, df: pd.DataFrame, image_base: Path
    ) -> pd.DataFrame:
        logger.info("Classifying fault types...")
        unique_reports = df[~df["is_duplicate"]].copy()
        if unique_reports.empty:
            logger.warning("No unique reports to classify")
            return df

        image_paths = []
        valid_indices = []
        for idx, row in unique_reports.iterrows():
            report_folder = image_base / str(row["report_id"])
            images = sorted(report_folder.glob("*"))
            image_paths_list = [str(p) for p in images if p.suffix in {".jpg", ".jpeg", ".png"}]
            if image_paths_list:
                image_paths.append(image_paths_list[0])
                valid_indices.append(idx)

        if not image_paths:
            return df

        images = self.image_processor.preprocess_batch(image_paths)
        results = self.classifier.predict_with_confidence(images)

        for idx, result in zip(valid_indices, results):
            if result["confidence"] >= PIPELINE_CONFIG.get("confidence_threshold", 0.8):
                df.at[idx, "predicted_category"] = result["class_name"]
                df.at[idx, "predicted_confidence"] = result["confidence"]
            else:
                df.at[idx, "predicted_category"] = "no_detectado"
                df.at[idx, "predicted_confidence"] = result["confidence"]

        logger.info(f"Classified {len(valid_indices)} reports")
        return df

    def _score_priorities(self, df: pd.DataFrame) -> pd.DataFrame:
        logger.info("Scoring priorities...")
        try:
            X = PriorityScorer.prepare_features(df)
            scores = self.priority_scorer.predict(X)
            df["priority_score"] = PriorityScorer.normalize_priority(scores)
        except Exception as e:
            logger.error(f"Priority scoring failed: {e}")
            df["priority_score"] = 50.0
        return df

    def _estimate_severity(self, df: pd.DataFrame, image_base: Path) -> pd.DataFrame:
        logger.info("Estimating severity with YOLO...")
        for idx, row in df.iterrows():
            report_folder = image_base / str(row["report_id"])
            images = sorted(report_folder.glob("*"))
            image_paths = [str(p) for p in images if p.suffix in {".jpg", ".jpeg", ".png"}]
            if image_paths:
                img = self.image_processor.load_image(image_paths[0])
                severity_info = self.yolo.estimate_severity_from_image(img)
                df.at[idx, "severity_score"] = severity_info["severity_score"]
                df.at[idx, "severity_label"] = severity_info["severity_label"]
        return df

    def run(
        self,
        reports_csv: Path,
        image_base: Path,
        run_clustering: bool = True,
        run_classification: bool = True,
        run_prioritization: bool = True,
        run_severity: bool = True,
    ) -> pd.DataFrame:
        logger.info(f"Loading reports from {reports_csv}")
        df = pd.read_csv(reports_csv)

        if run_clustering:
            df = self._deduplicate_reports(df, image_base)
        else:
            df["is_duplicate"] = False
            df["cluster"] = -1

        if run_severity:
            df = self._estimate_severity(df, image_base)
        else:
            df["severity_score"] = 0.5
            df["severity_label"] = "media"

        if run_classification:
            df = self._classify_reports(df, image_base)
        else:
            df["predicted_category"] = "no_detectado"
            df["predicted_confidence"] = 0.0

        if run_prioritization:
            df = self._score_priorities(df)
        else:
            df["priority_score"] = 50.0

        df = df.sort_values("priority_score", ascending=False).reset_index(drop=True)
        logger.info("Pipeline complete")
        return df

    def process_single_report(self, image_path: Path, metadata: dict) -> dict:
        img = self.image_processor.load_image(image_path)
        img_preprocessed = self.image_processor.resize(img)
        img_preprocessed = self.image_processor.normalize(img_preprocessed)

        if self.classifier.model is not None:
            class_results = self.classifier.predict_with_confidence(
                np.expand_dims(img_preprocessed, axis=0)
            )[0]
        else:
            category = metadata.get("category", "otro")
            class_results = {
                "class": 0,
                "class_name": category,
                "confidence": 0.0,
                "probabilities": [],
            }

        severity_info = self.yolo.estimate_severity_from_image(img)

        priority = PriorityScorer.compute_heuristic_priority(
            category=class_results["class_name"],
            severity=severity_info["severity_score"],
            traffic_flow=metadata.get("traffic_flow", 0.5),
            hours_since_report=metadata.get("hours_since_report", 0),
            vote_count=metadata.get("vote_count", 0),
        )

        return {
            "classification": class_results,
            "severity": severity_info,
            "priority_score": priority,
            "metadata": metadata,
        }
