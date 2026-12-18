#!/usr/bin/env bash
# gitflow-kit · validación de Pull Requests en CI (GitHub Actions)
# Variables: HEAD_REF, BASE_REF, PR_TITLE, BASE_SHA, HEAD_SHA
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/gitflow-lib.sh"
gf_load_conf

errors=0
fail() { echo "::error::$*"; errors=$((errors+1)); }
ok()   { echo "✔ $*"; }

echo "PR: $HEAD_REF → $BASE_REF"
echo "Título: $PR_TITLE"

# 1. Rama origen válida
if ! gf_branch_valid "$HEAD_REF"; then
  fail "La rama '$HEAD_REF' no cumple el Git Flow (feature/, bugfix/, hotfix/, release/x.y.z, refactor/, docs/, test/, chore/)."
else
  ok "Rama origen válida ($(gf_branch_type "$HEAD_REF"))"
fi

# 2. Rama destino correcta
bases="$(gf_pr_bases "$HEAD_REF")"
if gf_in_list "$BASE_REF" "$bases"; then
  ok "Destino permitido ($BASE_REF)"
else
  fail "Un PR desde '$HEAD_REF' no puede ir a '$BASE_REF'. Destinos permitidos: ${bases:-ninguno}."
fi

# 3. Título del PR
title_branch="$HEAD_REF"
gf_is_protected "$HEAD_REF" && title_branch=""
if reason="$(gf_check_title "$PR_TITLE" "$title_branch")"; then
  ok "Título válido"
else
  fail "Título del PR: $reason  Ej: [feat]: agregar exportación a excel"
fi

# 4. Commits del PR (no aplica a ramas de agentes ni a sincronizaciones entre protegidas)
if [ "$CI_CHECK_COMMITS" = "true" ] && ! gf_is_agent_branch "$HEAD_REF" && ! gf_is_protected "$HEAD_REF"; then
  while IFS= read -r subj; do
    [ -z "$subj" ] && continue
    gf_is_auto_message "$subj" && continue
    if reason="$(gf_check_title "$subj" "$HEAD_REF")"; then
      ok "commit: $subj"
    else
      fail "commit \"$subj\": $reason"
    fi
  done <<<"$(git log --no-merges --format='%s' "$BASE_SHA..$HEAD_SHA")"
fi

if [ $errors -gt 0 ]; then
  echo "::error::gitflow-check falló con $errors error(es). Revisa AGENTS.md (Git Flow obligatorio)."
  exit 1
fi
echo "✔ gitflow-check OK"
