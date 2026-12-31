import cv2
import numpy as np
import os
from PIL import Image

def analyze_lesion_image(image_path, model=None):
    """Require a valid image and a usable model for every completed assessment."""
    if model is None:
        raise RuntimeError("Image model unavailable")
    img = cv2.imread(image_path)
    if img is None:
        raise ValueError("Unreadable image")
    with Image.open(image_path) as image:
        pixels = np.asarray(image.convert("RGB").resize((224, 224)), dtype=np.float32) / 255.0
    prediction = float(model.predict(pixels[None, ...], verbose=0)[0][0])
    if not 0 <= prediction <= 1:
        raise ValueError("Invalid image score")
    visual_score = round((1 - prediction) * 100, 4)

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)

    visual_flags = []

    # Redness
    avg_red = np.mean(img[:, :, 2])
    if avg_red > 150:
        visual_flags.append("Intense Erythema Detected")

    # Surface Irregularity
    laplacian_var = cv2.Laplacian(gray, cv2.CV_64F).var()
    if laplacian_var > 500:
        visual_flags.append("Irregular Surface Texture")

    # Edge Regularity
    edges = cv2.Canny(gray, 100, 200)
    edge_density = np.sum(edges > 0) / (edges.shape[0] * edges.shape[1])
    if edge_density > 0.05:
        visual_flags.append("Ill-defined/Irregular Margins")

    # Homogeneity
    std_dev = np.std(gray)
    if std_dev > 40:
        visual_flags.append("Non-homogeneous Lesion Appearance")

    # ---------------------------------------------------------
    if not visual_flags:
        visual_flags.append("Homogeneous/Regular appearance")

    return visual_score, visual_flags

if __name__ == "__main__":
    # Test
    print("Visual Analysis module loaded.")
