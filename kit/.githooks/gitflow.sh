#!/usr/bin/env bash
# gitflow-kit · CLI para personas y agentes de IA
#   bash .githooks/gitflow.sh help
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/gitflow-lib.sh"
gf_load_conf
gf_ensure_hooks_path

die() { gf_red "✖ $*"; exit 1; }

has_remote() { git remote get-url origin >/dev/null 2>&1; }

slugify() {
  # Reemplazos explícitos (funciona también con locale POSIX / Git Bash)
  printf '%s' "$*" \
    | sed -e 's/á/a/g; s/à/a/g; s/ä/a/g; s/â/a/g; s/Á/a/g; s/À/a/g; s/Ä/a/g; s/Â/a/g; s/é/e/g; s/è/e/g; s/ë/e/g; s/ê/e/g; s/É/e/g; s/È/e/g; s/Ë/e/g; s/Ê/e/g; s/í/i/g; s/ì/i/g; s/ï/i/g; s/î/i/g; s/Í/i/g; s/Ì/i/g; s/Ï/i/g; s/Î/i/g; s/ó/o/g; s/ò/o/g; s/ö/o/g; s/ô/o/g; s/Ó/o/g; s/Ò/o/g; s/Ö/o/g; s/Ô/o/g; s/ú/u/g; s/ù/u/g; s/ü/u/g; s/û/u/g; s/Ú/u/g; s/Ù/u/g; s/Ü/u/g; s/Û/u/g; s/ñ/n/g; s/Ñ/n/g; s/ç/c/g; s/Ç/c/g' \
    | tr '[:upper:]' '[:lower:]' \
    | sed -e 's/[^a-z0-9._-]/-/g' -e 's/--*/-/g' -e 's/^-//' -e 's/-$//' | cut -c1-50 | sed 's/-$//'
}

type_to_prefix() {
  case "$1" in
    feat|feature)   echo feature ;;
    fix|bug|bugfix) echo bugfix ;;
    hotfix)         echo hotfix ;;
    release)        echo release ;;
    refactor)       echo refactor ;;
    docs|doc)       echo docs ;;
    test|tests)     echo test ;;
    chore|ci|build) echo chore ;;
    *) echo "" ;;
  esac
}

cmd_help() {
  cat <<EOF
gitflow-kit · Git Flow con PR obligatorio

  start <tipo> "<descripcion>"   Crea la rama correcta desde su base actualizada
                                 tipos: feat fix hotfix release refactor docs test chore
                                 ej:  start feat "login con microsoft"
                                      start release 1.4.0
  pr ["[tipo]: titulo"]          Sube la rama y abre el/los PR con la base correcta
                                 (hotfix y release abren PR a $MAIN_BRANCH${DEVELOP_BRANCH:+ y a $DEVELOP_BRANCH})
  check                          Valida la rama actual y los commits que aún no están en la base
  setup                          Activa los hooks en este clon (core.hooksPath=.githooks)
  protect [--solo]               Protege $MAIN_BRANCH${DEVELOP_BRANCH:+ y $DEVELOP_BRANCH} en GitHub (requiere gh y ser admin)
  doctor                         Diagnostica la instalación

Reglas: rama <tipo>/<desc> → commits "[tipo]: desc" → PR → aprobación → merge (lo hace una persona).
EOF
}

cmd_setup() {
  git config core.hooksPath .githooks
  chmod +x "$HERE"/pre-commit "$HERE"/commit-msg "$HERE"/pre-push "$HERE"/*.sh 2>/dev/null || true
  gf_green "✔ Hooks activos (core.hooksPath=.githooks)"
}

cmd_start() {
  [ $# -ge 2 ] || die "Uso: start <tipo> \"<descripcion>\"   ej: start feat \"login con microsoft\""
  local prefix desc base name
  prefix="$(type_to_prefix "$1")"; shift
  [ -n "$prefix" ] || die "Tipo desconocido. Usa: feat fix hotfix release refactor docs test chore"
  gf_in_list "$prefix" "$BRANCH_TYPES" || die "El tipo '$prefix' no está habilitado en .gitflow.conf"
  if [ "$prefix" = "release" ]; then
    desc="${1#v}"
  else
    desc="$(slugify "$*")"
  fi
  [ -n "$desc" ] || die "La descripción quedó vacía."
  name="$prefix/$desc"
  gf_branch_valid "$name" || { gf_branch_help; die "Nombre resultante inválido: $name"; }

  base="$(gf_start_base "$prefix")"
  if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then
    gf_yellow "• Tienes cambios sin commit: se llevarán a la nueva rama."
  fi
  if has_remote; then
    git fetch origin "$base" --quiet 2>/dev/null || gf_yellow "• No se pudo actualizar origin/$base (¿existe en el remoto?)"
  fi
  local start_point="$base"
  if git rev-parse -q --verify "origin/$base" >/dev/null; then start_point="origin/$base"
  elif ! git rev-parse -q --verify "$base" >/dev/null; then
    die "La rama base '$base' no existe. Créala primero (ej: git branch $base $MAIN_BRANCH && git push -u origin $base)"
  fi
  git switch --no-track -c "$name" "$start_point" 2>/dev/null || git checkout -b "$name" "$start_point" || die "No se pudo crear $name"
  gf_green "✔ Rama $name creada desde $start_point"
  echo "  Siguiente: haz tus cambios y  git commit -m \"[$(gf_default_commit_type "$name")]: ...\"  luego  bash .githooks/gitflow.sh pr"
}

# Commits de la rama actual que no están en su base
pending_commits() {
  local base="$1"; local ref="$base"
  git rev-parse -q --verify "origin/$base" >/dev/null && ref="origin/$base"
  git log --format='%s' "$ref..HEAD" 2>/dev/null
}

cmd_check() {
  local branch bases first errors=0 subj reason
  branch="$(gf_current_branch)"
  [ -n "$branch" ] || die "HEAD desacoplado."
  if gf_is_protected "$branch"; then
    gf_yellow "• Estás en '$branch' (protegida). Crea una rama: start <tipo> \"descripcion\""; return 1
  fi
  gf_branch_valid "$branch" || { gf_branch_help; die "La rama '$branch' no cumple el Git Flow."; }
  gf_green "✔ Rama '$branch' válida ($(gf_branch_type "$branch"))"
  bases="$(gf_pr_bases "$branch")"; first="${bases%% *}"
  echo "  PR hacia: $bases"
  while IFS= read -r subj; do
    [ -z "$subj" ] && continue
    gf_is_auto_message "$subj" && continue
    if reason="$(gf_check_title "$subj" "$branch")"; then
      echo "  ✔ $subj"
    else
      gf_red "  ✖ $subj → $reason"; errors=$((errors+1))
    fi
  done <<<"$(pending_commits "$first")"
  [ $errors -eq 0 ] || die "$errors commit(s) inválidos. Corrígelos con: git commit --amend  o  git rebase -i"
}

cmd_pr() {
  command -v gh >/dev/null 2>&1 || die "Necesitas GitHub CLI (gh): https://cli.github.com  y luego: gh auth login"
  local branch title bases b url default_type first_subject
  branch="$(gf_current_branch)"
  [ -n "$branch" ] || die "HEAD desacoplado."
  gf_is_protected "$branch" && die "Estás en '$branch'. Los PR se abren desde una rama de trabajo."
  gf_branch_valid "$branch" || { gf_branch_help; die "La rama '$branch' no cumple el Git Flow."; }
  cmd_check || exit 1

  bases="$(gf_pr_bases "$branch")"
  title="${1:-}"
  if [ -z "$title" ]; then
    first_subject="$(pending_commits "${bases%% *}" | tail -n 1)"
    default_type="$(gf_default_commit_type "$branch")"
    if [ -n "$first_subject" ] && gf_check_title "$first_subject" "$branch" >/dev/null; then
      title="$first_subject"
    else
      title="[$default_type]: ${branch#*/}"
      title="$(printf '%s' "$title" | tr '-' ' ')"
    fi
  fi
  reason="$(gf_check_title "$title" "$branch")" || die "Título inválido: $title → $reason"

  git push -u origin "$branch" || die "Falló el push de '$branch'."

  local body
  body="$(cat <<EOF
## Qué cambia
$(pending_commits "${bases%% *}" | sed 's/^/- /')

## Por qué
<!-- contexto / issue relacionado -->

## Cómo probar
<!-- pasos para validar -->

## Checklist
- [ ] Rama y commits siguen el Git Flow
- [ ] Probado localmente
- [ ] Documentación actualizada si aplica

> PR creado con gitflow-kit. Requiere aprobación antes del merge.
EOF
)"
  for b in $bases; do
    if url="$(gh pr view "$branch" --json url,baseRefName -q "select(.baseRefName==\"$b\") | .url" 2>/dev/null)" && [ -n "$url" ]; then
      gf_yellow "• Ya existe PR hacia $b: $url"; continue
    fi
    url="$(gh pr create --head "$branch" --base "$b" --title "$title" --body "$body")" || die "No se pudo crear el PR hacia $b"
    gf_green "✔ PR hacia $b: $url"
  done
  echo "  El merge lo hace una persona después de aprobar el PR."
}

cmd_protect() {
  bash "$HERE/protect-branches.sh" "$@"
}

cmd_doctor() {
  local ok=0
  echo "gitflow-kit doctor"
  [ "$(git config --get core.hooksPath)" = ".githooks" ] && echo "  ✔ core.hooksPath=.githooks" || { echo "  ✖ hooks inactivos → bash .githooks/gitflow.sh setup"; ok=1; }
  for f in pre-commit commit-msg pre-push ai-guard.sh; do
    [ -x "$HERE/$f" ] && echo "  ✔ $f ejecutable" || { echo "  ✖ $f no ejecutable → chmod +x .githooks/$f"; ok=1; }
  done
  [ -f "$GF_ROOT/.claude/settings.json" ] && grep -q ai-guard "$GF_ROOT/.claude/settings.json" && echo "  ✔ Claude Code hook" || echo "  • Claude Code hook no configurado"
  [ -f "$GF_ROOT/.codex/hooks.json" ] && grep -q ai-guard "$GF_ROOT/.codex/hooks.json" && echo "  ✔ Codex hook (confía en él con /hooks en Codex)" || echo "  • Codex hook no configurado"
  [ -f "$GF_ROOT/.github/hooks/gitflow.json" ] && echo "  ✔ Copilot hook" || echo "  • Copilot hook no configurado"
  [ -f "$GF_ROOT/.github/workflows/gitflow-check.yml" ] && echo "  ✔ Workflow CI gitflow-check" || echo "  • Workflow CI no instalado"
  command -v gh >/dev/null 2>&1 && echo "  ✔ gh instalado" || echo "  • gh no instalado (necesario para 'pr' y 'protect')"
  if [ -n "$DEVELOP_BRANCH" ] && ! git rev-parse -q --verify "$DEVELOP_BRANCH" >/dev/null && ! git rev-parse -q --verify "origin/$DEVELOP_BRANCH" >/dev/null; then
    echo "  • No existe '$DEVELOP_BRANCH'. Créala: git branch $DEVELOP_BRANCH $MAIN_BRANCH && git push -u origin $DEVELOP_BRANCH"
  fi
  return $ok
}

case "${1:-help}" in
  help|-h|--help) cmd_help ;;
  setup)   cmd_setup ;;
  start)   shift; cmd_start "$@" ;;
  check)   cmd_check ;;
  pr)      shift; cmd_pr "$@" ;;
  protect) shift; cmd_protect "$@" ;;
  doctor)  cmd_doctor ;;
  *) cmd_help; exit 1 ;;
esac
