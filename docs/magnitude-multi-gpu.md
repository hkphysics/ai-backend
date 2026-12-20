# Magnitude multi-GPU: including an iGPU

How to run one Magnitude container across every GPU on the host, including a
shared-memory integrated GPU (iGPU) that Magnitude detects but does not
enumerate as a selectable device.

Observed with Magnitude 0.3.41 (`magnitudedev/magnitude:latest`) in Docker;
the `magnitude-vulkan` service in `compose.yaml` is the reference setup.

## How device selection works

- `magnitude devices list` enumerates only GPUs with **dedicated VRAM**
  (discrete cards), numbered 1..N. `magnitude devices set <numbers>` picks
  them; `magnitude devices set auto` restores automatic pooling.
- A **shared-memory GPU** (APU/iGPU) is detected — it appears in
  `magnitude hardware` ("shares system memory") and its memory joins the
  system-memory pool — but it is **not listed** by `devices list`, so it
  cannot be picked by number.
- Selections are stored as **physical device ids** in the config file:
  - CUDA GPU: `cuda:<uuid>`
  - Vulkan GPU: `vulkan:<uuid>` (opaque synthetic id; stable per physical GPU
    on a given host)
- Config file: `~/.magnitude/config.json` on a normal install; in the Docker
  service it is `/data/.magnitude/config.json` inside the container (stored in
  the service's named volume). Key: `devices` → `{"mode": "custom",
  "deviceIds": [...]}`. CLI/app changes apply immediately; **hand edits apply
  on the next start**.

Dead ends (verified — don't bother):

- `magnitude devices list --json` and `magnitude hardware --json` expose no
  device ids.
- `magnitude devices set <raw-id>` is rejected (`Unknown device '<id>'`).
- The container has no REST endpoint for devices (`/api/devices`,
  `/inference/devices` → not found); the app SPA is served, but device data
  comes from the CLI/config path above.

## Finding the iGPU's device id

No command prints it. Two routes work:

**Route A — copy from another Magnitude instance on the same host.**
Ids are stable per physical GPU on a host. If any other Magnitude container
(or desktop install) on the same machine already has the iGPU selected, read
its config and look at `devices.deviceIds`:

    docker exec <other-container> cat /data/.magnitude/config.json
    # non-Docker install: ~/.magnitude/config.json

The id(s) that are *not* explained by the `magnitude devices list` entries
belong to the non-enumerated GPU(s).

To map ids → GPUs: run `magnitude devices set <all listed numbers>`, then
diff the config. Each listed device's id appears; a leftover id from a
previous config belongs to the iGPU.

**Route B — the Magnitude app UI.**
Open the app (`http://127.0.0.1:<port>` for the Docker service). On hybrid
machines the device picker can show the iGPU alongside the dGPU (Magnitude
docs: "both can appear"). Enable it there; the UI writes the same config
file, so the id lands in `devices.deviceIds` — read it back as in Route A.
If your UI build doesn't list the iGPU, use Route A.

## Including the iGPU (procedure)

1. Stop the service so a shutdown-time config write can't overwrite your edit:

       docker compose stop magnitude-vulkan

2. Copy the config out, edit it, copy it back. Add the iGPU id to
   `devices.deviceIds`, keep `"mode": "custom"`, and keep everything else in
   the file (Magnitudde preserves unknown keys, but don't drop current ones):

       docker cp magnitude-vulkan:/data/.magnitude/config.json ./config.json
       # edit ./config.json
       docker cp ./config.json magnitude-vulkan:/data/.magnitude/config.json

   Resulting `devices` section:

       "devices": {
         "mode": "custom",
         "deviceIds": [
           "cuda:<nvidia-id>",
           "vulkan:<discrete-amd-id>",
           "vulkan:<igpu-id>"
         ]
       }

3. Start and verify — hand edits apply on next start:

       docker compose start magnitude-vulkan
       docker exec magnitude-vulkan magnitude hardware

   Expect `N of N GPUs active (custom)` with every GPU line `in use`, and
   `magnitude devices list` showing the enumerated GPUs `Active`.

## Caveats

- **`magnitude devices set` drops hand-pinned ids.** It rewrites `deviceIds`
  with only the numbered devices you list. After any `devices set`, re-add the
  iGPU id (step 2) and restart.
- Including the iGPU adds a compute device; its memory is system RAM, so it
  does not add VRAM. Whether a given model actually places work on it depends
  on the model and the memory available at load time.
- The config lives in the named volume: it survives restarts and container
  recreation, but not `docker volume rm`.
- One `/data` volume per Magnitude container — two containers sharing one
  volume cause the second to exit immediately.
- Ids are host-specific; re-derive them after hardware or driver changes.

## Worked example (reference host)

Ryzen 7 PRO 4750G (Renoir iGPU) + RTX 3060 Laptop + RX 590. `devices list`
shows only the RTX 3060 (1) and RX 590 (2). Pinned `deviceIds`:

    "cuda:af9ffecd-e874-dd93-d51b-57da7a1d9636"     # RTX 3060 (CUDA)
    "vulkan:00000000-0400-0000-0000-000000000000"   # RX 590 (Vulkan)
    "vulkan:00000000-0800-0000-0000-000000000000"   # Renoir iGPU (Vulkan)

How the mapping was established: `devices set 1 2` wrote the `cuda:…` and
`vulkan:…-0400-…` ids, so 0400 = RX 590; the remaining id present in the
reference instance's config (`vulkan:…-0800-…`) is the iGPU. Result:
`3 of 3 GPUs active (custom)`.

## Host prerequisites (any machine)

- Pass `/dev/dri` through and add the host's render/video group ids. Find
  them with `stat -c '%g' /dev/dri/renderD128` and `stat -c '%g'
  /dev/dri/card0`; set `RENDER_GID` / `VIDEO_GID` in `.env` (the compose
  defaults 995/82 match only the reference host).
- For NVIDIA, keep the `graphics` capability in the device reservation so the
  container receives the Vulkan ICD (`/etc/vulkan/icd.d/nvidia_icd.json`).