#!/usr/bin/env bash
# gitflow-kit · instalador
#
# Uso (desde el repo donde lo quieres instalar):
#   curl -fsSL https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.sh | bash
#   bash /ruta/a/gitflow-kit/install.sh [directorio-del-repo] [--commit] [--no-branch]
#
#   --commit      hace el commit "[chore]: instalar gitflow-kit" automáticamente
#   --no-branch   no crea la rama chore/instalar-gitflow-kit (instala en la rama actual)
#
# Es idempotente: puedes volver a ejecutarlo para actualizar el kit.
set -euo pipefail

KIT_REPO="${GITFLOW_KIT_REPO:-https://github.com/franklincaza/gitflow-kit.git}"
KIT_REF="${GITFLOW_KIT_REF:-main}"

TARGET="."
DO_COMMIT=false
DO_BRANCH=true
for a in "$@"; do
  case "$a" in
    --commit) DO_COMMIT=true ;;
    --no-branch) DO_BRANCH=false ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) TARGET="$a" ;;
  esac
done

say()  { printf '\033[36m›\033[0m %s\n' "$*"; }
ok()   { printf '\033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '\033[33m•\033[0m %s\n' "$*"; }
die()  { printf '\033[31m✖\033[0m %s\n' "$*" >&2; exit 1; }

# ── Ubicar el kit (local o descargándolo) ────────────────────
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
if [ -n "$SCRIPT_DIR" ] && [ -d "$SCRIPT_DIR/kit/.githooks" ]; then
  KIT="$SCRIPT_DIR/kit"
else
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  say "Descargando gitflow-kit ($KIT_REF)…"
  git clone --quiet --depth 1 --branch "$KIT_REF" "$KIT_REPO" "$TMP/gitflow-kit" || die "No se pudo clonar $KIT_REPO"
  KIT="$TMP/gitflow-kit/kit"
fi

# ── Repo destino ─────────────────────────────────────────────
cd "$TARGET"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "'$TARGET' no es un repositorio git (ejecuta git init primero)."
cd "$ROOT"
say "Instalando gitflow-kit en $ROOT"

. "$KIT/.githooks/lib/gitflow-lib.sh"
if [ -f .gitflow.conf ]; then gf_load_conf "$ROOT"; else gf_load_conf "$KIT"; fi

# Instalar en una rama de trabajo (el propio kit prohíbe commits en main/develop)
branch="$(git symbolic-ref --short -q HEAD || true)"
if $DO_BRANCH && git rev-parse -q --verify HEAD >/dev/null && gf_is_protected "$branch"; then
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    warn "Tienes cambios sin commit en '$branch'; se llevarán a la rama de instalación."
  fi
  git switch -c chore/instalar-gitflow-kit 2>/dev/null || git switch chore/instalar-gitflow-kit
  ok "Rama chore/instalar-gitflow-kit"
fi

copy() { # copy <ruta-relativa>
  mkdir -p "$(dirname "$1")"
  cp "$KIT/$1" "$1"
}

# Inserta o reemplaza el bloque <!-- gitflow-kit:start --> … <!-- gitflow-kit:end -->
merge_block() {
  local f="$1" tmp
  if [ ! -f "$f" ]; then copy "$f"; ok "$f creado"; return; fi
  tmp="$(mktemp)"
  if grep -q 'gitflow-kit:start' "$f"; then
    awk -v kit="$KIT/$f" '
      /gitflow-kit:start/ { while ((getline line < kit) > 0) print line; skip=1; next }
      /gitflow-kit:end/   { skip=0; next }
      !skip { print }' "$f" > "$tmp"
    mv "$tmp" "$f"; ok "$f actualizado (bloque gitflow-kit)"
  else
    { cat "$f"; printf '\n'; cat "$KIT/$f"; } > "$tmp"
    mv "$tmp" "$f"; ok "$f: se agregó la sección gitflow-kit"
  fi
}

# Agrega el hook PreToolUse a un JSON existente sin tocar lo demás
merge_json() {
  local f="$1" py=""
  if [ ! -f "$f" ]; then copy "$f"; ok "$f creado"; return; fi
  if grep -q 'ai-guard.sh' "$f"; then ok "$f ya tiene el hook"; return; fi
  for c in python3 python; do command -v "$c" >/dev/null 2>&1 && { py="$c"; break; }; done
  if [ -n "$py" ]; then
    "$py" - "$f" "$KIT/$f" <<'PY'
import json, sys
dst, src = sys.argv[1], sys.argv[2]
with open(dst, encoding="utf-8") as fh: d = json.load(fh)
with open(src, encoding="utf-8") as fh: s = json.load(fh)
hooks = d.setdefault("hooks", {})
for event, entries in s["hooks"].items():
    hooks.setdefault(event, []).extend(entries)
with open(dst, "w", encoding="utf-8") as fh:
    json.dump(d, fh, indent=2, ensure_ascii=False); fh.write("\n")
PY
    ok "$f: hook agregado"
  elif command -v jq >/dev/null 2>&1; then
    jq -s '.[0] * {hooks: ((.[0].hooks // {}) as $a | .[1].hooks | to_entries | reduce .[] as $e ($a; .[$e.key] = ((.[$e.key] // []) + $e.value)))}' "$f" "$KIT/$f" > "$f.tmp" && mv "$f.tmp" "$f"
    ok "$f: hook agregado"
  else
    warn "$f existe y no hay python ni jq para fusionarlo. Copia a mano el bloque de $KIT/$f"
  fi
}

# 1. Scripts y hooks (siempre se actualizan: son del kit)
for f in pre-commit commit-msg pre-push ai-guard.sh gitflow.sh ci-check.sh protect-branches.sh lib/gitflow-lib.sh; do
  copy ".githooks/$f"
done
chmod +x .githooks/pre-commit .githooks/commit-msg .githooks/pre-push .githooks/*.sh .githooks/lib/*.sh
ok ".githooks/ (pre-commit, commit-msg, pre-push, ai-guard, CLI)"

# 2. Configuración del proyecto (no se sobrescribe)
if [ -f .gitflow.conf ]; then ok ".gitflow.conf existente se conserva"; else copy .gitflow.conf; ok ".gitflow.conf creado"; fi

# 3. Instrucciones para agentes (bloque con marcadores)
merge_block AGENTS.md
merge_block CLAUDE.md
merge_block .github/copilot-instructions.md

# 4. Hooks de agentes
merge_json .claude/settings.json
merge_json .codex/hooks.json
copy .github/hooks/gitflow.json; ok ".github/hooks/gitflow.json (Copilot)"

# 5. GitHub: workflow y plantilla de PR
copy .github/workflows/gitflow-check.yml; ok ".github/workflows/gitflow-check.yml"
if [ -f .github/pull_request_template.md ]; then ok "plantilla de PR existente se conserva"; else copy .github/pull_request_template.md; ok ".github/pull_request_template.md"; fi

# 6. Finales de línea LF para los scripts (Windows)
if ! grep -qs 'gitflow-kit' .gitattributes; then
  printf '\n# gitflow-kit: los hooks deben tener finales de línea LF\n.githooks/** text eol=lf\n' >> .gitattributes
  ok ".gitattributes (eol=lf para .githooks)"
fi

# 7. Activar los hooks en este clon
if [ -d .husky ]; then
  warn "Detecté Husky (.husky/). core.hooksPath apuntará a .githooks; agrega tus hooks de Husky allí o llama a .githooks/* desde .husky/*."
fi
git config core.hooksPath .githooks
ok "core.hooksPath=.githooks"

git add .githooks .gitflow.conf AGENTS.md CLAUDE.md .github .claude .codex .gitattributes 2>/dev/null || true
if $DO_COMMIT; then
  git commit -q -m "[chore]: instalar gitflow-kit" && ok "Commit: [chore]: instalar gitflow-kit"
fi

cur="$(git symbolic-ref --short -q HEAD || echo '?')"
cat <<EOF

────────────────────────────────────────────────────────────
 gitflow-kit instalado en la rama '$cur'
────────────────────────────────────────────────────────────
 Siguientes pasos:
EOF
$DO_COMMIT || echo "  1. git commit -m \"[chore]: instalar gitflow-kit\""
cat <<EOF
  2. bash .githooks/gitflow.sh pr                  (abre el PR de instalación)
  3. Después del merge, si usas develop:
       git switch $MAIN_BRANCH && git pull && git branch $DEVELOP_BRANCH && git push -u origin $DEVELOP_BRANCH
  4. bash .githooks/gitflow.sh protect [--solo]    (protege ramas en GitHub)
  5. Cada desarrollador, al clonar:  bash .githooks/gitflow.sh setup
     (los agentes IA lo activan solos la primera vez que ejecutan un comando)
  6. Codex: abre /hooks y marca como confiable el hook del proyecto.
EOF
