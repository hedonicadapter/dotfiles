#!/usr/bin/env bash
# Usage: comfyui [ComfyUI args...] | comfyui update | comfyui get-wan22
set -euo pipefail

dir="${COMFYUI_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/comfyui}"
torch_index="${COMFYUI_TORCH_INDEX:-https://download.pytorch.org/whl/rocm7.2}"
gguf="$dir/custom_nodes/ComfyUI-GGUF"
export UV_PYTHON_DOWNLOADS=never

sync_deps() {
  echo "Installing PyTorch (ROCm) and ComfyUI requirements..."
  # Torch first from ROCm index; requirements.txt leaves torch unpinned, so it stays
  uv pip install --python "$dir/.venv/bin/python" torch torchvision --index-url "$torch_index"
  uv pip install --python "$dir/.venv/bin/python" -r "$dir/requirements.txt" -r "$gguf/requirements.txt"
}

bootstrap() {
  if [[ ! -d "$dir/.git" ]]; then
    echo "Cloning ComfyUI into $dir..."
    git clone --depth 1 https://github.com/comfyanonymous/ComfyUI "$dir"
  fi
  [[ -d "$gguf/.git" ]] || git clone --depth 1 https://github.com/city96/ComfyUI-GGUF "$gguf"
  if [[ ! -x "$dir/.venv/bin/python" ]]; then
    uv venv --python python3.12 "$dir/.venv"
    sync_deps
  fi
}

update() {
  git -C "$dir" pull --ff-only
  git -C "$gguf" pull --ff-only
  sync_deps
}

fetch() { # repo path dest
  local dest="$dir/models/$3"
  if [[ -e "$dest" ]]; then echo "Already present: $3"; return; fi
  mkdir -p "$(dirname "$dest")"
  echo "Downloading $3..."
  curl -fL -C - -o "$dest.part" "https://huggingface.co/$1/resolve/main/$2"
  mv "$dest.part" "$dest"
}

# Files the built-in "Wan 2.2 5B" video template expects (~18 GB)
get_wan22() {
  fetch Comfy-Org/Wan-2.2 split_files/diffusion_models/wan2.2_ti2v_5B_fp16.safetensors diffusion_models/wan2.2_ti2v_5B_fp16.safetensors
  fetch Comfy-Org/Wan-2.2 split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors
  fetch Comfy-Org/Wan-2.2 split_files/vae/wan2.2_vae.safetensors vae/wan2.2_vae.safetensors
  # Low-VRAM alternative for "Unet Loader (GGUF)"; reuse LM Studio's copy if any
  local gguf_name=Wan2.2-TI2V-5B-Q4_K_S.gguf lms
  lms=$(find "$HOME/.lmstudio" "$HOME/.cache/lm-studio" -name "$gguf_name" -print -quit 2>/dev/null || true)
  if [[ -n "$lms" && ! -e "$dir/models/unet/$gguf_name" ]]; then
    mkdir -p "$dir/models/unet"
    ln -sfn "$lms" "$dir/models/unet/$gguf_name"
    echo "Linked $gguf_name from LM Studio."
  fi
  fetch QuantStack/Wan2.2-TI2V-5B-GGUF "$gguf_name" "unet/$gguf_name"
}

# Hide the iGPU from ROCm: pick the KFD GPU with the highest gfx target (dGPU)
pick_gpu() {
  [[ -n "${HIP_VISIBLE_DEVICES:-}${ROCR_VISIBLE_DEVICES:-}" ]] && return
  local nodes=/sys/class/kfd/kfd/topology/nodes i=0 best=-1 best_ver=0 n ver
  [[ -d "$nodes" ]] || return 0
  for n in $(ls "$nodes" | sort -n); do
    ver=$(awk '$1=="gfx_target_version"{print $2}' "$nodes/$n/properties")
    [[ "${ver:-0}" -gt 0 ]] || continue # CPU node
    if ((ver > best_ver)); then best=$i best_ver=$ver; fi
    i=$((i + 1))
  done
  ((i > 1 && best >= 0)) && export HIP_VISIBLE_DEVICES=$best
  return 0
}

case "${1:-}" in
  update) bootstrap; update ;;
  get-wan22) bootstrap; get_wan22 ;;
  *)
    bootstrap
    pick_gpu
    cd "$dir"
    exec "$dir/.venv/bin/python" main.py "$@"
    ;;
esac
