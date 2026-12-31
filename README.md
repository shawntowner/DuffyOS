# DuffyOS — Local AI Atomic Linux for the 128 GB Framework Desktop

[![Build DuffyOS Image](https://github.com/shawntowner/DuffyOS/actions/workflows/build.yml/badge.svg)](https://github.com/shawntowner/DuffyOS/actions/workflows/build.yml)
[![Build DuffyOS Installer ISO](https://github.com/shawntowner/DuffyOS/actions/workflows/build-iso.yml/badge.svg)](https://github.com/shawntowner/DuffyOS/actions/workflows/build-iso.yml)

**DuffyOS** is a custom [BlueBuild](https://blue-build.org/) atomic Linux image built on **Bluefin DX (`ghcr.io/ublue-os/bluefin-dx:stable`)** and purpose-tuned for local AI on the **128 GB Framework Desktop** (AMD Ryzen AI Max+ 395 / Strix Halo, Radeon 8060S `gfx1151`, and AMD XDNA2 NPU).

---

## What's Optimized Out of the Box

### 1. Strix Halo 128 GB Unified Memory & Kernel Tuning
- **~112 GB GPU / 16 GB OS Budget** via `bootc` kernel arguments (`recipes/recipe.yml`) and matching `/etc/modprobe.d/99-strix-halo-ai.conf`:
  - `amdgpu.gttsize=114688` (112 GiB GPU-accessible GTT aperture)
  - `ttm.pages_limit=29360128` & `ttm.page_pool_size=29360128` (112 GiB in 4 KiB pages)
  - `amdgpu.cwsr_enable=0` (`gfx1151` ROCm KFD stability workaround for `ROCm/ROCm#5590`)
  - `iommu=pt` — **keeps IOMMU active** so the **AMD XDNA2 NPU (`/dev/accel/accel0`)**, USB4 DMA protection, and `s0i3` sleep all continue working (unlike `amd_iommu=off`).
- **XDNA2 NPU & ROCm Device Permissions**: `/etc/modules-load.d/99-amd-ai.conf` loads `amdxdna`, and `/etc/udev/rules.d/70-amd-ai-accel.rules` grants non-root desktop/container access (`uaccess` + `render`) to `/dev/kfd`, `/dev/dri/renderD*`, and `/dev/accel/accel*`.
- **Host VM & Limit Tuning**: Unlimited `memlock`, `nofile=1048576`, `vm.max_map_count=2097152`, `vm.swappiness=10`, and tuned dirty page ratios for large 50–100+ GB model downloads.

### 2. Pre-Wired Local AI Stack (MBufo + ComfyUI + Goose)
Heavy compute runtimes stay containerized via rootless **Podman Quadlets** so atomic OS updates never break Python/ROCm dependencies:

| Component | Port / Path | Role |
| --- | --- | --- |
| **[MBufo](https://github.com/dardeaw/MBufo)** | `http://127.0.0.1:8741/admin` & `/v1` | Multi-model GPU (`gfx1151`) + XDNA2 NPU inference engine with live UMA gate, hot-swapping, FlashAttention, KV cache quantization, and OpenAI + Anthropic APIs |
| **`mbufo-mcp`** | `http://127.0.0.1:8742/mcp` | Streamable HTTP MCP bridge exposing MBufo's NPU/GPU organ models (Vision, OCR, ASR, TTS, Image Gen, Embeddings, Reranking, Decision) to agents |
| **[ComfyUI (`kyuz0/amd-strix-halo-comfyui`)](https://github.com/kyuz0/amd-strix-halo-comfyui-toolboxes)** | `http://127.0.0.1:8188` | Pre-configured `gfx1151` ROCm PyTorch + AOTriton image/video generation launched with `--bf16-vae --disable-mmap --cache-none` |
| **[Goose](https://github.com/aaif-goose/goose)** | `/usr/bin/goose` (Vulkan CLI) | Pre-installed in the OS image; `ujust duffy-setup-goose` wires it to local MBufo (`:8741/v1`) and `mbufo-mcp` (`:8742/mcp`), plus `ujust duffy-install-goose-desktop` installs the Vulkan Flatpak |

---

## Framework Desktop BIOS Setup (Do This First)

Before booting DuffyOS, open the Framework Desktop BIOS and verify:
1. **UMA Frame Buffer Size**: set to **`512 MB`** (smallest fixed carve-out so Linux dynamically manages the full ~128 GB unified memory pool via TTM/GTT).
2. **IOMMU**: keep **Enabled / Auto** (required for XDNA2 NPU `/dev/accel/accel0` and USB4 DMA protection).
3. **Power / TDP Profile**: Performance (or Balanced if prioritizing acoustics).

---

## First-Time Repository Setup (Signing Keys)

Before publishing signed images from your fork/repo, replace the placeholder `cosign.pub` with your own signing keypair:

1. Generate a keypair locally:
   ```bash
   bluebuild generate-key-pair
   # or: cosign generate-key-pair
   ```
2. Commit the newly generated `cosign.pub` to this repository (never commit `cosign.key` — it is `.gitignore`d).
3. In GitHub **Settings → Secrets and variables → Actions**, add a repository secret named `SIGNING_SECRET` containing the full contents of `cosign.key`.
4. Ensure GitHub Actions has workflow read/write package permissions enabled and push to `main` (or manually trigger **Build DuffyOS Image**).

---

## Installation

### Option A: Fresh Install via Bootable ISO (Recommended)
1. Ensure at least one **Build DuffyOS Image** run has published `ghcr.io/shawntowner/duffy-os:latest` (and make the GHCR package public if you want unauthenticated pulls).
2. Run the **Build DuffyOS Installer ISO** workflow manually from the **Actions** tab (`workflow_dispatch`).
3. Download the generated ISO from the GitHub Release, verify `SHA256SUMS.txt`, flash it with [Fedora Media Writer](https://www.fedoraproject.org/en/workstation/download), and install on your Framework Desktop.

### Option B: Rebase from Existing Fedora Atomic / Bluefin
1. Rebase to the unsigned image first to install DuffyOS's signing policy:
   ```bash
   rpm-ostree rebase ostree-unverified-registry:ghcr.io/shawntowner/duffy-os:latest
   systemctl reboot
   ```
2. Switch to the signed image for verified updates:
   ```bash
   rpm-ostree rebase ostree-image-signed:docker://ghcr.io/shawntowner/duffy-os:latest
   systemctl reboot
   ```
3. If rebasing from a legacy `rpm-ostree` installation (where `bootc` `kargs.d` weren't applied automatically), sync the Strix Halo kernel arguments once:
   ```bash
   ujust duffy-tune-memory 112gb
   systemctl reboot
   ```

---

## Post-Install Quickstart

1. **Verify hardware, 112 GB GTT/TTM pool, GPU, and XDNA2 NPU:**
   ```bash
   duffy-doctor
   # or: ujust duffy-doctor
   ```
2. **Bootstrap the complete local AI stack (MBufo + mbufo-mcp + ComfyUI + Goose):**
   ```bash
   ujust duffy-setup-all
   ```
   *(Or run components individually: `ujust duffy-setup-mbufo`, `ujust duffy-setup-comfyui`, `ujust duffy-setup-goose`, `ujust duffy-install-goose-desktop`.)*
3. **Load models in MBufo**:
   - Open `http://127.0.0.1:8741/admin`
   - Download or point at GGUF / NPU models in `~/AI/models`
   - Pin your favorite chat model as **Primary Default** (e.g., `Qwen4-35B-A3B` or `Qwen3.8-Flash-Next`) and bind NPU organs (Vision, OCR, Whisper/TTS, FLUX.2-klein) under **Settings → MCP Server**.
4. **Launch Goose wired to local MBufo + NPU MCP tools:**
   ```bash
   goose session
   ```
5. **Open ComfyUI** at `http://127.0.0.1:8188` (models live in `~/AI/comfyui/models`, outputs in `~/AI/comfyui/output`).

---

## Handy `ujust` Commands

| Command | Description |
| --- | --- |
| `ujust duffy-doctor` | Inspect BIOS UMA, kernel args, GTT/TTM memory, `/dev/kfd`, `/dev/dri`, XDNA2 `/dev/accel`, `memlock`, and AI services |
| `ujust duffy-setup-all` | Build/pull and configure MBufo, `mbufo-mcp`, ComfyUI, and Goose |
| `ujust duffy-setup-mbufo [ref]` | Build/update `localhost/duffy-mbufo:latest` from `dardeaw/MBufo` and restart `mbufo` + `mbufo-mcp` |
| `ujust duffy-setup-comfyui [channel]` | Pull `kyuz0/amd-strix-halo-comfyui` (`latest` or `dev`) and restart `comfyui` |
| `ujust duffy-comfyui-toolbox [channel]` | Create an interactive Toolbx container (`duffy-comfyui`) for custom-node development |
| `ujust duffy-setup-goose` | Write `~/.config/goose/custom_providers/mbufo.json` and `~/.config/goose/config.yaml` |
| `ujust duffy-install-goose-desktop` | Install the Vulkan-accelerated Goose Desktop Flatpak |
| `ujust duffy-tune-memory [96gb\|112gb\|120gb]` | Switch GPU GTT/TTM unified memory allocation profile via `rpm-ostree kargs` |
| `ujust duffy-ai-status` | Show systemd service status and local web/API URLs |
| `ujust duffy-ai-start` / `duffy-ai-stop` | Start or stop all AI Quadlet services to reclaim 100% of RAM |
