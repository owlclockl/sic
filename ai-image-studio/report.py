from importlib import metadata
from pathlib import Path
import platform
import shutil
import sys

print("=== ComfyUI setup report ===")
print("Python:", platform.python_version())
print("Executable:", sys.executable)
print("Platform:", platform.platform())
print("Architecture:", platform.machine())

try:
    import torch
    print("PyTorch:", torch.__version__)
    print("PyTorch CUDA:", torch.version.cuda)
    print("CUDA available:", torch.cuda.is_available())
    if torch.cuda.is_available():
        print("GPU count:", torch.cuda.device_count())
        for index in range(torch.cuda.device_count()):
            print("GPU", index, torch.cuda.get_device_name(index))
except Exception as exc:
    print("PyTorch/CUDA check failed:", type(exc).__name__, str(exc))

for package in ("comfyui-manager", "huggingface-hub", "comfy-cli"):
    try:
        print(package + ":", metadata.version(package))
    except metadata.PackageNotFoundError:
        print(package + ": not installed")

if len(sys.argv) > 1:
    comfy_dir = Path(sys.argv[1])
    print("ComfyUI directory:", comfy_dir)
    try:
        usage = shutil.disk_usage(comfy_dir.anchor)
        print("Disk:", comfy_dir.anchor, "free GiB:", round(usage.free / (1024 ** 3), 1))
    except OSError as exc:
        print("Disk check failed:", exc)

    nodes_dir = comfy_dir / "custom_nodes"
    print("Custom nodes:")
    if nodes_dir.is_dir():
        for node in sorted(nodes_dir.iterdir()):
            if node.is_dir() and not node.name.startswith("."):
                print(" -", node.name)
    else:
        print(" - directory not found:", nodes_dir)

    model_names = (
        "checkpoints", "diffusion_models", "loras", "vae",
        "text_encoders", "embeddings", "upscale_models", "controlnet",
    )
    print("Model directories:")
    for name in model_names:
        path = comfy_dir / "models" / name
        print(" -", name, "OK" if path.is_dir() else "MISSING")
