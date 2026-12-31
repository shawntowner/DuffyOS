# DuffyOS — Default Strix Halo AI environment variables (non-destructive; respects user overrides)

# AMD Strix Halo (gfx1151) ROCm/HIP defaults
export HSA_ENABLE_SDMA="${HSA_ENABLE_SDMA:-1}"

# DuffyOS local AI workspace defaults
export DUFFY_AI_DIR="${DUFFY_AI_DIR:-$HOME/AI}"
export MBUFO_MODELS_DIR="${MBUFO_MODELS_DIR:-$DUFFY_AI_DIR/models}"
export MBUFO_CONFIG_FILE="${MBUFO_CONFIG_FILE:-$HOME/.config/mbufo/server_config.json}"
export MBUFO_BASE_URL="${MBUFO_BASE_URL:-http://127.0.0.1:8741}"
