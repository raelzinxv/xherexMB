#!/bin/bash
# inject.sh - Injeta a dylib no IPA do Mamoball
# Uso: ./inject.sh <caminho_da_dylib> <caminho_do_ipa_original> [certificado]

set -euo pipefail

DYLIB_PATH="${1:-}"
IPA_PATH="${2:-}"
CERT="${3:-}"

if [[ -z "$DYLIB_PATH" || -z "$IPA_PATH" ]]; then
    echo "Uso: $0 <dylib> <ipa_original> [certificado]"
    echo "Exemplo: $0 dylibs/staging/MamoballDylib_20261205_123456_abc123.dylib MamoBall.ipa \"iPhone Developer: Meu Nome (ABC123)\""
    exit 1
fi

if [[ ! -f "$DYLIB_PATH" ]]; then
    echo "[ERRO] Dylib não encontrada: $DYLIB_PATH"
    exit 1
fi

if [[ ! -f "$IPA_PATH" ]]; then
    echo "[ERRO] IPA não encontrado: $IPA_PATH"
    exit 1
fi

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK_DIR="$PROJECT_DIR/build/inject_work"
OUTPUT_IPA="${IPA_PATH%.ipa}_modded.ipa"

echo "[*] Limpando workspace..."
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"

echo "[*] Extraindo IPA..."
unzip -q "$IPA_PATH" -d "$WORK_DIR"

APP_DIR=$(find "$WORK_DIR/Payload" -name "*.app" -type d | head -1)
if [[ -z "$APP_DIR" ]]; then
    echo "[ERRO] .app não encontrado no IPA"
    exit 1
fi

echo "[*] App encontrado: $APP_DIR"

# Copia dylib para Frameworks
FRAMEWORKS_DIR="$APP_DIR/Frameworks"
mkdir -p "$FRAMEWORKS_DIR"
cp "$DYLIB_PATH" "$FRAMEWORKS_DIR/MamoballDylib.dylib"

# Assina a dylib
ENTITLEMENTS="$PROJECT_DIR/entitlements.xml"
if [[ -n "$CERT" ]]; then
    echo "[*] Assinando dylib com certificado: $CERT"
    codesign -f -s "$CERT" --entitlements "$ENTITLEMENTS" "$FRAMEWORKS_DIR/MamoballDylib.dylib"
else
    echo "[*] Assinando dylib ad-hoc"
    codesign -f -s - --entitlements "$ENTITLEMENTS" "$FRAMEWORKS_DIR/MamoballDylib.dylib"
fi

# Injeta load command
BINARY="$APP_DIR/$(basename "$APP_DIR" .app)"
echo "[*] Injetando load command no binário: $BINARY"

if command -v insert_dylib >/dev/null 2>&1; then
    insert_dylib --all-yes "@executable_path/Frameworks/MamoballDylib.dylib" "$BINARY"
elif command -v optool >/dev/null 2>&1; then
    optool install -c load -p "@executable_path/Frameworks/MamoballDylib.dylib" -t "$BINARY"
else
    echo "[ERRO] insert_dylib ou optool não encontrado. Instale: brew insert_dylib optool"
    exit 1
fi

# Assina o binário principal
if [[ -n "$CERT" ]]; then
    echo "[*] Reassinando binário principal..."
    codesign -f -s "$CERT" --entitlements "$ENTITLEMENTS" "$BINARY"
else
    echo "[*] Reassinando binário principal (ad-hoc)..."
    codesign -f -s - --entitlements "$ENTITLEMENTS" "$BINARY"
fi

# Reempacota
echo "[*] Criando IPA modificado: $OUTPUT_IPA"
cd "$WORK_DIR"
zip -qr "$OUTPUT_IPA" Payload

echo ""
echo "=========================================="
echo "✅ IPA MODIFICADO CRIADO"
echo "=========================================="
echo "Arquivo: $WORK_DIR/$OUTPUT_IPA"
echo ""
echo "Instale no device:"
echo "  ideviceinstaller -i \"$WORK_DIR/$OUTPUT_IPA\""
echo "  # ou arraste no Xcode / Apple Configurator"
echo "=========================================="
