#!/usr/bin/env bash
# gitflow-kit · guard para agentes de IA (Claude Code, Codex, GitHub Copilot CLI/agent)
#
# Se ejecuta ANTES de que el agente corra un comando de terminal (hook PreToolUse).
# Lee el JSON del evento por stdin y bloquea con exit 2 + motivo en stderr,
# que es el contrato común de las tres herramientas.
#
# Bloquea: commit/merge en ramas protegidas, push a ramas protegidas, force push
# a protegidas, --no-verify, desactivar hooks, ramas con nombre inválido,
# `gh pr merge`, PRs con título o rama destino incorrectos, y quitar protecciones.

payload="$(cat)"

# ── 1. Extraer nombre de herramienta, comando y cwd ──────────
extract() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$payload" | jq -r '
      def args: (.toolArgs // {}) | (if type=="string" then (try fromjson catch {command: .}) else . end);
      [ (.tool_name // .toolName // ""),
        (.tool_input.command // (args | .command // .cmd // .script // "") ),
        (.cwd // "") ] | map(tostring | @base64) | join(",")' 2>/dev/null && return
  fi
  local py
  for py in python3 python; do
    if command -v "$py" >/dev/null 2>&1; then
      printf '%s' "$payload" | "$py" -c '
import sys, json, base64
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(1)
a = d.get("toolArgs") or {}
if isinstance(a, str):
    try: a = json.loads(a)
    except Exception: a = {"command": a}
ti = d.get("tool_input") or {}
cmd = ti.get("command") if isinstance(ti, dict) else None
if not cmd and isinstance(a, dict):
    cmd = a.get("command") or a.get("cmd") or a.get("script") or ""
vals = [d.get("tool_name") or d.get("toolName") or "", cmd or "", d.get("cwd") or ""]
print(",".join(base64.b64encode(str(v).encode()).decode() for v in vals))
' 2>/dev/null && return
    fi
  done
  return 1
}

b64d() { printf '%s' "$1" | base64 -d 2>/dev/null || printf '%s' "$1" | base64 --decode 2>/dev/null; }

if parsed="$(extract)" && [ -n "$parsed" ]; then
  IFS=, read -r t_b64 c_b64 d_b64 <<<"$parsed"
  tool="$(b64d "$t_b64")"; cmd="$(b64d "$c_b64")"; cwd="$(b64d "$d_b64")"
else
  # Sin jq ni python: extracción aproximada con sed
  raw="$(printf '%s' "$payload" | tr '\n' ' ' | sed 's/\\"/"/g')"
  tool="$(printf '%s' "$raw" | sed -n 's/.*"tool_\{0,1\}[nN]ame"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
  cmd="$(printf '%s' "$raw" | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's/\\n/\n/g')"
  cwd="$(printf '%s' "$raw" | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
fi

# Solo nos interesan herramientas de terminal
case "$tool" in
  ""|Bash|bash|shell|Shell|powershell|PowerShell|run_shell_command|local_shell|exec_command|run_in_terminal) ;;
  *) exit 0 ;;
esac
[ -z "$cmd" ] && exit 0

# ── 2. Contexto del repo ─────────────────────────────────────
if [ -n "$cwd" ] && [ -d "$cwd" ]; then cd "$cwd" 2>/dev/null || exit 0; fi
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/gitflow-lib.sh"
gf_load_conf
gf_ensure_hooks_path                     # activa los git hooks si el dev no lo hizo
branch="$(gf_current_branch)"

block() {
  {
    echo "⛔ gitflow-kit bloqueó este comando: $1"
    [ -n "$2" ] && echo "➜ $2"
    echo "Flujo obligatorio: rama <tipo>/<desc> → commits [tipo]: desc → push de la rama → PR → aprobación humana → merge."
    echo "Ayuda: bash .githooks/gitflow.sh help"
  } >&2
  exit 2
}

# Normaliza un destino de refspec: quita '+', 'refs/heads/', y resuelve HEAD
ref_target() {
  local r="${1#+}"
  r="${r#refs/heads/}"
  [ "$r" = "HEAD" ] && r="$branch"
  printf '%s' "$r"
}

# Busca el valor de una opción (--title "x", --title=x, -t x) en un segmento
opt_value() { # opt_value "<segmento>" "--title|-t"
  local seg="$1" names="$2" re
  re="(^|[[:space:]])(${names})(=|[[:space:]]+)\"([^\"]*)\""
  if [[ "$seg" =~ $re ]]; then printf '%s' "${BASH_REMATCH[4]}"; return 0; fi
  re="(^|[[:space:]])(${names})(=|[[:space:]]+)'([^']*)'"
  if [[ "$seg" =~ $re ]]; then printf '%s' "${BASH_REMATCH[4]}"; return 0; fi
  re="(^|[[:space:]])(${names})(=|[[:space:]]+)([^[:space:]\"']+)"
  if [[ "$seg" =~ $re ]]; then printf '%s' "${BASH_REMATCH[4]}"; return 0; fi
  return 1
}

check_new_branch() {
  local nb="$1"
  [ -z "$nb" ] && return
  if gf_is_protected "$nb"; then return; fi
  if ! gf_branch_valid "$nb"; then
    block "el nombre de rama '$nb' no cumple el Git Flow." \
      "Usa feature/, bugfix/, hotfix/, release/x.y.z, refactor/, docs/, test/ o chore/ + descripción en kebab-case. Atajo: bash .githooks/gitflow.sh start feat \"descripcion\""
  fi
}

# ── 3. Analizar cada sub-comando (separados por ; && || | y saltos de línea) ──
segments="$(printf '%s\n' "$cmd" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')"

# Saltarse los hooks está prohibido en cualquier parte del comando
case "$cmd" in
  *HUSKY=0*|*core.hooksPath=*|*core.hookspath=*|*"--no-verify"*)
    block "no se permite saltarse los hooks (--no-verify, core.hooksPath, HUSKY=0)." \
      "Corrige el problema que reporta el hook en lugar de evitarlo." ;;
esac

while IFS= read -r seg; do
  seg="$(printf '%s' "$seg" | sed -e 's/^[[:space:]({]*//' -e 's/[[:space:])}]*$//')"
  [ -z "$seg" ] && continue
  # Quitar asignaciones de entorno y prefijos (VAR=x, sudo, env, command, exec)
  while [[ "$seg" =~ ^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|sudo|env|command|exec|time|nohup)[[:space:]]+(.*)$ ]]; do
    seg="${BASH_REMATCH[2]}"
  done

  read -r -a tok <<<"$seg"
  [ "${#tok[@]}" -eq 0 ] && continue
  prog="${tok[0]##*/}"; prog="${prog%.exe}"

  # ── git ──
  if [ "$prog" = "git" ]; then
    # saltar opciones globales: -C <dir>, -c k=v, --git-dir=..., etc.
    i=1
    while [ $i -lt ${#tok[@]} ]; do
      case "${tok[$i]}" in
        -C|-c|--git-dir|--work-tree|--namespace) i=$((i+2)) ;;
        -*) i=$((i+1)) ;;
        *) break ;;
      esac
    done
    sub="${tok[$i]}"
    args=("${tok[@]:$((i+1))}")

    case "$sub" in
      commit)
        for a in "${args[@]}"; do
          [ "$a" = "-n" ] && block "no se permite 'git commit -n' (equivale a --no-verify)."
        done
        if gf_is_protected "$branch"; then
          block "commit directo en la rama protegida '$branch'." \
            "Crea una rama primero: bash .githooks/gitflow.sh start <feat|fix|hotfix|...> \"descripcion\""
        fi
        if [ -n "$branch" ] && ! gf_branch_valid "$branch"; then
          block "la rama actual '$branch' no cumple el Git Flow." "Renómbrala: git branch -m <tipo>/<descripcion>"
        fi
        if m="$(opt_value "$seg" "-m|--message")"; then
          first="${m%%$'\n'*}"
          if ! gf_is_auto_message "$first" && ! reason="$(gf_check_title "$first" "$branch")"; then
            block "mensaje de commit inválido: \"$first\". $reason" \
              "Ejemplo: git commit -m \"[$(gf_default_commit_type "$branch")]: descripcion corta en minusculas\""
          fi
        fi
        ;;
      merge|cherry-pick|rebase|am|revert)
        if gf_is_protected "$branch" && [ "$sub" != "rebase" ]; then
          block "'git $sub' sobre la rama protegida '$branch'." \
            "Los cambios entran a '$branch' únicamente por Pull Request aprobado en GitHub."
        fi
        if [ "$sub" = "rebase" ] && gf_is_protected "$branch"; then
          block "rebase sobre la rama protegida '$branch'." "Haz el rebase en tu rama de trabajo."
        fi
        ;;
      push)
        force=false; delete=false; remote=""; refspecs=()
        for a in "${args[@]}"; do
          case "$a" in
            -f|--force|--force-with-lease|--force-with-lease=*|--force-if-includes) force=true ;;
            -d|--delete) delete=true ;;
            --all|--mirror) block "'git push $a' no está permitido." "Sube solo tu rama de trabajo: git push -u origin <rama>" ;;
            -u|--set-upstream|--tags|--follow-tags|-q|--quiet|-v|--verbose|--dry-run|-n|--porcelain|--atomic|--no-atomic) ;;
            -o|--push-option) ;;
            -*) ;;
            *) if [ -z "$remote" ]; then remote="$a"; else refspecs+=("$a"); fi ;;
          esac
        done
        if [ ${#refspecs[@]} -eq 0 ]; then
          # push sin refspec: sube la rama actual
          if gf_is_protected "$branch"; then
            block "push directo a la rama protegida '$branch'." \
              "Cambia a tu rama de trabajo y abre un PR: bash .githooks/gitflow.sh pr"
          fi
          [ -n "$branch" ] && ! gf_branch_valid "$branch" && \
            block "la rama '$branch' no cumple el Git Flow y no se puede subir."
        fi
        for rs in "${refspecs[@]}"; do
          case "$rs" in refs/tags/*|v[0-9]*) continue ;; esac
          src="${rs%%:*}"
          if [[ "$rs" == *:* ]]; then dst="$(ref_target "${rs#*:}")"; else dst="$(ref_target "$rs")"; fi
          [ -z "$dst" ] && continue
          if gf_is_protected "$dst"; then
            if $delete || [ -z "$src" ]; then
              block "no se permite borrar la rama protegida '$dst'."
            fi
            block "push directo a la rama protegida '$dst'." \
              "Sube tu rama (git push -u origin <tu-rama>) y abre un PR hacia '$dst'."
          fi
          if ! $delete && [ -n "$src" ] && ! gf_branch_valid "$dst"; then
            block "la rama destino '$dst' no cumple el Git Flow."
          fi
        done
        $force && gf_is_protected "$branch" && block "force push estando en '$branch'."
        ;;
      checkout|switch)
        nb=""
        for ((k=0; k<${#args[@]}; k++)); do
          case "${args[$k]}" in
            -b|-B|-c|-C|--create|--force-create|--orphan) nb="${args[$((k+1))]}" ;;
          esac
        done
        check_new_branch "$nb"
        ;;
      branch)
        mode="create"; names=()
        for a in "${args[@]}"; do
          case "$a" in
            -d|-D|--delete) mode="delete" ;;
            -m|-M|--move) mode="move" ;;
            -c|-C|--copy) mode="copy" ;;
            -f|--force) ;;
            -l|--list|-a|--all|-r|--remotes|-v|-vv|--show-current|--contains|--merged|--no-merged|--format=*|--sort=*|-u|--set-upstream-to=*|--unset-upstream|--track|--no-track|--edit-description) mode="other" ;;
            -*) ;;
            *) names+=("$a") ;;
          esac
        done
        case "$mode" in
          delete) for n in "${names[@]}"; do gf_is_protected "$n" && block "no se permite borrar la rama protegida '$n'."; done ;;
          move|copy)
            [ ${#names[@]} -ge 1 ] && check_new_branch "${names[$((${#names[@]}-1))]}"
            [ ${#names[@]} -ge 2 ] && gf_is_protected "${names[0]}" && [ "$mode" = "move" ] && block "no se permite renombrar la rama protegida '${names[0]}'." ;;
          create) [ ${#names[@]} -ge 1 ] && check_new_branch "${names[0]}" ;;
        esac
        ;;
      worktree)
        for ((k=0; k<${#args[@]}; k++)); do
          case "${args[$k]}" in -b|-B) check_new_branch "${args[$((k+1))]}" ;; esac
        done
        ;;
      config)
        case "$seg" in
          *core.hooksPath*|*core.hookspath*) block "no se permite cambiar core.hooksPath." ;;
        esac
        ;;
    esac
  fi

  # ── gh (GitHub CLI) ──
  if [ "$prog" = "gh" ]; then
    case "$seg" in
      *"pr merge"*)
        block "'gh pr merge' no está permitido para agentes." \
          "Deja el PR abierto e informa su link: el merge lo hace una persona después de aprobarlo." ;;
      *"pr review"*--approve*|*"pr review"*" -a"*)
        block "un agente no puede aprobar Pull Requests." ;;
      *"pr create"*)
        head="$(opt_value "$seg" "-H|--head")" || head="$branch"
        base="$(opt_value "$seg" "-B|--base")" || base=""
        title="$(opt_value "$seg" "-t|--title")" || title=""
        if [ -z "$base" ]; then
          block "falta --base en 'gh pr create'." \
            "Para '$head' usa: --base $(gf_pr_bases "$head" | awk '{print $1}')  (o usa: bash .githooks/gitflow.sh pr)"
        fi
        valid_bases="$(gf_pr_bases "$head")"
        if ! gf_in_list "$base" "$valid_bases"; then
          block "un PR desde '$head' no puede ir a '$base'." "Destinos permitidos: ${valid_bases:-ninguno (rama inválida)}"
        fi
        if [ -z "$title" ]; then
          block "falta --title en 'gh pr create'." "Ejemplo: --title \"[$(gf_default_commit_type "$head")]: descripcion\""
        fi
        if ! reason="$(gf_check_title "$title" "$head")"; then
          block "título de PR inválido: \"$title\". $reason"
        fi
        ;;
      *api*)
        if [[ "$seg" =~ (DELETE|--method[[:space:]=]+DELETE|-X[[:space:]]*DELETE) ]] && [[ "$seg" =~ (protection|rulesets) ]]; then
          block "no se permite quitar la protección de ramas."
        fi
        if [[ "$seg" =~ /merges|/pulls/[0-9]+/merge ]]; then
          block "no se permite hacer merge por la API." "El merge lo hace una persona tras aprobar el PR."
        fi
        ;;
      *"repo edit"*--default-branch*) block "no se permite cambiar la rama por defecto." ;;
    esac
  fi
done <<<"$segments"

exit 0
