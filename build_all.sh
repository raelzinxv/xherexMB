#!/bin/bash
# build_all.sh - Compila a dylib e organiza em dylibs/staging/
# Rode no macOS com Xcode Command Line Tools instalado

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
STAGING_DIR="$PROJECT_DIR/dylibs/staging"
APPROVED_DIR="$PROJECT_DIR/dylibs/approved"

mkdir -p "$STAGING_DIR" "$APPROVED_DIR"

echo "[*] Limpando build anterior..."
make -C "$PROJECT_DIR" clean

echo "[*] Compilando dylib para arm64 (iOS)..."
make -C "$PROJECT_DIR"

DYLIB="$PROJECT_DIR/MamoballDylib.dylib"
if [[ ! -f "$DYLIB" ]]; then
    echo "[ERRO] Dylib não foi gerada"
    exit 1
fi

# Verifica arquitetura
echo "[*] Verificando arquitetura..."
lipo -archs "$DYLIB"

# Nome com timestamp + git hash
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
GIT_HASH=$(git -C "$PROJECT_DIR" rev-parse --short HEAD 2>/dev/null || echo "nogit")
OUT_NAME="MamoballDylib_${TIMESTAMP}_${GIT_HASH}.dylib"

echo "[*] Movendo para staging: $OUT_NAME"
mv "$DYLIB" "$STAGING_DIR/$OUT_NAME"

echo ""
echo "=========================================="
echo "✅ BUILD CONCLUÍDO"
echo "=========================================="
echo "Dylib: $STAGING_DIR/$OUT_NAME"
echo ""
echo "Próximos passos:"
echo "  1. Injete no IPA (veja inject.sh)"
echo "  2. Teste no device"
echo "  3. Se aprovou: mv \"$STAGING_DIR/$OUT_NAME\" \"$APPROVED_DIR/\""
echo "=========================================="
