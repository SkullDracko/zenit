import numpy as np
import cv2
from pathlib import Path
from typing import List, Dict, Optional, Tuple

from backend.config import YOLO_CONFIG, MODELS_DIR


class YOLOSeverityEstimator:
    def __init__(self, model_path: Optional[Path] = None):
        self.model = None
        self.model_path = model_path or MODELS_DIR / "yolo_model.weights"
        self.classes = ["bache", "luminaria", "banqueta", "senal",
                        "basura", "arbol", "agua", "drenaje", "grafiti", "otro"]

    def load_model(self, weights_path: Optional[Path] = None, cfg_path: Optional[Path] = None):
        path = weights_path or self.model_path
        cfg = cfg_path or MODELS_DIR / "yolo_model.cfg"
        if path.exists() and cfg.exists():
            self.model = cv2.dnn.readNet(str(path), str(cfg))
            return True
        return False

    def build_placeholder_model(self):
        self.model = "placeholder"
        return True

    def detect(self, image: np.ndarray) -> List[Dict]:
        if self.model is None or self.model == "placeholder":
            return self._fallback_detection(image)

        height, width = image.shape[:2]
        blob = cv2.dnn.blobFromImage(
            image, 1 / 255.0,
            (YOLO_CONFIG["input_size"], YOLO_CONFIG["input_size"]),
            swapRB=True, crop=False
        )
        self.model.setInput(blob)
        outputs = self.model.forward(self._get_output_layers())

        detections = []
        for output in outputs:
            for detection in output:
                scores = detection[5:]
                class_id = np.argmax(scores)
                confidence = scores[class_id]
                if confidence >= YOLO_CONFIG["confidence_threshold"]:
                    center_x = int(detection[0] * width)
                    center_y = int(detection[1] * height)
                    w = int(detection[2] * width)
                    h = int(detection[3] * height)
                    x = int(center_x - w / 2)
                    y = int(center_y - h / 2)
                    detections.append({
                        "bbox": [x, y, w, h],
                        "confidence": float(confidence),
                        "class_id": int(class_id),
                        "class_name": self.classes[class_id] if class_id < len(self.classes) else "unknown",
                    })

        detections = self._nms(detections)
        return detections

    def _get_output_layers(self):
        layer_names = self.model.getLayerNames()
        return [layer_names[i - 1] for i in self.model.getUnconnectedOutLayers()]

    def _nms(self, detections: List[Dict], iou_threshold: float = None) -> List[Dict]:
        if not detections:
            return []
        threshold = iou_threshold or YOLO_CONFIG["nms_threshold"]
        boxes = np.array([d["bbox"] for d in detections])
        scores = np.array([d["confidence"] for d in detections])
        indices = cv2.dnn.NMSBoxes(
            boxes.tolist(), scores.tolist(),
            YOLO_CONFIG["confidence_threshold"], threshold
        )
        if len(indices) > 0:
            indices = indices.flatten()
            return [detections[i] for i in indices]
        return []

    def _fallback_detection(self, image: np.ndarray) -> List[Dict]:
        h, w = image.shape[:2]
        gray = cv2.cvtColor(image, cv2.COLOR_RGB2GRAY)
        edges = cv2.Canny(gray, 50, 150)
        contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)

        detections = []
        for contour in contours:
            area = cv2.contourArea(contour)
            if area < 500:
                continue
            x, y, bw, bh = cv2.boundingRect(contour)
            detections.append({
                "bbox": [x, y, bw, bh],
                "confidence": min(area / (h * w) * 5, 0.9),
                "class_id": 0,
                "class_name": "bache",
            })

        detections.sort(key=lambda d: d["confidence"], reverse=True)
        return detections[:5]

    def estimate_severity(self, detections: List[Dict], image_shape: Tuple[int, int]) -> float:
        if not detections:
            return 0.0
        h, w = image_shape[:2]
        image_area = h * w
        max_coverage = 0.0
        for det in detections:
            _, _, bw, bh = det["bbox"]
            bbox_area = bw * bh
            coverage = bbox_area / image_area
            max_coverage = max(max_coverage, coverage)
        severity = min(max_coverage * 10, 1.0)
        return severity

    def estimate_severity_from_image(self, image: np.ndarray) -> Dict:
        detections = self.detect(image)
        severity = self.estimate_severity(detections, image.shape)
        severity_label = "baja"
        if severity > 0.7:
            severity_label = "alta"
        elif severity > 0.3:
            severity_label = "media"

        return {
            "detections": detections,
            "severity_score": round(severity, 3),
            "severity_label": severity_label,
            "num_damages": len(detections),
        }
