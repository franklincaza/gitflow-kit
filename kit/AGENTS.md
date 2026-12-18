<!-- gitflow-kit:start -->
## Git Flow obligatorio (gitflow-kit)

Este repositorio usa Git Flow con hooks que **bloquean** cualquier comando que lo incumpla.
Aplica a cualquier agente (Codex, Claude Code, GitHub Copilot, Cursor, Gemini) y a personas.

### Reglas
1. **Nunca** hagas commit, merge, rebase ni push directo en `main` o `develop`.
2. Todo cambio va en una rama con prefijo según su tipo:

   | Tipo de cambio            | Rama                | Sale de   | PR hacia          | Commit       |
   |---------------------------|---------------------|-----------|-------------------|--------------|
   | Nueva funcionalidad       | `feature/<desc>`    | develop   | develop           | `[feat]`     |
   | Corrección de bug         | `bugfix/<desc>`     | develop   | develop           | `[fix]`      |
   | Urgencia en producción    | `hotfix/<desc>`     | main      | main **y** develop| `[hotfix]`   |
   | Preparar versión          | `release/<x.y.z>`   | develop   | main **y** develop| `[release]`  |
   | Refactor                  | `refactor/<desc>`   | develop   | develop           | `[refactor]` |
   | Documentación             | `docs/<desc>`       | develop   | develop           | `[docs]`     |
   | Pruebas                   | `test/<desc>`       | develop   | develop           | `[test]`     |
   | Mantenimiento / CI        | `chore/<desc>`      | develop   | develop           | `[chore]`    |

   `<desc>` en minúsculas y kebab-case: `feature/login-microsoft`.
   Si `.gitflow.conf` tiene `DEVELOP_BRANCH=""`, todo sale de `main` y vuelve a `main` por PR.
3. Mensajes de commit y títulos de PR: `[tipo]: descripción` (máx. 72 caracteres).
   Tipos: `feat fix hotfix refactor docs test chore release style perf ci build`.
   Ej.: `[feat]: agregar login con microsoft entra id`, `[fix]: corregir cálculo de iva`.
4. Todo cambio termina en un **Pull Request**. **Nunca** ejecutes `gh pr merge`, no apruebes PRs
   y no hagas merge por la API: el merge lo hace una persona después de aprobar.
5. **Nunca** uses `--no-verify`, `HUSKY=0` ni cambies `core.hooksPath`. Si un hook falla,
   corrige la causa.

### Comandos (úsalos en lugar de git a mano)
```bash
bash .githooks/gitflow.sh start feat "descripcion corta"   # crea feature/descripcion-corta desde develop
bash .githooks/gitflow.sh start fix "error en factura"      # bugfix/error-en-factura
bash .githooks/gitflow.sh start hotfix "caida de login"     # hotfix/caida-de-login desde main
bash .githooks/gitflow.sh start release 1.4.0               # release/1.4.0
git add <archivos> && git commit -m "[feat]: descripcion"   # commits con formato
bash .githooks/gitflow.sh pr                                # push + PR(s) con la base correcta
bash .githooks/gitflow.sh check                             # valida rama y commits pendientes
```

### Al terminar una tarea
Informa: rama creada, commits hechos y **link del PR**. Deja el PR abierto esperando aprobación.
<!-- gitflow-kit:end -->
