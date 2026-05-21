import numpy as np
import pandas as pd
from pathlib import Path
from typing import Optional, List
from tensorflow import keras

from backend.config import PRIORITY_CONFIG, MODELS_DIR


class PriorityScorer:
    def __init__(self, input_dim: int = None):
        self.input_dim = input_dim or len(PRIORITY_CONFIG["input_features"])
        self.model = None

    def build_model(self):
        inputs = keras.Input(shape=(self.input_dim,), name="priority_input")
        x = keras.layers.Dense(128, activation="relu", name="dense_1")(inputs)
        x = keras.layers.BatchNormalization()(x)
        x = keras.layers.Dropout(0.2)(x)
        x = keras.layers.Dense(64, activation="relu", name="dense_2")(x)
        x = keras.layers.BatchNormalization()(x)
        x = keras.layers.Dropout(0.2)(x)
        x = keras.layers.Dense(32, activation="relu", name="dense_3")(x)
        outputs = keras.layers.Dense(
            1, activation="sigmoid", name="priority_output"
        )(x)

        model = keras.Model(inputs, outputs, name="priority_scorer")
        model.compile(
            optimizer=keras.optimizers.Adam(learning_rate=1e-3),
            loss="mse",
            metrics=["mae"],
        )
        self.model = model
        return model

    def train(
        self,
        X_train: np.ndarray,
        y_train: np.ndarray,
        X_val: np.ndarray,
        y_val: np.ndarray,
        epochs: int = 100,
        batch_size: int = 32,
    ):
        if self.model is None:
            self.build_model()

        callbacks = [
            keras.callbacks.EarlyStopping(patience=10, restore_best_weights=True),
            keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=5),
        ]

        return self.model.fit(
            X_train, y_train,
            validation_data=(X_val, y_val),
            epochs=epochs,
            batch_size=batch_size,
            callbacks=callbacks,
        )

    def predict(self, X: np.ndarray) -> np.ndarray:
        raw = self.model.predict(X, verbose=0).flatten()
        return raw * PRIORITY_CONFIG["max_priority"]

    def save(self, path: Path = None):
        path = path or MODELS_DIR / "priority_model.keras"
        self.model.save(str(path))

    def load(self, path: Path = None):
        path = path or MODELS_DIR / "priority_model.keras"
        if path.exists():
            self.model = keras.models.load_model(str(path))

    @staticmethod
    def prepare_features(df: pd.DataFrame) -> np.ndarray:
        features = PRIORITY_CONFIG["input_features"]
        missing = [f for f in features if f not in df.columns]
        if missing:
            raise ValueError(f"Missing columns: {missing}")
        X = df[features].values.astype(np.float32)
        return X

    @staticmethod
    def normalize_priority(score: np.ndarray) -> np.ndarray:
        return np.clip(score, 0, PRIORITY_CONFIG["max_priority"])

    @staticmethod
    def compute_heuristic_priority(
        category: str,
        severity: float = 0.5,
        traffic_flow: float = 0.5,
        hours_since_report: float = 0,
        vote_count: int = 0,
    ) -> float:
        urgent_categories = ["bache", "agua", "luminaria"]
        base = 50.0
        if category in urgent_categories:
            base += 20
        base += severity * 15
        base += traffic_flow * 15
        base += min(hours_since_report / 24, 1) * 10
        base += min(vote_count, 10) * 2
        return min(100, max(0, base))
