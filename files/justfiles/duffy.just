# DuffyOS — Local AI & AMD Strix Halo (128 GB Framework Desktop) ujust recipes
# Imported automatically into Bluefin Dakota's `ujust` by BlueBuild's `justfiles` module.

# Run full Strix Halo 128 GB GPU/NPU/memory, bootc & local AI diagnostics
[group('DuffyOS AI')]
duffy-doctor:
    /usr/bin/duffy-doctor

# One-shot setup: Homebrew AI tools, MBufo (GPU+NPU+MCP), ComfyUI (ROCm), and Goose
[group('DuffyOS AI')]
duffy-setup-all:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "=== DuffyOS (Bluefin Dakota) Local AI Stack Bootstrap ==="
    ujust duffy-install-tools
    ujust duffy-setup-mbufo
    ujust duffy-setup-comfyui
    ujust duffy-setup-goose
    echo ""
    echo "=== Bootstrap Complete ==="
    ujust duffy-ai-status

# Install host AI/GPU monitoring and CLI utilities via Dakota's built-in Homebrew
[group('DuffyOS AI')]
duffy-install-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! command -v brew >/dev/null 2>&1; then
        echo "[duffy-os] Homebrew not found in PATH — ensure /home/linuxbrew/.linuxbrew/bin is initialized." >&2
        exit 1
    fi
    echo "[duffy-os] Installing local AI & GPU monitoring CLI tools via Homebrew..."
    brew install nvtop btop tmux ripgrep fd git-lfs uv

# Build MBufo (GPU + XDNA2 NPU + mbufo-mcp) container and enable systemd user Quadlets
[group('DuffyOS AI')]
duffy-setup-mbufo ref="main":
    #!/usr/bin/env bash
    set -euo pipefail
    REF={{ quote(ref) }}
    mkdir -p "$HOME/AI/models" "$HOME/.config/mbufo" "$HOME/.local/state/mbufo/cache" "$HOME/.config/containers/systemd"
    if [[ ! -f "$HOME/.config/mbufo/server_config.json" ]]; then
        cp /usr/share/duffy-os/configs/mbufo-server-config.json "$HOME/.config/mbufo/server_config.json"
    fi
    echo "[duffy-os] Building localhost/duffy-mbufo:latest from dardeaw/MBufo (${REF})..."
    echo "           (First build fetches Nix flake + patched ROCm toolchain and compiles gfx1151 kernels.)"
    podman build \
        --build-arg "MBUFO_REF=${REF}" \
        -t localhost/duffy-mbufo:latest \
        -f /usr/share/duffy-os/containers/mbufo/Containerfile \
        /usr/share/duffy-os/containers/mbufo
    cp /usr/share/duffy-os/quadlets/mbufo.container "$HOME/.config/containers/systemd/mbufo.container"
    cp /usr/share/duffy-os/quadlets/mbufo-mcp.container "$HOME/.config/containers/systemd/mbufo-mcp.container"
    loginctl enable-linger "$USER" || true
    systemctl --user daemon-reload
    systemctl --user restart mbufo.service mbufo-mcp.service
    echo "[duffy-os] MBufo Admin UI:  http://127.0.0.1:8741/admin"
    echo "[duffy-os] MBufo MCP URL:   http://127.0.0.1:8742/mcp"

# Pull ComfyUI Strix Halo ROCm image and enable systemd user Quadlet
[group('DuffyOS AI')]
duffy-setup-comfyui channel="latest":
    #!/usr/bin/env bash
    set -euo pipefail
    CHANNEL={{ quote(channel) }}
    if [[ ! "${CHANNEL}" =~ ^(latest|dev)$ ]]; then
        echo "Usage: ujust duffy-setup-comfyui [latest|dev]" >&2
        exit 2
    fi
    mkdir -p "$HOME/AI/comfyui/models" "$HOME/AI/comfyui/output" "$HOME/AI/comfyui/input" "$HOME/.config/containers/systemd"
    IMAGE="docker.io/kyuz0/amd-strix-halo-comfyui:${CHANNEL}"
    echo "[duffy-os] Pulling ${IMAGE}..."
    podman pull "${IMAGE}"
    sed "s|Image=.*|Image=${IMAGE}|" /usr/share/duffy-os/quadlets/comfyui.container \
        > "$HOME/.config/containers/systemd/comfyui.container"
    loginctl enable-linger "$USER" || true
    systemctl --user daemon-reload
    systemctl --user restart comfyui.service
    echo "[duffy-os] ComfyUI Web UI: http://127.0.0.1:8188"

# Create an interactive ComfyUI Distrobox container for custom nodes & workflow tinkering
[group('DuffyOS AI')]
duffy-comfyui-toolbox channel="latest":
    #!/usr/bin/env bash
    set -euo pipefail
    CHANNEL={{ quote(channel) }}
    if [[ ! "${CHANNEL}" =~ ^(latest|dev)$ ]]; then
        echo "Usage: ujust duffy-comfyui-toolbox [latest|dev]" >&2
        exit 2
    fi
    IMAGE="docker.io/kyuz0/amd-strix-halo-comfyui:${CHANNEL}"
    if command -v distrobox >/dev/null 2>&1; then
        distrobox create --yes --name duffy-comfyui \
            --image "${IMAGE}" \
            --additional-flags "--device /dev/dri --device /dev/kfd --group-add video --group-add render --security-opt seccomp=unconfined --ulimit memlock=-1"
        echo "[duffy-os] Enter with: distrobox enter duffy-comfyui"
    else
        toolbox create --assumeyes duffy-comfyui \
            --image "${IMAGE}" \
            -- --device /dev/dri --device /dev/kfd \
            --group-add video --group-add render \
            --security-opt seccomp=unconfined --ulimit memlock=-1
        echo "[duffy-os] Enter with: toolbox enter duffy-comfyui"
    fi
    echo "[duffy-os] Inside container, run: start_comfy_ui"

# Configure Goose CLI & Desktop to use local MBufo (:8741/v1) and mbufo-mcp (:8742/mcp)
[group('DuffyOS AI')]
duffy-setup-goose:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p "$HOME/.config/goose/custom_providers"
    cp /usr/share/duffy-os/configs/goose-provider-mbufo.json "$HOME/.config/goose/custom_providers/mbufo.json"
    if [[ -f "$HOME/.config/goose/config.yaml" ]]; then
        echo "[duffy-os] Existing ~/.config/goose/config.yaml detected — backing up to config.yaml.bak"
        cp "$HOME/.config/goose/config.yaml" "$HOME/.config/goose/config.yaml.bak"
    fi
    cp /usr/share/duffy-os/configs/goose-config.yaml "$HOME/.config/goose/config.yaml"
    echo "[duffy-os] Goose configured for local MBufo (http://127.0.0.1:8741/v1) + mbufo-mcp (http://127.0.0.1:8742/mcp)."
    echo "[duffy-os] Load a primary chat model in http://127.0.0.1:8741/admin, then launch: goose session"

# Install the Vulkan-accelerated Goose Desktop Flatpak from aaif-goose/goose
[group('DuffyOS AI')]
duffy-install-goose-desktop:
    #!/usr/bin/env bash
    set -euo pipefail
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "${TMP_DIR}"' EXIT
    URL="https://github.com/aaif-goose/goose/releases/latest/download/io.github.block.Goose_stable_x86_64-vulkan.flatpak"
    echo "[duffy-os] Downloading Goose Desktop (x86_64 Vulkan Flatpak)..."
    curl -fsSL "${URL}" -o "${TMP_DIR}/goose.flatpak"
    flatpak install --user -y "${TMP_DIR}/goose.flatpak"
    echo "[duffy-os] Goose Desktop installed! Launch from GNOME Overview or: flatpak run io.github.block.Goose"

# Switch Strix Halo unified memory profile (96gb | 112gb | 120gb) via native Dakota bootc layer
[group('DuffyOS AI')]
duffy-tune-memory profile="112gb":
    #!/usr/bin/env bash
    set -euo pipefail
    PROFILE={{ quote(profile) }}
    case "${PROFILE}" in
        96gb)
            GTT_MIB=98304
            TTM_PAGES=25165824
            ;;
        112gb)
            GTT_MIB=114688
            TTM_PAGES=29360128
            ;;
        120gb)
            GTT_MIB=122880
            TTM_PAGES=31457280
            ;;
        *)
            echo "Usage: ujust duffy-tune-memory [96gb|112gb|120gb]" >&2
            exit 2
            ;;
    esac
    if [[ "${PROFILE}" == "112gb" ]]; then
        echo "[duffy-os] 112gb is the default DuffyOS image profile."
        echo "[duffy-os] Returning to upstream signed image: ghcr.io/shawntowner/duffy-os:latest"
        sudo bootc switch ghcr.io/shawntowner/duffy-os:latest
        echo "[duffy-os] Switched to default 112gb DuffyOS image. Reboot to activate."
        exit 0
    fi
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "${TMP_DIR}"' EXIT
    cat > "${TMP_DIR}/Containerfile" <<EOF
    FROM ghcr.io/shawntowner/duffy-os:latest
    RUN printf 'kargs = ["iommu=pt", "amdgpu.gttsize=${GTT_MIB}", "ttm.pages_limit=${TTM_PAGES}", "ttm.page_pool_size=${TTM_PAGES}", "amdgpu.cwsr_enable=0"]\nmatch-architectures = ["x86_64"]\n' \
            > /usr/lib/bootc/kargs.d/bluebuild-kargs.toml && \
        printf 'options ttm pages_limit=${TTM_PAGES}\noptions ttm page_pool_size=${TTM_PAGES}\noptions amdgpu gttsize=${GTT_MIB}\noptions amdgpu cwsr_enable=0\n' \
            > /etc/modprobe.d/99-strix-halo-ai.conf
    EOF
    LOCAL_TAG="localhost/duffy-os-${PROFILE}:latest"
    echo "[duffy-os] Building local Dakota bootc layer ${LOCAL_TAG} (${GTT_MIB} MiB GTT / ${TTM_PAGES} TTM pages)..."
    sudo podman build --pull=newer -t "${LOCAL_TAG}" "${TMP_DIR}"
    sudo bootc switch --transport containers-storage "${LOCAL_TAG}"
    echo "[duffy-os] Switched bootc to ${LOCAL_TAG}. Reboot to activate."
    echo "[duffy-os] Note: To return to automatic GHCR updates (112gb), run: ujust duffy-tune-memory 112gb"
    echo "[duffy-os] Reminder: Keep Framework Desktop BIOS 'UMA Frame Buffer Size' at 512 MB."

# Show status and URLs of all DuffyOS local AI services
[group('DuffyOS AI')]
duffy-ai-status:
    #!/usr/bin/env bash
    set -euo pipefail
    systemctl --user status mbufo.service mbufo-mcp.service comfyui.service --no-pager || true
    echo ""
    echo "Web & API endpoints:"
    echo "  MBufo Admin UI:  http://127.0.0.1:8741/admin"
    echo "  MBufo OpenAI:    http://127.0.0.1:8741/v1"
    echo "  MBufo MCP HTTP:  http://127.0.0.1:8742/mcp"
    echo "  ComfyUI Web UI:  http://127.0.0.1:8188"

# Start all DuffyOS local AI services
[group('DuffyOS AI')]
duffy-ai-start:
    systemctl --user start mbufo.service mbufo-mcp.service comfyui.service

# Stop all DuffyOS local AI services (frees 100% of unified memory)
[group('DuffyOS AI')]
duffy-ai-stop:
    systemctl --user stop comfyui.service mbufo-mcp.service mbufo.service
