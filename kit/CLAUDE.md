<!-- gitflow-kit:start -->
## Git Flow obligatorio

Sigue las reglas de Git Flow definidas en @AGENTS.md (sección "Git Flow obligatorio").
Un hook `PreToolUse` (`.githooks/ai-guard.sh`) bloquea los comandos que las incumplan:
si un comando es bloqueado, lee el motivo y sigue el camino que indica, no intentes rodearlo.
Resumen: rama `<tipo>/<desc>` → commits `[tipo]: desc` → `bash .githooks/gitflow.sh pr` →
reporta el link del PR y **no** hagas merge.
<!-- gitflow-kit:end -->
