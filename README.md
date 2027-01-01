# ai-backend

A self-hosted AI inference backend for a multi-GPU workstation. It serves local
LLMs (llama.cpp, Magnitude, optional Strata), image generation (ComfyUI), a
llama-swap router that unifies all backends behind one OpenAI-compatible API, plus
Open WebUI, SearXNG search, and an optional web terminal.


## Services & ports

| Service | Port | Purpose |
|---------|------|---------|
| open-webui | `3000` | Chat UI (point it at llama-swap) |
| llama-swap | `4000` | OpenAI-compatible router in front of all backends (peers in `config/llama-swap.yaml`) |
| magnitude | `10100` | Magnitude inference engine (CUDA, RTX 3060) |
| magnitude-multi | `10101` | Magnitude inference engine (CUDA + Vulkan, multi-GPU) |
| magnitude-amd | `10102` | Magnitude inference engine (RX 590 only) |
| llama | `11500` | CUDA llama.cpp server (big MoE models) |
| llama-multi | `11501` | Vulkan llama.cpp server (Renoir iGPU, long context) |
| llama-igpu | `11502` | Vulkan llama.cpp server (RX 590, small models) |
| llama-amd | `11503` | Vulkan llama.cpp server (RX 590) |
| strata | `11600` | Strata inference engine (optional — behind the `strata` profile) |
| comfyui | `8188` | Image generation |
| searxng-core | `8080` | Meta-search |
| open-terminal | — | Web terminal (internal only, no published port) |
| searxng-valkey | — | Valkey cache for SearXNG (internal only) |

All backend ports bind to `127.0.0.1` by default (see `LLAMA_BIND`,
`MAGNITUDE_BIND`, `STRATA_BIND` in `.env`). llama-swap reaches them over the
Docker network, so the published ports are only needed for direct access from
the host.

Strata is disabled by default; start it with:

```bash
docker compose --profile strata up -d strata
```

## Quick start

```bash
# 1. Configure secrets — copy and fill in real values
cp env.example .env   # or edit .env directly

# 2. Put GGUF models in ./models/llama (see "Models" below)

# 3. Start everything
make up

# 4. Check health
docker compose ps
make logs
```

Open WebUI at `http://localhost:3000`. In **Admin Settings → Connections**, add
an OpenAI-compatible server pointing at `http://llama-swap:8080/v1` with your
`INTERNAL_API_KEY` as the API key.

## Commands

The project ships a `Makefile` that wraps common Docker Compose operations:

| Command | Description |
|---------|-------------|
| `make up` | Start all services in detached mode (`docker compose up -d`) |
| `make down` | Stop and remove all containers (`docker compose down`) |
| `make logs` | Follow live logs for the whole stack (`docker compose logs -f`) |
| `make pull` | Pull images for all services |
| `make stratamon` | Open an interactive Strata monitor inside the strata container |

Per-service variants exist for every target: `make up.llama-swap`,
`make logs.llama`, `make restart.comfyui`, `make down.searxng-core`, ...
You can always fall back to raw `docker compose` commands if you need finer
control.

### Image-generation toggle

ComfyUI shares the RTX 3060 with the inference backends, so it is opt-in.
The `images-on` and `images-off` targets switch between two VRAM modes:

- **`make images-on`** starts ComfyUI on port `8188` and activates the
  llama-swap `images-on` profile. That profile pins the `interactive-coding`
  selector to the `magnitude_reserve` peer, keeping interactive coding on the
  VRAM-reserved Magnitude container while image generation runs.
- **`make images-off`** stops ComfyUI and deactivates that llama-swap profile.
  The `interactive-coding` selector then uses its normal spillover order:
  `magnitude` first, then `magnitude_amd` and `magnitude_igpu`.

ComfyUI belongs to the `images` compose profile, so a plain `make up` does not
start it by itself. It runs with `--lowvram` and
`COMFYUI_VRAM_HEADROOM` (9 GB by default), which reserves GPU memory for other
applications. The `magnitude-reserve` service always runs and reserves 3 GB of
RTX 3060 VRAM; see `config/magnitude-reserve.json`.

Both targets use `docker compose --profile images` for ComfyUI and call the
llama-swap API from inside the router container, so no host-side `.env`
sourcing or port configuration is needed. Use the `interactive-coding`
virtual model in clients to get this routing behavior.

## Models

GGUF files live in `./models/llama` (mounted read-only into the llama.cpp
servers; Strata mounts the same tree). Each model needs a section in
`models/llama/models.ini`; the section name is what clients request via
llama-swap (`llama/<name>`, `llama_multi/<name>`, etc. — peer names match
the old LiteLLM family names).

- **MoE models** (e.g. Qwen4-35B-A3B): use `cpu-moe = true` with
  `moe-cache-mib` to keep hot experts on GPU — needs ~26 GB+ free system RAM.
- **Dense models**: set `n_gpu_layers = 99` and let them fit in VRAM.
- KV cache is quantized to `q8_0` globally to save VRAM for longer contexts.

Retired models are kept in `models/inactive/` (not mounted by default). To
bring one back, move the GGUF into `models/llama/` and add a section to
`models/llama/models.ini`.

Magnitude models live in `./models/magnitude` (mounted into the three
magnitude containers via `MAGNITUDE_CPP_MODEL_DIR`).

## Configuration files

| File | Purpose |
|------|---------|
| `compose.yaml` | The single source of truth for all services |
| `.env` | Secrets and host-specific overrides (never commit) |
| `env.example` | Template for `.env` with all supported variables |
| `config/llama-swap.yaml` | Router peers, model discovery, and API keys; backends referenced by service name |
| `config/searxng-settings.yml` | SearXNG search engine settings |
| `config/magnitude*.json` | Magnitude GPU/device configs (one per container) |
| `models/llama/models.ini` | llama.cpp model presets |
| `docs/magnitude-multi-gpu.md` | How to run Magnitude across all three GPUs |

## Environment variables

See `env.example` for the full list. The important ones:

- `INTERNAL_API_KEY` — shared secret used by llama-swap, llama.cpp servers,
  Magnitude, Strata, and open-terminal. Set a single strong value.
- `HF_TOKEN` — Hugging Face token, used by the llama.cpp servers to fetch
  models.
- `LLAMA_BIND`, `MAGNITUDE_BIND`, `STRATA_BIND` — host bind address for
  the published backend ports (default `127.0.0.1`).

## Troubleshooting

**CUDA OOM** — reduce `moe-cache-mib` in `models/llama/models.ini`, or
lower `ctx-size`. Check `docker compose logs llama`.

**Slow generation** — MoE models need ~26 GB+ system RAM and fast (NVMe) model
storage. Verify the model is fully loaded (`n_gpu_layers = 99`).

**Model not loading** — confirm the GGUF exists in `models/llama/` and the
path in `models/llama/models.ini` matches. Restart with
`docker compose restart llama`.

**Magnitude multi-GPU** — see `docs/magnitude-multi-gpu.md` for device
selection, including pinning the shared-memory iGPU by device id.

**Port already in use** — change the host port via the env vars above
(`LLAMA_PORT`, `MAGNITUDE_PORT`, `OPEN_WEBUI_PORT`, ...).