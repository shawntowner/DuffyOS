# DuffyOS — Local AI Atomic Linux (Bluefin Dakota) for the 128 GB Framework Desktop

[![Build DuffyOS Image](https://github.com/shawntowner/DuffyOS/actions/workflows/build.yml/badge.svg)](https://github.com/shawntowner/DuffyOS/actions/workflows/build.yml)
[![Build DuffyOS Disk Image](https://github.com/shawntowner/DuffyOS/actions/workflows/build-disk-image.yml/badge.svg)](https://github.com/shawntowner/DuffyOS/actions/workflows/build-disk-image.yml)

**DuffyOS** is a custom [BlueBuild](https://blue-build.org/) `bootc` image based on **Bluefin Dakota (`ghcr.io/projectbluefin/dakota:stable`)** — Project Bluefin's distroless GNOME OS / BuildStream flagship (`x86-64-v3`, pure `bootc` + `composefs`, `systemd-boot` + UKIs, Linux 7.3+ kernel) — purpose-tuned for local AI on the **128 GB Framework Desktop** (AMD Ryzen AI Max+ 395 / Strix Halo, Radeon 8060S `gfx1151`, and AMD XDNA2 NPU).

---

## What's Optimized Out of the Box

### 1. Bluefin Dakota (`bootc` + `composefs`) & Strix Halo 128 GB Tuning
- **Pure `bootc` Kernel Arguments** (`/usr/lib/bootc/kargs.d/bluebuild-kargs.toml`, mirrored in `/etc/modprobe.d/99-strix-halo-ai.conf`):
  - **~112 GB GPU / 16 GB OS Budget**: `amdgpu.gttsize=114688`, `ttm.pages_limit=29360128`, `ttm.page_pool_size=29360128` (aligned 112 GiB pool)
  - `amdgpu.cwsr_enable=0` (`gfx1151` ROCm KFD stability workaround for `ROCm/ROCm#5590`)
  - `iommu=pt` — **keeps IOMMU active** so the **AMD XDNA2 NPU (`/dev/accel/accel0`)**, USB4 DMA protection, and `s0i3` sleep all keep working (unlike `amd_iommu=off`).
- **XDNA2 NPU & ROCm Device Permissions**: `/etc/modules-load.d/99-amd-ai.conf` loads `amdxdna`, and `/etc/udev/rules.d/70-amd-ai-accel.rules` grants non-root desktop/container access (`uaccess` + `render`) to `/dev/kfd`, `/dev/dri/renderD*`, and `/dev/accel/accel*`.
- **Host VM & Limit Tuning**: Unlimited `memlock`, `nofile=1048576`, `vm.max_map_count=2097152`, and `vm.swappiness=10` (intentionally overriding Dakota's `60-zswap.conf` `swappiness=100` so active 70B–120B+ weights stay resident in LPDDR5X while keeping Dakota's `zswap` as a safety net).
- **Distroless Hygiene**: Zero `dnf` / `rpm-ostree` layering. Host CLI tools (`nvtop`, `btop`, `tmux`, `ripgrep`, `fd`, `git-lfs`, `uv`) install cleanly via Dakota's built-in Homebrew (`ujust duffy-install-tools`), desktop apps via Flatpak, and heavy AI engines via rootless Podman Quadlets.

### 2. Pre-Wired Local AI Stack (MBufo + ComfyUI + Goose)

| Component | Port / Path | Role |
| --- | --- | --- |
| **[MBufo](https://github.com/dardeaw/MBufo)** | `http://127.0.0.1:8741/admin` & `/v1` | Multi-model GPU (`gfx1151`) + XDNA2 NPU inference engine with live UMA gate, hot-swapping, FlashAttention, KV cache quantization, and OpenAI + Anthropic APIs |
| **`mbufo-mcp`** | `http://127.0.0.1:8742/mcp` | Streamable HTTP MCP bridge exposing MBufo's NPU/GPU organ models (Vision, OCR, ASR, TTS, Image Gen, Embeddings, Reranking, Decision) to agents |
| **[ComfyUI (`kyuz0/amd-strix-halo-comfyui`)](https://github.com/kyuz0/amd-strix-halo-comfyui-toolboxes)** | `http://127.0.0.1:8188` | Pre-configured `gfx1151` ROCm PyTorch + AOTriton image/video generation launched with `--bf16-vae --disable-mmap --cache-none` |
| **[Goose](https://github.com/aaif-goose/goose)** | `/usr/bin/goose` (Vulkan CLI) | Baked directly into the image; `ujust duffy-setup-goose` wires it to local MBufo (`:8741/v1`) and `mbufo-mcp` (`:8742/mcp`), plus `ujust duffy-install-goose-desktop` installs the Vulkan Flatpak |

---

## Framework Desktop BIOS Setup (Do This First)

Before booting DuffyOS, open the Framework Desktop BIOS and verify:
1. **UMA Frame Buffer Size**: set to **`512 MB`** (smallest fixed carve-out so Linux dynamically manages the full ~128 GB unified memory pool via TTM/GTT).
2. **IOMMU**: keep **Enabled / Auto** (required for XDNA2 NPU `/dev/accel/accel0` and USB4 DMA protection).
3. **Power / TDP Profile**: Performance (or Balanced if prioritizing acoustics).

---

## First-Time Repository Setup (Signing Keys)

`blue-build/github-action` requires a cosign keypair to sign and push images to GHCR:

1. Generate a keypair locally:
   ```bash
   bluebuild generate-key-pair
   # or: cosign generate-key-pair
   ```
2. Replace `cosign.pub` in this repository and commit it (never commit `cosign.key` — it is `.gitignore`d).
3. In GitHub **Settings → Secrets and variables → Actions**, add a repository secret named `SIGNING_SECRET` containing the full contents of `cosign.key`.
4. Push to `main` (or trigger **Build DuffyOS Image** manually) and set the resulting `duffy-os` package visibility in GHCR to **Public** if you want unauthenticated `bootc switch` pulls.

---

## Installation

### Option A: Fresh Install via Bluefin Dakota ISO (Recommended)
1. Download and install the official [Bluefin Dakota Stable ISO](https://projectbluefin.dev/bluefin-stable-x86_64.iso) on your Framework Desktop.
2. Once booted into Dakota, switch atomically to DuffyOS:
   ```bash
   sudo bootc switch ghcr.io/shawntowner/duffy-os:latest
   systemctl reboot
   ```
3. *(Optional, if using Secure Boot)* Enroll Dakota's Secure Boot key:
   ```bash
   ujust enroll-secure-boot-key
   ```

### Option B: Migrate from Bluefin Classic / Fedora Atomic (OSTree → Dakota `composefs`)
Rebasing directly with `rpm-ostree` between Fedora OSTree and Dakota `composefs` is not supported; use [`bootc-migrate`](https://tunaos.org/docs/bootc-migrate):
```bash
sudo bootc-migrate --target-image ghcr.io/shawntowner/duffy-os:latest --dry-run
sudo bootc-migrate --target-image ghcr.io/shawntowner/duffy-os:latest
sudo systemctl reboot
```
Once verified, make it permanent with `sudo bootc-migrate commit`.

### Option C: Direct Flashable `bootc` Disk Image
Run the **Build DuffyOS Disk Image (bootc)** GitHub Actions workflow (`workflow_dispatch`) to generate a compressed `duffy-os-dakota-latest.raw.zst` disk image installed with `bootc install to-disk --composefs-backend --filesystem btrfs`.

---

## Post-Install Quickstart

1. **Verify hardware, `composefs` boot, 112 GB GTT/TTM pool, GPU, and XDNA2 NPU:**
   ```bash
   duffy-doctor
   # or: ujust duffy-doctor
   ```
2. **Bootstrap the complete local AI stack (Homebrew CLI tools + MBufo + `mbufo-mcp` + ComfyUI + Goose):**
   ```bash
   ujust duffy-setup-all
   ```
3. **Load models in MBufo**:
   - Open `http://127.0.0.1:8741/admin`
   - Download or point at GGUF / NPU models in `~/AI/models`
   - Pin your preferred chat model as **Primary Default** (e.g., `Qwen4-35B-A3B` or `Qwen3.8-Flash-Next`) and bind NPU organs (Vision, OCR, Whisper/TTS, FLUX.2-klein) under **Settings → MCP Server**.
4. **Launch Goose wired to local MBufo + NPU MCP tools:**
   ```bash
   goose session
   ```
5. **Open ComfyUI** at `http://127.0.0.1:8188` (models live in `~/AI/comfyui/models`, outputs in `~/AI/comfyui/output`).

---

## Handy `ujust` Commands

| Command | Description |
| --- | --- |
| `ujust duffy-doctor` | Inspect `bootc`/`composefs`, BIOS UMA, kargs, GTT/TTM pool, `/dev/kfd`, `/dev/dri`, XDNA2 `/dev/accel`, `memlock`, `swappiness`, and AI services |
| `ujust duffy-setup-all` | Install Homebrew tools and bootstrap MBufo, `mbufo-mcp`, ComfyUI, and Goose |
| `ujust duffy-install-tools` | Install `nvtop`, `btop`, `tmux`, `ripgrep`, `fd`, `git-lfs`, and `uv` via Dakota's Homebrew |
| `ujust duffy-setup-mbufo [ref]` | Build/update `localhost/duffy-mbufo:latest` from `dardeaw/MBufo` and restart `mbufo` + `mbufo-mcp` |
| `ujust duffy-setup-comfyui [channel]` | Pull `kyuz0/amd-strix-halo-comfyui` (`latest` or `dev`) and restart `comfyui` |
| `ujust duffy-comfyui-toolbox [channel]` | Create an interactive Distrobox (`duffy-comfyui`) for custom-node development |
| `ujust duffy-setup-goose` | Write `~/.config/goose/custom_providers/mbufo.json` and `~/.config/goose/config.yaml` |
| `ujust duffy-install-goose-desktop` | Install the Vulkan-accelerated Goose Desktop Flatpak |
| `ujust duffy-tune-memory [96gb\|112gb\|120gb]` | Switch GPU GTT/TTM unified memory profile via native Dakota `bootc` local image layer |
| `ujust duffy-ai-status` | Show systemd service status and local web/API URLs |
| `ujust duffy-ai-start` / `duffy-ai-stop` | Start or stop all AI Quadlet services to reclaim 100% of RAM |
| `ujust update` | Upgrade DuffyOS atomically via `bootc upgrade` |
