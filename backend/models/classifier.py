import numpy as np
from pathlib import Path
from typing import List, Optional, Dict
import tensorflow as tf
from tensorflow import keras

from backend.config import CLASSIFIER_CONFIG, MODELS_DIR


class FaultClassifier:
    CATEGORIES = [
        "bache", "luminaria", "banqueta", "senal",
        "basura", "arbol", "agua", "drenaje", "grafiti", "otro",
    ]
    NUM_CLASSES = len(CATEGORIES)

    AVAILABLE_MODELS = {
        "efficientnet-b0": tf.keras.applications.EfficientNetB0,
        "efficientnet-b3": tf.keras.applications.EfficientNetB3,
        "resnet50": tf.keras.applications.ResNet50,
        "resnet101": tf.keras.applications.ResNet101,
        "mobilenet-v2": tf.keras.applications.MobileNetV2,
    }

    def __init__(
        self,
        num_classes: int = None,
        model_name: str = None,
        input_shape: tuple = (224, 224, 3),
    ):
        self.num_classes = num_classes or self.NUM_CLASSES or CLASSIFIER_CONFIG["num_classes"]
        self.model_name = model_name or CLASSIFIER_CONFIG["model_name"]
        self.input_shape = input_shape
        self.model = None

    def build_model(self):
        base_cls = self.AVAILABLE_MODELS.get(self.model_name)
        if base_cls is None:
            raise ValueError(
                f"Model {self.model_name} not supported. "
                f"Options: {list(self.AVAILABLE_MODELS.keys())}"
            )

        base = base_cls(
            include_top=False,
            weights="imagenet",
            input_shape=self.input_shape,
            pooling="avg",
        )
        base.trainable = False

        inputs = keras.Input(shape=self.input_shape)
        x = base(inputs, training=False)
        x = keras.layers.Dropout(0.3)(x)
        x = keras.layers.Dense(512, activation="relu")(x)
        x = keras.layers.Dropout(0.3)(x)
        outputs = keras.layers.Dense(self.num_classes, activation="softmax")(x)

        model = keras.Model(inputs, outputs, name=f"fault_classifier_{self.model_name}")
        model.compile(
            optimizer=keras.optimizers.Adam(
                learning_rate=CLASSIFIER_CONFIG["learning_rate"]
            ),
            loss="sparse_categorical_crossentropy",
            metrics=["accuracy"],
        )
        self.model = model
        return model

    def train(self, train_ds, val_ds, epochs: int = None, callbacks: List = None):
        if self.model is None:
            self.build_model()

        epochs = epochs or CLASSIFIER_CONFIG["epochs"]
        default_callbacks = [
            keras.callbacks.EarlyStopping(
                patience=CLASSIFIER_CONFIG["patience"],
                restore_best_weights=True,
            ),
            keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=3),
        ]
        callbacks = callbacks or default_callbacks

        # Handle both tuple (X, y) and tf.data.Dataset
        if isinstance(train_ds, tuple):
            train_x, train_y = train_ds
            val_x, val_y = val_ds
            return self.model.fit(
                train_x, train_y,
                validation_data=(val_x, val_y),
                epochs=epochs,
                callbacks=callbacks,
                batch_size=32,
            )
        else:
            return self.model.fit(
                train_ds,
                validation_data=val_ds,
                epochs=epochs,
                callbacks=callbacks,
            )

    def predict_proba(self, images: np.ndarray) -> np.ndarray:
        return self.model.predict(images, verbose=0)

    def predict_class(self, images: np.ndarray) -> np.ndarray:
        probs = self.predict_proba(images)
        return np.argmax(probs, axis=1)

    def predict_with_confidence(self, images: np.ndarray) -> List[Dict]:
        probs = self.predict_proba(images)
        results = []
        for prob in probs:
            cls = int(np.argmax(prob))
            confidence = float(np.max(prob))
            results.append({
                "class": cls,
                "class_name": self.CATEGORIES[cls] if cls < len(self.CATEGORIES) else "unknown",
                "confidence": confidence,
                "probabilities": prob.tolist(),
            })
        return results

    def unfreeze_fine_tune(self, layers_to_unfreeze: int = 20):
        for layer in self.model.layers[1].layers[-layers_to_unfreeze:]:
            layer.trainable = True
        self.model.compile(
            optimizer=keras.optimizers.Adam(learning_rate=1e-5),
            loss="sparse_categorical_crossentropy",
            metrics=["accuracy"],
        )

    def save(self, path: Path = None):
        path = path or CLASSIFIER_CONFIG.get("model_path") or MODELS_DIR / "classifier_model.keras"
        self.model.save(str(path))

    def load(self, path: Path = None):
        path = path or MODELS_DIR / "classifier_model.keras"
        if path.exists():
            self.model = keras.models.load_model(str(path))

    def export_to_tflite(self, path: Path = None):
        path = path or MODELS_DIR / "classifier_model.tflite"
        converter = tf.lite.TFLiteConverter.from_keras_model(self.model)
        tflite_model = converter.convert()
        with open(str(path), "wb") as f:
            f.write(tflite_model)

    def export_to_tfjs(self, path: Path = None):
        import tensorflowjs as tfjs
        path = path or MODELS_DIR / "tfjs_classifier"
        tfjs.converters.save_keras_model(self.model, str(path))
