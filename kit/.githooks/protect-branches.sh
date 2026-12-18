#!/usr/bin/env bash
# gitflow-kit · protege main y develop en GitHub (la capa que nadie puede saltar)
#   bash .githooks/gitflow.sh protect           # usa REQUIRED_APPROVALS de .gitflow.conf
#   bash .githooks/gitflow.sh protect --solo    # 0 aprobaciones (trabajas solo), PR + CI siguen obligatorios
# Requiere: gh autenticado con permisos de admin sobre el repo.
set -eu
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib/gitflow-lib.sh"
gf_load_conf

approvals="$REQUIRED_APPROVALS"
[ "${1:-}" = "--solo" ] && approvals=0

command -v gh >/dev/null 2>&1 || { gf_red "✖ Necesitas GitHub CLI (gh)."; exit 1; }
repo="$(gh repo view --json nameWithOwner -q .nameWithOwner)" || { gf_red "✖ No se pudo identificar el repo (gh auth login)."; exit 1; }

echo "Repositorio: $repo · aprobaciones requeridas: $approvals"

# Ajustes del repo: borrar ramas al hacer merge
gh api -X PATCH "repos/$repo" -F delete_branch_on_merge=true -F allow_auto_merge=false >/dev/null \
  && gf_green "✔ delete_branch_on_merge activado"

for b in $(gf_protected_branches); do
  if ! gh api "repos/$repo/branches/$b" >/dev/null 2>&1; then
    gf_yellow "• La rama '$b' no existe en GitHub; se omite (créala y vuelve a ejecutar)."
    continue
  fi
  gh api -X PUT "repos/$repo/branches/$b/protection" --input - >/dev/null <<EOF
{
  "required_status_checks": { "strict": true, "contexts": ["gitflow-check"] },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "required_approving_review_count": $approvals,
    "dismiss_stale_reviews": true,
    "require_last_push_approval": $( [ "$approvals" -gt 0 ] && echo true || echo false )
  },
  "restrictions": null,
  "required_linear_history": false,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
EOF
  gf_green "✔ '$b' protegida: PR obligatorio, $approvals aprobación(es), check gitflow-check, sin force push ni borrado, incluye admins"
done

echo
echo "Nota: en repos privados la protección de ramas requiere GitHub Pro, Team o Enterprise."
