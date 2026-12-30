# herrcht-icon-kits

A repository for vector assets (SVGs) and icon-generation scripts for the **Herrcht** ecosystem (`herrcht-client` for Web/PWA, Linux, Windows, Android, and macOS).

## Structure

- `icons-kit/` — Source files (`full.svg`, `simple.svg`, `simple-fg.svg`) and icon-generation scripts (e.g., `generate-icons-v2.sh`).
- `icons-kit/out/` — Locally generated output files (ignored by Git via `.gitignore`).

## Usage

The final artifacts are generated from the base SVGs and exported to `icons-kit/out/` before being copied into the respective projects within the Herrcht ecosystem.