#!/usr/bin/env bash
# Pruebas de gitflow-kit:  bash tests/run-tests.sh
set -u
KIT_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0

expect() { # expect <ok|fail> "<descripción>" comando...
  local want="$1" desc="$2"; shift 2
  local out rc
  out="$("$@" 2>&1)"; rc=$?
  if { [ "$want" = ok ] && [ $rc -eq 0 ]; } || { [ "$want" = fail ] && [ $rc -ne 0 ]; }; then
    pass=$((pass+1)); printf '  \033[32m✔\033[0m %s\n' "$desc"
  else
    fail=$((fail+1)); printf '  \033[31m✖ %s (rc=%s)\033[0m\n%s\n' "$desc" "$rc" "$(printf '%s' "$out" | sed 's/^/      /' | head -8)"
  fi
}

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# ── Repo de prueba con remoto ────────────────────────────────
git init -q --bare "$WORK/remote.git"
git init -q -b main "$WORK/app"; cd "$WORK/app"
git remote add origin "$WORK/remote.git"
echo "# app" > README.md; git add .; git commit -q -m "Initial commit"
git push -q -u origin main
git branch develop; git push -q origin develop

echo "Instalador"
expect ok   "instala en repo existente"            bash "$KIT_HOME/install.sh" --commit
expect ok   "queda en rama chore/instalar-gitflow-kit" test "$(git symbolic-ref --short HEAD)" = chore/instalar-gitflow-kit
expect ok   "core.hooksPath activo"                 test "$(git config core.hooksPath)" = .githooks
expect ok   "reinstalar es idempotente"             bash "$KIT_HOME/install.sh" --no-branch
expect ok   "AGENTS.md con un solo bloque"          test "$(grep -c 'gitflow-kit:start' AGENTS.md)" = 1
git checkout -q -- . 2>/dev/null; git reset -q --hard
# Simula el merge del PR de instalación en GitHub (fuera de los hooks locales)
git config core.hooksPath /nonexistent
git switch -q main && git merge -q --ff-only chore/instalar-gitflow-kit && git push -q origin main
git switch -q develop && git merge -q --ff-only main && git push -q origin develop
git config core.hooksPath .githooks

echo "Git hooks"
git switch -q main
echo a >> README.md
expect fail "commit en main bloqueado"              git commit -qam "[feat]: algo en main"
git checkout -q -- README.md
git switch -q -c mi-rama-libre develop
echo a >> README.md
expect fail "commit en rama con nombre inválido"    git commit -qam "[feat]: agregar algo nuevo"
git checkout -q -- README.md; git switch -q develop; git branch -q -D mi-rama-libre
expect ok   "CLI start feat crea feature/"          bash .githooks/gitflow.sh start feat "Login con Microsoft Ñandú"
expect ok   "nombre slugificado"                    test "$(git symbolic-ref --short HEAD)" = feature/login-con-microsoft-nandu
echo b >> README.md
expect fail "mensaje sin formato rechazado"         git commit -qam "agregue login"
expect fail "tipo que no corresponde ([hotfix] en feature)" git commit -qam "[hotfix]: arreglar login urgente"
expect fail "mensaje demasiado largo"               git commit -qam "[feat]: $(printf 'x%.0s' {1..80})"
expect ok   "commit válido aceptado"                git commit -qam "[feat]: agregar login con microsoft"
expect ok   "CLI check OK"                          bash .githooks/gitflow.sh check
expect ok   "push de feature permitido"             git push -q -u origin feature/login-con-microsoft-nandu
expect fail "push directo a main bloqueado"         git push -q origin HEAD:main
expect fail "push a develop bloqueado"              git push -q origin feature/login-con-microsoft-nandu:develop
expect fail "push a rama remota inválida"           git push -q origin HEAD:otra-cosa
expect fail "borrar main remoto bloqueado"          git push -q origin :main
expect ok   "tags permitidos"                       bash -c 'git tag v0.0.1 && git push -q origin v0.0.1'
git switch -q develop
expect ok   "start fix crea bugfix/"                bash .githooks/gitflow.sh start fix "error en factura"
echo c >> README.md
expect fail "[feat] en bugfix rechazado"            git commit -qam "[feat]: nueva pantalla de pagos"
expect ok   "[fix] en bugfix aceptado"              git commit -qam "[fix]: corregir total de la factura"
expect ok   "start release 1.2.0"                   bash .githooks/gitflow.sh start release 1.2.0
expect ok   "start hotfix sale de main"             bash -c 'bash .githooks/gitflow.sh start hotfix "caida login" && test "$(git merge-base HEAD origin/main)" = "$(git rev-parse origin/main)"'

echo "Guard de agentes IA"
cd "$WORK/app"; git switch -q main
G=".githooks/ai-guard.sh"
claude() { printf '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":%s},"cwd":"%s"}' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" "$PWD" | bash "$G"; }
codex()  { printf '{"hook_event_name":"PreToolUse","turn_id":"1","tool_name":"Bash","tool_use_id":"x","tool_input":{"command":%s},"cwd":"%s"}' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" "$PWD" | bash "$G"; }
copilot(){ printf '{"sessionId":"s","timestamp":1,"cwd":"%s","toolName":"bash","toolArgs":%s}' "$PWD" "$(python3 -c 'import json,sys;print(json.dumps(json.dumps({"command":sys.argv[1]})))' "$1")" | bash "$G"; }

expect fail "claude: commit en main"                claude 'git add . && git commit -m "[feat]: algo"'
expect fail "codex: push a main"                    codex  'git push origin main'
expect fail "copilot: push sin refspec estando en main" copilot 'git push'
expect fail "claude: --no-verify"                   claude 'git commit --no-verify -m "x"'
expect fail "claude: gh pr merge"                   claude 'gh pr merge 12 --squash'
expect fail "codex: merge en main"                  codex  'git merge feature/x'
expect fail "copilot: rama inválida"                copilot 'git checkout -b arreglos-varios'
expect ok   "copilot: rama válida"                  copilot 'git checkout -b feature/exportar-excel'
expect fail "claude: core.hooksPath"                claude 'git config core.hooksPath /dev/null'
expect fail "claude: force push a main"             claude 'git push --force origin HEAD:main'
expect ok   "claude: comandos de lectura"           claude 'git status && git log --oneline | head'
expect ok   "claude: herramienta no-shell ignorada" bash -c "printf '{\"tool_name\":\"Write\",\"tool_input\":{\"content\":\"git push origin main\"}}' | bash $G"
git switch -q feature/login-con-microsoft-nandu
expect ok   "claude: commit válido en feature"      claude 'git commit -m "[feat]: agregar boton de login"'
expect fail "claude: commit mal formado en feature" claude 'git commit -m "cambios"'
expect ok   "codex: push de la feature"             codex  'git push -u origin feature/login-con-microsoft-nandu'
expect fail "claude: PR sin --base"                 claude 'gh pr create --title "[feat]: login" --body x'
expect fail "claude: PR feature → main"             claude 'gh pr create --base main --title "[feat]: agregar login"'
expect fail "claude: PR con título inválido"        claude 'gh pr create --base develop --title "Login nuevo"'
expect ok   "claude: PR correcto"                   claude 'gh pr create --base develop --title "[feat]: agregar login con microsoft" --body "x"'
expect fail "copilot: aprobar PR"                   copilot 'gh pr review 3 --approve'
expect fail "codex: borrar protección"              codex  'gh api -X DELETE repos/o/r/branches/main/protection'

echo "CI (gitflow-check)"
ci() { HEAD_REF="$1" BASE_REF="$2" PR_TITLE="$3" BASE_SHA="$(git rev-parse origin/develop)" HEAD_SHA="$(git rev-parse "$1")" bash .githooks/ci-check.sh; }
expect ok   "PR feature→develop válido"             ci feature/login-con-microsoft-nandu develop "[feat]: agregar login con microsoft"
expect fail "PR feature→main rechazado"             ci feature/login-con-microsoft-nandu main "[feat]: agregar login con microsoft"
expect fail "PR con título inválido"                ci feature/login-con-microsoft-nandu develop "Login"
expect ok   "PR de agente copilot/* → develop"      bash -c 'git branch -q copilot/fix-123 && HEAD_REF=copilot/fix-123 BASE_REF=develop PR_TITLE="[fix]: corregir validacion" BASE_SHA=$(git rev-parse origin/develop) HEAD_SHA=$(git rev-parse copilot/fix-123) bash .githooks/ci-check.sh'

echo
echo "Resultado: $pass OK, $fail fallidas"
[ $fail -eq 0 ]
