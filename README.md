# MamoballDylib

Dylib injetável para **Mamoball** (Unity/IL2CPP) — executa macro `Kick()` → `PowerKick()` via botão flutuante na tela.

## Funcionalidades

- ✅ **Sem hooks** — usa `dlopen` + offsets RVA diretos (compatível iOS 17+)
- ✅ **Botão flutuante arrastável** — canto inferior direito, feedback visual, animação spring
- ✅ **Macro automática** — `Kick()` → 16ms delay → `PowerKick()`
- ✅ **Resolver robusto** — tenta `dlopen("UnityFramework")`, fallback `@executable_path`, fallback `_dyld_image_count()`
- ✅ **Constructor nativo** — `__attribute__((constructor))` carrega automaticamente
- ✅ **Assinatura ad-hoc** — roda em device com entitlements `platform-application`

## Estrutura

```
MamoballDylib/
├── Makefile              # Build com xcrun clang++
├── entitlements.xml      # Entitlements para codesign
├── build_all.sh          # Script único: compila + organiza
├── inject.sh             # Injeta dylib no IPA
├── src/
│   ├── FloatingButton.h/.mm   # Botão flutuante UI
│   └── main.mm                # Core: resolver + macro
├── dylibs/
│   ├── staging/         # Recém-compiladas (teste)
│   └── approved/        # Validadas no device
└── .github/workflows/   # CI/CD no GitHub Actions (macos-latest)
```

## Offsets (do dump.cs)

| Função | Classe | RVA |
|--------|--------|-----|
| `Kick` | `VibrationUtils` | `0x322F2B4` |
| `PowerKick` | `VibrationUtils` | `0x322F3D0` |

> **Atualize no `src/main.mm`** se o jogo receber update.

---

## Build Local (macOS)

```bash
# Pré-reqs: Xcode Command Line Tools
xcode-select --install

cd MamoballDylib
chmod +x build_all.sh
./build_all.sh
```

**Saída:** `dylibs/staging/MamoballDylib_<timestamp>_<githash>.dylib`

---

## Injetar no IPA

```bash
# Pré-reqs: insert_dylib ou optool
brew install insert_dylib optool

cd MamoballDylib
./inject.sh dylibs/staging/MamoballDylib_*.dylib /caminho/MamoBall.ipa "Seu Certificado"
```

**Saída:** `build/inject_work/MamoBall_modded.ipa`

Instale no device:
```bash
ideviceinstaller -i build/inject_work/MamoBall_modded.ipa
# ou arraste no Xcode → Devices
```

---

## CI/CD (GitHub Actions)

Push na `main` ou tag `v*` → roda no `macos-latest` → artifact `MamoballDylib-arm64.dylib` disponível por 30 dias.

```bash
git add .
git commit -m "build: dylib v1.0"
git tag v1.0.0
git push origin main --tags
```

---

## Fluxo de Validação

```
build_all.sh
     │
     ▼
dylibs/staging/MamoballDylib_20261205_143022_abc123.dylib
     │
     ├── injeta no IPA ────► testa no iPhone 13 Pro
     │                          │
     │                          ├── ✅ FUNCIONA ──► mv → dylibs/approved/
     │                          │
     │                          └── ❌ CRASH/NADA ─► ajusta offsets → rebuild
     │
     └── (opcional) GitHub Actions build automático
```

---

## Logs no Device

Conecte no Xcode → Devices → Open Console → filtre por `MamoballDylib`:

```
[MamoballDylib] Dylib carregada, agendando setup...
[MamoballDylib] UnityFramework @ 0x123456789000, Kick=0x123456abc000 PowerKick=0x123456def000
[MamoballDylib] Botão flutuante criado
[MamoballDylib] Macro executado: Kick -> PowerKick   ← ao tocar o botão
```

---

## Troubleshooting

| Sintoma | Causa | Fix |
|---------|-------|-----|
| Botão não aparece | Window não pronta | Aumenta delay no constructor (1s → 2s) |
| "UnityFramework não encontrado" | Nome do framework mudou | Ajusta `searchPaths` no `ResolveIL2CPPExports` |
| Crash ao tocar | Offset errado | Atualiza `OFFSET_KICK`/`OFFSET_POWER_KICK` no `main.mm` |
| "Funções não resolvidas" | ASLR + slide | Adiciona pattern scanner (próxima versão) |
| Codesign falha | Certificado inválido | Use `codesign -s -` (ad-hoc) ou cert válido |

---

## Próximos Passos (se precisar)

1. **Pattern Scanner** — acha funções por bytes (não quebra em update)
2. **Config externo** — offsets em `.plist` pra hot-reload sem recompilar
3. **Mais macros** — adiciona `HitGoalPost`, `Goal`, etc. no mesmo botão (long press / double tap)

---

**Bundle ID do jogo:** `com.alberun.mamoball.soccer`  
**Arquitetura:** arm64 (iPhone 13 Pro)  
**iOS mínimo:** 15.0
