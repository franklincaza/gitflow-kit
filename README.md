# gitflow-kit

Git Flow obligatorio con Pull Request para **personas y agentes de IA**
(Claude Code, OpenAI Codex, GitHub Copilot, Cursor, Gemini…).

- Cada cambio va en una rama permitida: `feature/`, `bugfix/`, `hotfix/`, `release/x.y.z`, `refactor/`, `docs/`, `test/`, `chore/`.
- Cada commit y título de PR usa el formato `[tipo]: descripción` → `[feat]: agregar login con microsoft`.
- Nada llega a `main` ni a `develop` sin un **PR aprobado**. Ningún agente puede hacer merge.

## Instalación en un proyecto

Desde la raíz del repositorio donde lo quieres usar:

```bash
# macOS / Linux / Git Bash
curl -fsSL https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.sh | bash
```

```powershell
# Windows PowerShell (requiere Git for Windows)
irm https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.ps1 | iex
```

El instalador crea la rama `chore/instalar-gitflow-kit`, copia los archivos y activa los hooks.
Luego:

```bash
git commit -m "[chore]: instalar gitflow-kit"
bash .githooks/gitflow.sh pr                 # PR de instalación
# después del merge, si usas develop y aún no existe:
git switch main && git pull && git branch develop && git push -u origin develop
bash .githooks/gitflow.sh protect            # protege main y develop en GitHub
bash .githooks/gitflow.sh protect --solo     # igual, pero con 0 aprobaciones (si trabajas solo)
```

Volver a ejecutar el instalador actualiza el kit sin tocar tu `.gitflow.conf` ni tus textos propios en `AGENTS.md` / `CLAUDE.md`.

**Proyectos nuevos:** marca este repo como *Template repository* en GitHub o ejecuta el instalador justo después de `git init`.

## Uso diario

```bash
bash .githooks/gitflow.sh start feat "login con microsoft"   # feature/login-con-microsoft desde develop
bash .githooks/gitflow.sh start fix "total de factura"       # bugfix/total-de-factura
bash .githooks/gitflow.sh start hotfix "caida de login"      # hotfix/caida-de-login desde main
bash .githooks/gitflow.sh start release 1.4.0                # release/1.4.0
git commit -m "[feat]: agregar boton de login"
bash .githooks/gitflow.sh pr                                 # push + PR(s) con la base correcta
bash .githooks/gitflow.sh check | doctor | help
```

| Rama | Sale de | PR hacia | Commits permitidos |
|---|---|---|---|
| `feature/<desc>` | develop | develop | feat, test, docs, refactor, style, perf, chore, build, ci |
| `bugfix/<desc>` | develop | develop | fix, test, docs, refactor, style |
| `hotfix/<desc>` | main | main **y** develop | hotfix, fix, test, docs |
| `release/<x.y.z>` | develop | main **y** develop | release, chore, docs, fix |
| `refactor/` `docs/` `test/` `chore/` | develop | develop | su propio tipo |
| `copilot/*` `codex/*` `claude/*` (agentes en la nube) | develop | develop | título del PR validado |

¿Sin `develop`? Pon `DEVELOP_BRANCH=""` en `.gitflow.conf` y todo sale de `main` y vuelve a `main` por PR.

## Cómo se hace cumplir (4 capas)

| Capa | Archivo | A quién frena |
|---|---|---|
| **Git hooks** | `.githooks/pre-commit`, `commit-msg`, `pre-push` | A todos en local: personas, IDEs, cualquier agente |
| **Hooks de agentes** | `.claude/settings.json` · `.codex/hooks.json` · `.github/hooks/gitflow.json` → `.githooks/ai-guard.sh` | Claude Code, Codex CLI, Copilot CLI y Copilot coding agent, antes de ejecutar el comando |
| **Instrucciones** | `AGENTS.md` (Codex, Copilot, Cursor, Gemini) · `CLAUDE.md` · `.github/copilot-instructions.md` | Hacen que el agente siga el flujo desde el principio |
| **GitHub** | `.github/workflows/gitflow-check.yml` + protección de ramas | Todos, sin excepción: PR + check + aprobación para entrar a main/develop |

El guard de agentes bloquea: commit/merge/rebase en ramas protegidas, `git push` a main/develop (incluido force y borrado),
`--no-verify`, `HUSKY=0`, cambios a `core.hooksPath`, ramas con nombre inválido, `gh pr merge`, aprobar PRs,
merge o quitar protecciones por `gh api`, y `gh pr create` sin `--base` correcta o con título inválido.

> Los hooks locales se pueden evitar a propósito (por ejemplo, borrando la carpeta). La garantía real es la **protección de ramas en GitHub** (`gitflow.sh protect`): sin ella, el kit solo guía.

## Notas por herramienta

- **Claude Code**: el hook se carga solo desde `.claude/settings.json`.
- **Codex**: la primera vez abre `/hooks` y marca el hook del proyecto como confiable (Codex no ejecuta hooks de proyecto sin confianza).
- **GitHub Copilot**: Copilot CLI y el coding agent leen `.github/hooks/*.json`. Copilot en el chat del IDE se guía por las instrucciones y lo frenan los git hooks y la protección de GitHub.
- **Cursor, Gemini y otros**: leen `AGENTS.md`; los frenan los git hooks y GitHub.
- **Cada clon nuevo** debe activar los hooks una vez: `bash .githooks/gitflow.sh setup`. Los agentes con hook lo activan solos.
- **Windows**: funciona con Git for Windows (bash incluido). `.gitattributes` fuerza finales de línea LF en `.githooks/`.
- **Husky**: si el proyecto usa Husky, `core.hooksPath` pasa a `.githooks`; llama a tus scripts de Husky desde ahí.

## Configuración (`.gitflow.conf`)

Ramas protegidas, tipos de rama y de commit, prefijos de agentes, largo máximo del mensaje, coherencia rama/tipo
y número de aprobaciones. El CI lee esta configuración desde la rama **destino**, así que un PR no puede relajar sus propias reglas.

## Desarrollo del kit

```bash
bash tests/run-tests.sh      # 50 pruebas: instalador, git hooks, guard de IA (formatos Claude/Codex/Copilot) y CI
```
