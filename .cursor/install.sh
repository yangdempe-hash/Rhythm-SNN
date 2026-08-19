#!/usr/bin/env bash
# Idempotent Cloud Agent setup for the Rhythm-SNN repository.
#
# Creates a Miniforge-managed conda environment named "rhythmsnn" that matches
# the Python (3.8.18) and PyTorch (2.0.1, CPU build) versions pinned by the
# project's README/requirements, then installs the curated dependency set in
# .cursor/requirements-cloud.txt. Safe to run repeatedly: each step is skipped
# when it is already satisfied.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONDA_DIR="${CONDA_DIR:-$HOME/miniforge3}"
ENV_NAME="rhythmsnn"
PY_VERSION="3.8.18"

log() { printf '\n[install] %s\n' "$1"; }

# 1. Install Miniforge if conda is not already available.
if [ ! -x "$CONDA_DIR/bin/conda" ]; then
  log "Installing Miniforge into $CONDA_DIR"
  tmp_installer="$(mktemp --suffix=.sh)"
  arch="$(uname -m)"
  curl -fsSL -o "$tmp_installer" \
    "https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-${arch}.sh"
  bash "$tmp_installer" -b -p "$CONDA_DIR"
  rm -f "$tmp_installer"
else
  log "Miniforge already present at $CONDA_DIR"
fi

# shellcheck disable=SC1091
source "$CONDA_DIR/etc/profile.d/conda.sh"

# 2. Create the conda environment if it does not exist.
if ! conda env list | awk '{print $1}' | grep -qx "$ENV_NAME"; then
  log "Creating conda env '$ENV_NAME' (python=$PY_VERSION)"
  conda create -y -n "$ENV_NAME" "python=$PY_VERSION"
else
  log "Conda env '$ENV_NAME' already exists"
fi

conda activate "$ENV_NAME"

# 3. Install the CPU PyTorch stack pinned by the project.
if ! python -c "import torch" >/dev/null 2>&1; then
  log "Installing PyTorch 2.0.1 (CPU) stack"
  pip install --no-input \
    torch==2.0.1 torchvision==0.15.2 torchaudio==2.0.2 \
    --index-url https://download.pytorch.org/whl/cpu
else
  log "PyTorch already installed ($(python -c 'import torch; print(torch.__version__)'))"
fi

# 4. Install the curated scientific-Python dependencies.
log "Installing curated requirements"
pip install --no-input -r "$REPO_DIR/.cursor/requirements-cloud.txt"

log "Verifying imports"
python - <<'PY'
import torch, torchvision, torchaudio, numpy, scipy, sklearn, matplotlib
print("python      :", __import__("platform").python_version())
print("torch       :", torch.__version__)
print("torchvision :", torchvision.__version__)
print("torchaudio  :", torchaudio.__version__)
print("numpy       :", numpy.__version__)
print("scipy       :", scipy.__version__)
PY

# 5. Make the environment the default for future interactive shells so the
#    agent (and user) land in it automatically. Idempotent: conda init only
#    rewrites its managed block, and the activation line is added once.
log "Configuring shell auto-activation"
conda init bash >/dev/null 2>&1 || true
ACTIVATE_LINE="conda activate $ENV_NAME"
if ! grep -qxF "$ACTIVATE_LINE" "$HOME/.bashrc" 2>/dev/null; then
  printf '\n# Auto-activate Rhythm-SNN environment\n%s\n' "$ACTIVATE_LINE" >> "$HOME/.bashrc"
fi

log "Done. Activate manually with: conda activate $ENV_NAME"
