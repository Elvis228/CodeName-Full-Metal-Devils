# Stage 0 — Preflight record

Recorded 2026-12-13 01:25 UTC by the build agent. Values below are observed, not assumed.

## Host

| Item | Observed |
| --- | --- |
| Execution context | Managed cloud container (ephemeral), no attached user machine |
| OS | Ubuntu 24.04.5 LTS, Linux 6.18.44 x86_64 |
| CPU | Intel Xeon @ 2.30 GHz, 4 logical cores |
| RAM | 15 GiB, no swap |
| Disk | 61 GB free on `/` at start |
| GPU | **None.** No `/dev/dri`, no PCI GPU. Rendering uses Mesa llvmpipe (CPU) |
| Display | No physical display. `Xvfb` + `xvfb-run` available |
| Audio | No sound card; Godot falls back to the dummy audio driver (audio is generated and wired but cannot be heard here) |
| OpenGL | Mesa 25.2.8 llvmpipe (system package) |
| Vulkan | Loader `libvulkan1 1.3.275` present, **no ICD installed system-wide** |
| Python | 3.13.18 (`/usr/local/bin/python3`), numpy 2.5.3, Pillow 13.0.0 |
| Other tools | git 2.43.0, ffmpeg 6.1.1, ImageMagick 6.9.12, Node 22 |
| Not installed | Godot, Blender (both obtained locally, see below) |

## Network and permissions

- Outbound HTTPS through an allow-listed proxy: github.com release downloads, pypi.org, archive.ubuntu.com work.
  polyhaven.com, ambientcg.com, quaternius.com, makehuman servers and download.blender.org are **not** reachable.
- Running as root inside the container. Per the brief, nothing was installed system-wide: all tools live in the
  git-ignored `.tools/` directory and are restored by `tools/bootstrap.sh`.
- Repository `elvis228/codename-full-metal-devils` is **public**. Per the brief: local commits only, no push
  without El's approval, private lore originals never committed.

## Toolchain obtained (all project-local)

| Tool | Version | Source | Integrity |
| --- | --- | --- | --- |
| Godot (editor/runtime) | 4.7.2-stable official (`ed1daf0bf`) | github.com/godotengine/godot release asset | SHA-512 matched official `SHA512-SUMS.txt` |
| Blender as Python module (`bpy`) | 5.3.1, cp313 manylinux_2_28 | PyPI (Blender Foundation) | SHA-256 matched PyPI metadata |
| Mesa lavapipe Vulkan ICD | 25.2.8-0ubuntu0.24.04.5 (matches installed Mesa) | archive.ubuntu.com `mesa-vulkan-drivers` deb, extracted with `dpkg-deb -x` | SHA-256 matched Ubuntu noble-updates `Packages` index |

## Render smoke test

`Godot 4.7.2` launched under Xvfb with `VK_ICD_FILENAMES` pointing at the local lavapipe ICD:

```
Vulkan 1.4.318 - Forward+ - Using Device #0: Unknown - llvmpipe (LLVM 20.1.2, 256 bits)
IMG (1280, 720) llvmpipe (LLVM 20.1.2, 256 bits) | 1.4.318 | forward_plus
```

A test PNG was saved and visually inspected (lit box on grey). **Conclusion:** the real Forward+ renderer runs, so
screenshots show the true shading pipeline. Frame rates measured here are CPU software-rendering rates and are
**not** representative of a GPU reference PC; the runtime performance gate cannot be passed or failed on this host.

## Source material

- Provided: `NOEN_CLAUDE_MASTER_PROMPT.md` and `NOEN_Production_Brief.docx` (same scope; docx text checked).
- Not provided: the four original drafts. The private Google Drive links in the brief were **not** accessed
  (the brief requires explicit authorisation). The in-brief digest is used and every entity is marked accordingly.
