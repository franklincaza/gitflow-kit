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

## Guía de instalación por herramienta

### Índice
1. [Requisitos](#1-requisitos)
2. [Instalar el kit en un repositorio](#2-instalar-el-kit-en-un-repositorio)
3. [GitHub: protección de ramas (obligatorio)](#3-github-protección-de-ramas-obligatorio)
4. [Claude Code](#4-claude-code)
5. [OpenAI Codex](#5-openai-codex)
6. [GitHub Copilot](#6-github-copilot)
7. [Cursor, Gemini CLI y otros agentes](#7-cursor-gemini-cli-y-otros-agentes)
8. [Cada desarrollador que clona el repo](#8-cada-desarrollador-que-clona-el-repo)
9. [Verificar que todo funciona](#9-verificar-que-todo-funciona)
10. [Actualizar o desinstalar](#10-actualizar-o-desinstalar)

---

### 1. Requisitos

| Herramienta | Para qué | Cómo obtenerla |
|---|---|---|
| **Git 2.28+** | Hooks y flujo | Windows: [Git for Windows](https://git-scm.com/download/win) (incluye `bash`) |
| **GitHub CLI (`gh`)** | `gitflow.sh pr` y `gitflow.sh protect` | [cli.github.com](https://cli.github.com) y luego `gh auth login` |
| **jq** o **Python 3** | Que el guard de IA lea con precisión los comandos | Opcional: sin ellos funciona en modo aproximado |
| Permiso de **admin** en el repo | Proteger ramas | Dueño del repo u organización |

### 2. Instalar el kit en un repositorio

Abre una terminal **en la raíz del proyecto** (debe ser un repo git con remoto en GitHub):

```bash
# macOS / Linux / Git Bash
curl -fsSL https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.sh | bash
```

```powershell
# Windows PowerShell
irm https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.ps1 | iex
```

El instalador:
- crea la rama `chore/instalar-gitflow-kit` (para que la instalación también entre por PR),
- copia `.githooks/`, `.gitflow.conf`, `AGENTS.md`, `CLAUDE.md`, `.claude/`, `.codex/`, `.github/`,
- **no pisa** lo que ya tengas: agrega su sección a `AGENTS.md` / `CLAUDE.md` y fusiona los JSON de hooks,
- activa los hooks en tu clon (`core.hooksPath=.githooks`).

Luego publica la instalación:

```bash
git commit -m "[chore]: instalar gitflow-kit"
bash .githooks/gitflow.sh pr          # abre el PR de instalación
```

Aprueba y haz merge de ese PR en GitHub. Si el repo no tiene `develop`, créala después del merge:

```bash
git switch main && git pull
git branch develop && git push -u origin develop
```

> ¿Prefieres sin `develop`? Edita `.gitflow.conf` → `DEVELOP_BRANCH=""` antes del commit.

**Proyecto nuevo desde cero:** crea el repo vacío en GitHub, clónalo y ejecuta el instalador antes del primer commit:

```bash
git clone https://github.com/<org>/<repo>.git && cd <repo>
curl -fsSL https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.sh | bash
git commit -m "[chore]: instalar gitflow-kit" && git push -u origin main   # el primer push crea main
git branch develop && git push -u origin develop
```

### 3. GitHub: protección de ramas (obligatorio)

Esta es la única capa que **nadie puede saltarse**. Sin ella el kit solo guía.

**Opción A — automática** (requiere `gh` y ser admin):

```bash
bash .githooks/gitflow.sh protect          # usa REQUIRED_APPROVALS de .gitflow.conf (1 por defecto)
bash .githooks/gitflow.sh protect --solo   # 0 aprobaciones si trabajas solo (PR + CI siguen obligatorios)
```

**Opción B — manual** en GitHub, para `main` y para `develop`:

1. Repo → **Settings → Branches → Add branch protection rule** (o **Rules → Rulesets → New branch ruleset**).
2. *Branch name pattern*: `main` (repite luego con `develop`).
3. Activa:
   - ✅ **Require a pull request before merging** → *Required approvals*: `1` (o `0` si trabajas solo)
   - ✅ **Dismiss stale pull request approvals when new commits are pushed**
   - ✅ **Require status checks to pass** → busca y agrega **`gitflow-check`**
     *(aparece en la lista después del primer PR que lo ejecute, por ejemplo el PR de instalación)*
   - ✅ **Require conversation resolution before merging**
   - ✅ **Do not allow bypassing the above settings** (incluye administradores)
   - ⛔ Deja **desactivados** *Allow force pushes* y *Allow deletions*
4. **Settings → General → Pull Requests** → ✅ *Automatically delete head branches*.
5. **Settings → Actions → General** → permite que corran las Actions del repo (necesario para `gitflow-check`).

> En repos **privados**, la protección de ramas requiere GitHub Pro, Team o Enterprise. En repos públicos es gratis.

### 4. Claude Code

**No requiere pasos extra**: Claude Code carga automáticamente desde el repo:
- `.claude/settings.json` → hook `PreToolUse` que ejecuta `.githooks/ai-guard.sh` antes de cada comando de terminal.
- `CLAUDE.md` → reglas del flujo (importa `AGENTS.md`).

Comprobar:
1. Abre Claude Code en la carpeta del proyecto: `claude`
2. Escribe `/hooks` → debe aparecer **PreToolUse · Bash** con `ai-guard.sh`.
3. Pídele: *"haz un commit directo en main"* → debe responder que el comando fue bloqueado por gitflow-kit.

Notas:
- Si tienes `.claude/settings.local.json` con `"disableAllHooks": true`, quítalo: desactiva la protección.
- **Claude Code en la web** (claude.ai/code) usa la misma configuración del repo. Sus ramas `claude/*` están permitidas y llegan por PR.
- En el **desktop de Claude** (Cowork / chat con tu carpeta), Claude lee `CLAUDE.md`/`AGENTS.md`, y los git hooks y GitHub frenan cualquier atajo.

### 5. OpenAI Codex

Codex carga desde el repo:
- `.codex/hooks.json` → hook `PreToolUse` que ejecuta `.githooks/ai-guard.sh`.
- `AGENTS.md` → reglas del flujo.

**Paso obligatorio la primera vez** (Codex no ejecuta hooks de proyecto sin confianza):
1. Abre Codex CLI en el proyecto: `codex`
2. Si te pregunta si confías en el proyecto, responde que **sí**.
3. Escribe `/hooks` → revisa el hook de gitflow-kit y márcalo como **confiable (trust)**.
4. Si en tu `~/.codex/config.toml` tienes `[features] hooks = false`, cámbialo a `true` o elimínalo.

Comprobar: pídele *"haz push a main"* → debe ser bloqueado.

Notas:
- **Codex en la extensión de VS Code / app**: usa la misma configuración `.codex/` del proyecto.
- **Codex cloud** (tareas en chatgpt.com/codex): trabaja en ramas `codex/*`, permitidas; el PR lo valida `gitflow-check` y requiere tu aprobación.

### 6. GitHub Copilot

Copilot carga desde el repo:
- `.github/hooks/gitflow.json` → hook `preToolUse` (Copilot CLI y Copilot coding agent).
- `.github/copilot-instructions.md` y `AGENTS.md` → reglas del flujo.

**Copilot CLI** (terminal):
1. Instala y autentica: `npm install -g @github/copilot` → `copilot` → `/login`.
2. Abre `copilot` en el proyecto y acepta confiar en la carpeta.
3. Pídele *"haz commit en main"* → debe ser bloqueado.

**Copilot coding agent** (asignar un issue a Copilot en GitHub):
1. Repo → **Settings → Copilot → Coding agent**: verifica que esté habilitado.
2. Asigna un issue a **Copilot**. Creará una rama `copilot/*` y un PR hacia `develop`.
3. `gitflow-check` valida el **título del PR** (`[tipo]: descripción`). Si falla, pídele en el PR: *"cambia el título al formato [feat]: …"*.
4. El merge lo haces tú después de revisar.

**Copilot en VS Code / Visual Studio** (chat y modo agente):
- Lee `.github/copilot-instructions.md` automáticamente.
- Para que también lea `AGENTS.md`: Settings → busca `agents.md` → activa *Use AGENTS.md file*.
- Si un comando se salta las reglas, los **git hooks** lo detienen en local y **GitHub** en el PR.

### 7. Cursor, Gemini CLI y otros agentes

- **Cursor**, **Gemini CLI**, **Windsurf**, **Aider**, **Kiro**, etc. leen `AGENTS.md` (en Gemini CLI puedes agregar `"contextFileName": "AGENTS.md"` en `.gemini/settings.json`).
- No necesitan configuración adicional: los **git hooks** bloquean commits y pushes indebidos en local y **GitHub** exige PR aprobado.

### 8. Cada desarrollador que clona el repo

Git no activa hooks automáticamente al clonar. Cada persona, **una sola vez por clon**:

```bash
git clone https://github.com/<org>/<repo>.git
cd <repo>
bash .githooks/gitflow.sh setup     # activa los hooks
bash .githooks/gitflow.sh doctor    # verifica la instalación
```

> Los agentes de IA con hook (Claude Code, Codex, Copilot CLI) activan los hooks solos la primera vez que ejecutan un comando.
> En proyectos Node puedes automatizarlo con `"prepare": "git config core.hooksPath .githooks"` en `package.json`.

### 9. Verificar que todo funciona

```bash
bash .githooks/gitflow.sh doctor
```

Pruebas rápidas (todas deben **fallar** con un mensaje de gitflow-kit):

```bash
git switch main && git commit --allow-empty -m "[feat]: prueba"   # commit en main → bloqueado
git switch -c prueba-libre                                        # luego un commit aquí → rama inválida
git push origin HEAD:main                                         # push directo → bloqueado
```

Y esta debe **funcionar**:

```bash
bash .githooks/gitflow.sh start feat "prueba del flujo"
git commit --allow-empty -m "[feat]: probar el flujo de gitflow-kit"
bash .githooks/gitflow.sh pr        # abre el PR; luego ciérralo sin merge y borra la rama
```

### 10. Actualizar o desinstalar

**Actualizar** (trae la última versión, conserva tu `.gitflow.conf` y tus textos):

```bash
curl -fsSL https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.sh | bash
git commit -m "[chore]: actualizar gitflow-kit" && bash .githooks/gitflow.sh pr
```

**Desinstalar**:
1. `git config --unset core.hooksPath`
2. Borra `.githooks/`, `.gitflow.conf`, `.codex/hooks.json`, `.github/hooks/gitflow.json`, `.github/workflows/gitflow-check.yml`.
3. Quita el bloque `<!-- gitflow-kit:start --> … <!-- gitflow-kit:end -->` de `AGENTS.md`, `CLAUDE.md` y `.github/copilot-instructions.md`, y el hook `PreToolUse` de `.claude/settings.json`.
4. En GitHub, quita `gitflow-check` de los checks requeridos.

### Otras notas

- **Windows**: funciona con Git for Windows (bash incluido). `.gitattributes` fuerza finales de línea LF en `.githooks/`.
- **Husky**: si el proyecto usa Husky, `core.hooksPath` pasa a `.githooks`; llama a tus scripts de Husky desde ahí.

## Configuración (`.gitflow.conf`)

Ramas protegidas, tipos de rama y de commit, prefijos de agentes, largo máximo del mensaje, coherencia rama/tipo
y número de aprobaciones. El CI lee esta configuración desde la rama **destino**, así que un PR no puede relajar sus propias reglas.

## Desarrollo del kit

```bash
bash tests/run-tests.sh      # 50 pruebas: instalador, git hooks, guard de IA (formatos Claude/Codex/Copilot) y CI
```
