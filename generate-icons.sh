#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Gerador do kit de ícones do herrcht-client (a partir de SVGs mestres)
# Uso: ./generate-icons-v3.sh [cor_fundo_maskable] [maskable_scale] [ico_sizes]
# Ex.: ./generate-icons-v3.sh "#090F17" 0.72 "16,24,32,48,64,128,256"
#
# Requer:
#   - ImageMagick (magick v7 ou convert v6)
#   - rsvg-convert (librsvg2-bin) ou inkscape
#   - Opcional (recomendado para .ico): icotool (icoutils)
# ==============================================================================

BG_COLOR="${1:-#090F17}"
MASKABLE_SCALE="${2:-0.72}"
ICO_SIZES="${3:-16,24,32,48,64,128,256}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_DIR="${ROOT_DIR}/icons-kit"
SRC_DIR="${KIT_DIR}/src"
OUT_DIR="${KIT_DIR}/out"
TMP_DIR="${KIT_DIR}/tmp"

FULL_SVG="${SRC_DIR}/full.svg"
SIMPLE_SVG="${SRC_DIR}/simple.svg"
SIMPLE_FG_SVG="${SRC_DIR}/simple-fg.svg"

cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

# Detecta ImageMagick
if command -v magick >/dev/null 2>&1; then
  IM_CMD=(magick)
elif command -v convert >/dev/null 2>&1; then
  IM_CMD=(convert)
else
  echo "Erro: ImageMagick não encontrado. Instale com: sudo apt-get install -y imagemagick" >&2
  exit 1
fi

# Exige renderizador SVG fiel (evita o H sumir no fallback MSVG do ImageMagick)
SVG_RENDERER=""
if command -v rsvg-convert >/dev/null 2>&1; then
  SVG_RENDERER="rsvg"
elif command -v inkscape >/dev/null 2>&1; then
  SVG_RENDERER="inkscape"
else
  echo "Erro: instale librsvg2-bin (rsvg-convert) ou inkscape para rasterizar SVGs com fidelidade." >&2
  exit 1
fi

mkdir -p \
  "${SRC_DIR}" \
  "${OUT_DIR}/web/icons" \
  "${OUT_DIR}/windows" \
  "${OUT_DIR}/linux" \
  "${OUT_DIR}/android" \
  "${OUT_DIR}/macos" \
  "${TMP_DIR}/ico"

missing=0
for f in "${FULL_SVG}" "${SIMPLE_SVG}" "${SIMPLE_FG_SVG}"; do
  if [[ ! -s "${f}" ]]; then
    echo "Faltando ou vazio: ${f}" >&2
    missing=1
  fi
done

if [[ "${missing}" -ne 0 ]]; then
  cat >&2 <<EOF

Pastas criadas em: ${KIT_DIR}
Coloque os 3 SVGs base em ${SRC_DIR} e rode novamente:
  - full.svg       (Versão Full, fundo cheio, viewBox 1024x1024)
  - simple.svg     (Versão Simplificada, fundo cheio, viewBox 1024x1024)
  - simple-fg.svg  (Versão Simplificada sem fundo, para maskable/tray)
EOF
  exit 1
fi

raster_svg() {
  local src="$1" size="$2" out="$3"
  if [[ "${SVG_RENDERER}" == "rsvg" ]]; then
    rsvg-convert -w "${size}" -h "${size}" --keep-aspect-ratio "${src}" -o "${out}"
  else
    inkscape "${src}" --export-type=png --export-filename="${out}" -w "${size}" -h "${size}" >/dev/null 2>&1
  fi

  local mean_alpha
  mean_alpha="$("${IM_CMD[@]}" "${out}" -alpha extract -format "%[fx:mean]" info:)"
  if awk "BEGIN { exit !(${mean_alpha} <= 0.01) }"; then
    echo "Erro: ${out} saiu vazio/transparente a partir de ${src}" >&2
    exit 1
  fi
}

resize_png() {
  local src="$1" size="$2" out="$3"
  "${IM_CMD[@]}" "${src}" -alpha on -filter Lanczos -resize "${size}x${size}" -strip "${out}"
}

echo "==> Renderer SVG: ${SVG_RENDERER} | IM: ${IM_CMD[*]} | Maskable BG: ${BG_COLOR} | Scale: ${MASKABLE_SCALE}"

# ------------------------------------------------------------------------------
# 0. Mestres 1024x1024
# ------------------------------------------------------------------------------
FULL_PNG="${TMP_DIR}/full-1024.png"
SIMPLE_PNG="${TMP_DIR}/simple-1024.png"
SIMPLE_FG_PNG="${TMP_DIR}/simple-fg-1024.png"

raster_svg "${FULL_SVG}" 1024 "${FULL_PNG}"
raster_svg "${SIMPLE_SVG}" 1024 "${SIMPLE_PNG}"
raster_svg "${SIMPLE_FG_SVG}" 1024 "${SIMPLE_FG_PNG}"

# ------------------------------------------------------------------------------
# 1. Web / PWA
# ------------------------------------------------------------------------------
echo "==> Gerando ícones Web/PWA..."
resize_png "${SIMPLE_PNG}" 64 "${OUT_DIR}/web/favicon.png"
resize_png "${FULL_PNG}" 192 "${OUT_DIR}/web/icons/Icon-192.png"
resize_png "${FULL_PNG}" 512 "${OUT_DIR}/web/icons/Icon-512.png"

FG_PX="$(awk -v s="${MASKABLE_SCALE}" 'BEGIN { printf "%d", (1024 * s) }')"
"${IM_CMD[@]}" "${SIMPLE_FG_PNG}" -alpha on -filter Lanczos -resize "${FG_PX}x${FG_PX}" \
  -gravity center -background "${BG_COLOR}" -extent 1024x1024 \
  -strip "${TMP_DIR}/maskable-1024.png"

for size in 192 512; do
  resize_png "${TMP_DIR}/maskable-1024.png" "${size}" "${OUT_DIR}/web/icons/Icon-maskable-${size}.png"
done

# ------------------------------------------------------------------------------
# 2. Windows (.ico multi-resolução: Full >= 48, Simplificada <= 32)
# ------------------------------------------------------------------------------
echo "==> Gerando ícone Windows (app_icon.ico)..."
IFS=',' read -r -a ICO_ARR <<< "${ICO_SIZES}"
ICO_PNGS=()
VALID_ICO_SIZES=()
for s in "${ICO_ARR[@]}"; do
  s="${s//[[:space:]]/}"
  [[ -z "${s}" ]] && continue
  if (( s >= 48 )); then
    src_png="${FULL_PNG}"
  else
    src_png="${SIMPLE_PNG}"
  fi
  out_png="${TMP_DIR}/ico/win-${s}.png"
  resize_png "${src_png}" "${s}" "${out_png}"
  ICO_PNGS+=("${out_png}")
  VALID_ICO_SIZES+=("${s}")
done

ICO_SIZE_LIST="$(IFS=,; echo "${VALID_ICO_SIZES[*]}")"
if command -v icotool >/dev/null 2>&1; then
  icotool -c -o "${OUT_DIR}/windows/app_icon.ico" "${ICO_PNGS[@]}"
else
  "${IM_CMD[@]}" "${ICO_PNGS[@]}" -define "icon:auto-resize=${ICO_SIZE_LIST}" "${OUT_DIR}/windows/app_icon.ico"
fi

# ------------------------------------------------------------------------------
# 3. Linux (desktop + tray)
# ------------------------------------------------------------------------------
echo "==> Gerando ícones Linux..."
for s in 64 128 256 512; do
  resize_png "${FULL_PNG}" "${s}" "${OUT_DIR}/linux/herrcht-client-${s}.png"
done
resize_png "${SIMPLE_FG_PNG}" 64 "${OUT_DIR}/linux/herrcht-client-tray.png"

# ------------------------------------------------------------------------------
# 4. Android (mipmap-*)
# ------------------------------------------------------------------------------
echo "==> Gerando ícones Android..."
declare -A MIPMAPS=(
  [mdpi]=48
  [hdpi]=72
  [xhdpi]=96
  [xxhdpi]=144
  [xxxhdpi]=192
)
for density in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
  px="${MIPMAPS[$density]}"
  mkdir -p "${OUT_DIR}/android/mipmap-${density}"
  resize_png "${FULL_PNG}" "${px}" "${OUT_DIR}/android/mipmap-${density}/ic_launcher.png"
done

# ------------------------------------------------------------------------------
# 5. macOS (AppIcon.appiconset - base limpa)
# ------------------------------------------------------------------------------
echo "==> Gerando ícones macOS..."
for s in 1024 512 256 128; do
  resize_png "${FULL_PNG}" "${s}" "${OUT_DIR}/macos/app_icon_${s}.png"
done
for s in 64 32 16; do
  resize_png "${SIMPLE_PNG}" "${s}" "${OUT_DIR}/macos/app_icon_${s}.png"
done

cat <<EOF

Concluído! Arquivos gerados em: ${OUT_DIR}

Comandos para copiar para a raiz do herrcht-client:
  cp "${OUT_DIR}/web/favicon.png" web/favicon.png
  cp "${OUT_DIR}/web/icons/"*.png web/icons/
  cp "${OUT_DIR}/windows/app_icon.ico" windows/runner/resources/app_icon.ico
  for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
    cp "${OUT_DIR}/android/mipmap-\$d/ic_launcher.png" "android/app/src/main/res/mipmap-\$d/ic_launcher.png"
  done
  cp "${OUT_DIR}/macos/app_icon_"*.png macos/Runner/Assets.xcassets/AppIcon.appiconset/
EOF