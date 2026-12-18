<!-- gitflow-kit:start -->
## Git Flow obligatorio

Este repositorio sigue las reglas de Git Flow descritas en `AGENTS.md` (sección "Git Flow obligatorio").
Resumen para GitHub Copilot:

- Nunca hagas commit, merge ni push directo a `main` o `develop`.
- Ramas: `feature/`, `bugfix/`, `hotfix/`, `release/x.y.z`, `refactor/`, `docs/`, `test/`, `chore/` + descripción en kebab-case.
- Commits y títulos de PR: `[tipo]: descripción` — tipos `feat fix hotfix refactor docs test chore release style perf ci build`.
  Ej.: `[feat]: agregar exportación a excel`, `[fix]: corregir validación de fecha`.
- Todo cambio termina en un Pull Request; nunca hagas merge ni apruebes PRs.
- No uses `--no-verify` ni desactives hooks.
- Comandos: `bash .githooks/gitflow.sh start <tipo> "descripcion"` y `bash .githooks/gitflow.sh pr`.
<!-- gitflow-kit:end -->
