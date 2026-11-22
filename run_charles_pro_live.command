#!/usr/bin/env bash
set -euo pipefail

# Charles Pro — Live Offline MLX-LM Launcher (MacBook Pro M4 Pro)
# Uses CharlesSaturdayLab/.venv and cached Qwen3-30B-A3B-MLX-4bit strictly READ-ONLY.
# Never downloads models or modifies CharlesSaturdayLab or stable ParaLLM builds.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAB_PYTHON="/Users/cj/Documents/CharlesSaturdayLab/.venv/bin/python"
DEFAULT_SOURCE="$SCRIPT_DIR/fixtures/sample_tort_opinion.txt"
SOURCE_FILE="${1:-$DEFAULT_SOURCE}"
TIER="${2:-30b-a3b}"

if [ ! -x "$LAB_PYTHON" ]; then
  echo "ERROR: CharlesSaturdayLab Python runtime not found at $LAB_PYTHON"
  exit 1
fi

export HF_HOME="/Users/cj/Documents/CharlesSaturdayLab/cache/huggingface"
export HF_HUB_OFFLINE=1
export TRANSFORMERS_OFFLINE=1
export PYTHONPATH="$SCRIPT_DIR"

echo "Launching Charles Pro live MLX workflow (tier: $TIER, offline-only)..."
"$LAB_PYTHON" -m charles_pro.cli \
  --source "$SOURCE_FILE" \
  --course "1L Torts" \
  --policy STUDY_ONLY \
  --engine mlx \
  --tier "$TIER" \
  --interactive \
  "${@:3}"
