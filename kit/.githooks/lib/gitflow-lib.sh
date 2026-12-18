#!/usr/bin/env bash
# gitflow-kit · funciones compartidas (git hooks, guard de IA, CLI y CI)
# Compatible con bash 3.2+ (macOS), Linux y Git Bash en Windows.

# ── Carga de configuración ───────────────────────────────────
gf_repo_root() {
  git rev-parse --show-toplevel 2>/dev/null
}

gf_load_conf() {
  local root="${1:-$(gf_repo_root)}"
  # Valores por defecto
  MAIN_BRANCH="main"
  DEVELOP_BRANCH="develop"
  BRANCH_TYPES="feature bugfix hotfix release refactor docs test chore"
  COMMIT_TYPES="feat fix hotfix refactor docs test chore release style perf ci build"
  AGENT_BRANCH_PREFIXES="copilot codex claude dependabot renovate"
  COMMIT_MAX_LEN=72
  REQUIRE_TYPE_MATCH=true
  CI_CHECK_COMMITS=true
  REQUIRED_APPROVALS=1
  if [ -n "$root" ] && [ -f "$root/.gitflow.conf" ]; then
    # shellcheck disable=SC1090,SC1091
    . "$root/.gitflow.conf"
  fi
  GF_ROOT="$root"
}

# ── Utilidades ───────────────────────────────────────────────
gf_red()    { printf '\033[31m%s\033[0m\n' "$*" >&2; }
gf_green()  { printf '\033[32m%s\033[0m\n' "$*" >&2; }
gf_yellow() { printf '\033[33m%s\033[0m\n' "$*" >&2; }

gf_in_list() { # gf_in_list valor "a b c"
  local x
  for x in $2; do [ "$x" = "$1" ] && return 0; done
  return 1
}

gf_join() { # gf_join "|" "a b c" -> a|b|c
  local sep="$1" out="" x
  for x in $2; do out="${out:+$out$sep}$x"; done
  printf '%s' "$out"
}

gf_current_branch() {
  git symbolic-ref --short -q HEAD 2>/dev/null
}

# ── Ramas ────────────────────────────────────────────────────
gf_protected_branches() {
  printf '%s %s' "$MAIN_BRANCH" "$DEVELOP_BRANCH"
}

gf_is_protected() {
  [ -n "$1" ] && gf_in_list "$1" "$(gf_protected_branches)"
}

gf_is_agent_branch() {
  local p
  for p in $AGENT_BRANCH_PREFIXES; do
    case "$1" in "$p"/?*) return 0 ;; esac
  done
  return 1
}

# Tipo de una rama: feature, bugfix, ..., protected, agent o vacío (inválida)
gf_branch_type() {
  local b="$1" t
  if gf_is_protected "$b"; then echo "protected"; return; fi
  if gf_is_agent_branch "$b"; then echo "agent"; return; fi
  for t in $BRANCH_TYPES; do
    if [ "$t" = "release" ]; then
      if [[ "$b" =~ ^release/v?[0-9]+\.[0-9]+\.[0-9]+([.-][a-z0-9.]+)?$ ]]; then echo "release"; return; fi
    else
      if [[ "$b" =~ ^${t}/[a-z0-9][a-z0-9._-]*$ ]]; then echo "$t"; return; fi
    fi
  done
  echo ""
}

gf_branch_valid() {
  [ -n "$(gf_branch_type "$1")" ]
}

gf_branch_help() {
  local base="${DEVELOP_BRANCH:-$MAIN_BRANCH}"
  cat >&2 <<EOF
  Ramas permitidas:
    feature/<descripcion>   nueva funcionalidad   (sale de $base)
    bugfix/<descripcion>    corrección de bug      (sale de $base)
    hotfix/<descripcion>    urgencia en producción (sale de $MAIN_BRANCH)
    release/<x.y.z>         preparar versión       (sale de $base)
    refactor|docs|test|chore/<descripcion>
  Solo minúsculas, números, '.', '_' y '-'.  Ej: feature/login-microsoft
  Atajo:  bash .githooks/gitflow.sh start feat "login con microsoft"
EOF
}

# Tipos de commit válidos para una rama
gf_allowed_commit_types() {
  local bt
  bt="$(gf_branch_type "$1")"
  if [ "$REQUIRE_TYPE_MATCH" != "true" ]; then echo "$COMMIT_TYPES"; return; fi
  case "$bt" in
    feature)  echo "feat test docs refactor style perf chore build ci" ;;
    bugfix)   echo "fix test docs refactor style" ;;
    hotfix)   echo "hotfix fix test docs" ;;
    release)  echo "release chore docs fix" ;;
    refactor) echo "refactor test docs style perf" ;;
    docs)     echo "docs" ;;
    test)     echo "test" ;;
    chore)    echo "chore ci build docs" ;;
    *)        echo "$COMMIT_TYPES" ;;
  esac
}

# Tipo de commit "principal" sugerido para una rama
gf_default_commit_type() {
  case "$(gf_branch_type "$1")" in
    feature) echo feat ;; bugfix) echo fix ;; hotfix) echo hotfix ;;
    release) echo release ;; refactor) echo refactor ;; docs) echo docs ;;
    test) echo test ;; chore) echo chore ;; *) echo feat ;;
  esac
}

# Ramas destino válidas para un PR desde <rama>
gf_pr_bases() {
  local b="$1" dev="${DEVELOP_BRANCH:-}" main="$MAIN_BRANCH"
  local work="${dev:-$main}"
  case "$(gf_branch_type "$b")" in
    hotfix|release) echo "$main${dev:+ $dev}" ;;
    agent)          echo "$work" ;;
    protected)
      # develop -> main (publicar) y main -> develop (sincronizar)
      if [ -n "$dev" ] && [ "$b" = "$dev" ]; then echo "$main"
      elif [ -n "$dev" ] && [ "$b" = "$main" ]; then echo "$dev"
      fi ;;
    "") echo "" ;;
    *)  echo "$work" ;;
  esac
}

# Rama desde la que se debe crear una rama de cierto tipo
gf_start_base() {
  case "$1" in
    hotfix) echo "$MAIN_BRANCH" ;;
    *)      echo "${DEVELOP_BRANCH:-$MAIN_BRANCH}" ;;
  esac
}

# ── Mensajes de commit / títulos de PR ───────────────────────
# Devuelve 0 si el texto cumple; si no, imprime el motivo en stdout.
gf_check_title() { # gf_check_title "<texto>" "<rama o vacío>"
  local msg="$1" branch="$2" types re t allowed
  types="$(gf_join '|' "$COMMIT_TYPES")"
  re="^\[(${types})\]: [^[:space:]].{3,}$"
  if ! [[ "$msg" =~ $re ]]; then
    echo "Formato inválido. Usa  [tipo]: descripción  (tipos: $(gf_join ', ' "$COMMIT_TYPES"))"
    return 1
  fi
  t="${BASH_REMATCH[1]}"
  if [ "${#msg}" -gt "$COMMIT_MAX_LEN" ]; then
    echo "La primera línea tiene ${#msg} caracteres; máximo $COMMIT_MAX_LEN."
    return 1
  fi
  if [ -n "$branch" ]; then
    allowed="$(gf_allowed_commit_types "$branch")"
    if ! gf_in_list "$t" "$allowed"; then
      echo "El tipo [$t] no corresponde a la rama '$branch'. Permitidos aquí: $(gf_join ', ' "$allowed")"
      return 1
    fi
  fi
  return 0
}

# Mensajes generados por git que no se validan
gf_is_auto_message() {
  case "$1" in
    "Merge "*|"Revert "*|"fixup! "*|"squash! "*|"amend! "*|"Initial commit"*) return 0 ;;
  esac
  return 1
}

gf_commit_examples() {
  cat >&2 <<'EOF'
  Ejemplos válidos:
    [feat]: agregar login con microsoft entra id
    [fix]: corregir cálculo de iva en la factura
    [hotfix]: restaurar conexión a la base de datos
    [docs]: documentar variables de entorno
EOF
}

# ── Activación de hooks ──────────────────────────────────────
gf_ensure_hooks_path() {
  local current
  current="$(git config --get core.hooksPath 2>/dev/null)"
  if [ "$current" != ".githooks" ] && [ -d "$(gf_repo_root)/.githooks" ]; then
    git config core.hooksPath .githooks 2>/dev/null || true
  fi
}
