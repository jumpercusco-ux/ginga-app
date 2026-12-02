# AGENTS.md — Protocolo Operativo Multiagente para GINGA

Este documento define las reglas obligatorias de continuidad, seguridad, privacidad y verificación para **todo agente de IA** (**Antigravity 2.0** local o remoto, **Codex** Cloud/CLI/App, Antigravity IDE, subagentes o swarms) que trabaje en el repositorio **GINGA** (`jumpercusco-ux/ginga-app`).

---

## 1. Autoridad Humana, Supervisión y Contención

1. El propietario humano mantiene autoridad exclusiva sobre despliegues, cambios en producción, merges a `main` y consumo de servicios de pago.
2. GitHub (`jumpercusco-ux/ginga-app`) y los documentos versionados en la raíz constituyen la **única fuente de verdad compartida** entre Antigravity y Codex bajo supervisión unificada del propietario.
3. Ningún agente puede ejecutar sin autorización explícita:
   - `git commit`, `git push`, `merge` a `main` o `git push --force`.
   - Despliegues (`firebase deploy`, `vercel deploy`, workflows `deploy-*.yml`).
   - Escrituras en el proyecto Firebase productivo (`capoeirafiu-ea8ljo`).
   - Llamadas en vivo a APIs de IA de pago (OpenAI/Gemini).

---

## 2. Protocolo Obligatorio de Continuidad y Coordinación Multiagente

La memoria operativa del proyecto vive en el repositorio, nunca en el historial de un chat aislado.

### Al iniciar cualquier tarea o fase
Leer obligatoriamente antes de proponer o editar código:
1. `AGENTS.md` (este archivo).
2. `HANDOFF.md` (estado de última sesión, rama activa, SHA base, comandos y siguiente paso autorizado).
3. `CURRENT-STATE.md` (estado maestro de arquitectura, módulos y evidencia).
4. `DECISIONS.md` (decisiones técnicas y comerciales aprobadas o pendientes).
5. Verificar en Git la rama actual, `git status` y `git log -1` contra el commit base esperado; si existe divergencia, detenerse y reportarla antes de editar.

### Aislamiento por ramas y worktrees
- **Una tarea = una rama corta** (`feat/<fase>-<agente>-<tema>` o rama integradora explícitamente autorizada por el propietario).
- **Prohibido editar en paralelo dos agentes sobre la misma rama** sin sincronización previa en `HANDOFF.md` y GitHub.
- En entornos locales con trabajo paralelo, usar `git worktree add ../ginga_wt_<tema> <rama>` en lugar de cambiar ramas sobre un directorio con trabajo activo.

### Durante la ejecución
- Separar siempre en los reportes qué se verificó con pruebas deterministas/emulador frente a validación visual en navegador real o revisión estática.
- Prohibido declarar algo probado si solo fue inspeccionado en código o simulado.
- No inventar ni asumir datos del grupo, materiales, condiciones del espacio (piso, tatami, colchonetas) ni niveles desconocidos.

### Al cerrar una fase (antes de pedir aprobación de commit/push)
- Actualizar `HANDOFF.md` (incluyendo bloque **Estado de Última Sesión** con agente, rama, commit, estado CI y siguiente paso), `CURRENT-STATE.md`, `DECISIONS.md` (si hubo decisiones nuevas) y `CHANGELOG.md` con evidencia real de pruebas ejecutadas.
- Verificar que no se incluyan secretos ni archivos locales fuera de alcance.
- Entregar un resumen estructurado compatible con traspaso entre Antigravity, Codex y la supervisión central (rama, commit SHA, pruebas ejecutadas, pendientes y riesgos).

---

## 3. Protección de Producción, Entornos y CI/CD

- **Producción intacta (`capoeirafiu-ea8ljo`):**
  - Web: `https://www.gingaperu.com` (Vercel desconectado de auto-deploy).
  - Backend: `whatsappWebhook` (Cloud Functions Gen 1, Node.js 22, región `us-central1`) y Cloud Firestore.
- **Staging aislado (`ginga-capoeira-staging`):**
  - Web: `https://ginga-capoeira-staging.web.app` (Firebase Hosting + `--dart-define=GINGA_ENV=staging` con `Cache-Control: no-cache` en `main.dart.js`/`flutter_bootstrap.js`).
  - Callables activos en modo simulado por defecto: `generarPlanClaseV2`, `copilotoPedagogicoV1`, `onNotificationCreated` (`maxInstances: 2`, presupuesto de alerta aislado `PEN 18`).
- **Archivos protegidos (NO modificar sin alcance explícitamente autorizado):**
  - `functions/index.js` y lógica de WhatsApp / reservas.
  - `lib/core/theme/ginga_theme.dart` (tema global aprobado).
  - `lib/firebase_options.dart` (autogenerado por FlutterFire CLI).
- **Advertencia crítica sobre Previews Web de Vercel (`*.vercel.app`):**
  - A diferencia del staging Firebase (`ginga-capoeira-staging`), los despliegues `preview` de `.github/workflows/deploy-web.yml` en Vercel compilan el frontend **apuntando al Firestore y Firebase Auth de producción (`capoeirafiu-ea8ljo`)**. No usarlos para escrituras destructivas ni con datos reales.
- **Git y Workflows (`.github/workflows/`):**
  - `main` es rama protegida; trabajar en ramas `feat/**` o `fix/**`.
  - `ci.yml` valida automáticamente `Flutter Web & Unit Tests` (`flutter 3.41.4`) y `Node.js 22 & Agent Quality Benchmark` (incluyendo emulador Firestore con OpenJDK 21) sin credenciales ni despliegues.
  - Los despliegues (`deploy-web.yml`, `deploy-functions.yml`, `deploy-firestore.yml`) son estrictamente manuales (`workflow_dispatch`) con confirmación explícita.
  - No incluir en commits: `.firebase/`, `PRE_LIVE_BASELINE.md`, `demo/assets/backup/*.mp4`, `scratch/`, credenciales ni archivos `.env`.
  - Antes de cualquier `git push`, verificar ausencia total de claves (`AIza...`, `sk-...`, llaves privadas) y de rutas absolutas personales de máquinas locales.

---

## 4. Privacidad, Currículo FIU y Planificador

- **Zero-PII:** prohibido enviar o incluir nombres reales, teléfonos, fechas de nacimiento o UIDs de alumnos (especialmente menores) en fixtures, logs, tests o payloads hacia IA.
- **Tres orígenes diferenciados:** distinguir estrictamente `official_fiu_curriculum`, `teacher_resource` y `ai_complementary_proposal` conservando IDs estables.
- **Honestidad de origen:** nunca presentar contenido manual o simulado como generado por IA.
- **Protección curricular:** nunca aplicar automáticamente el currículo Adulto FIU a grupos infantiles o mixtos.
- **Recursos de pizarra:** no marcar recursos como utilizados al editar o guardar borradores.

---

## 5. Comandos Canónicos de Verificación (Portables Linux / macOS)

> Nota de entorno: asegurar `flutter` (`3.41.4`), `node` (`22.x`), `firebase-tools` (`15.10.1`) y `JAVA_HOME` con **OpenJDK 21** en `PATH` cuando corresponda (en Linux/CI ya quedan provistos; en macOS local pueden requerir rutas Homebrew o SDK en `PATH`).

```bash
# 1. Análisis y pruebas Flutter
flutter analyze --no-fatal-warnings --no-fatal-infos
flutter test

# 2. Catálogo curricular FIU y sincronización Motor V2
node scripts/validate_curriculum_catalog.js
node scripts/verify_planner_v2_catalog_sync.js
node scripts/test_curriculum_importer.js

# 3. Suites del agente WhatsApp, calidad Planner V2 y Copiloto (offline, sin llamadas externas)
node real_agent_harness/test_reservation_date_semantics.js
node real_agent_harness/test_agent_evaluations.js
node real_agent_harness/test_p1a_runtime_guard.js
node real_agent_harness/test_qa_regressions.js
node real_agent_harness/test_planner_v2_quality.js
node scripts/test_planner_v2_pedagogical_quality_ped04c2e.js
node scripts/test_planner_v2_modular_stabilization.js
node scripts/test_planner_v2_pilot_and_budget.js
node scripts/test_planner_v2_copilot_ped04c3.js
node scripts/test_planner_v2_structural_engine.js
node scripts/test_planner_v2_local_server_e2e.js

# 4. Reglas Firestore, persistencia PED-05, seguridad PED-06A y staging PED-06B en emulador (requiere Java 21; solo demo-ginga-test)
firebase emulators:exec --only firestore --project demo-ginga-test \
  "node real_agent_harness/test_firestore_rules.js && node scripts/test_curriculum_firestore_rules.js && node scripts/test_curriculum_importer.js && node scripts/test_ped05_firestore_persistence_emulator.js && node scripts/test_ped06a_security_emulator.js && node scripts/test_ped06b_staging_integral_emulator.js"
```

> **Entorno local vs. nube:** En desarrollo local los previews web aislados se compilan con `--pwa-strategy=none` y sin service worker; en **entornos cloud (Remote Agents / Codex Cloud / CI)** sin acceso a UI en `127.0.0.1`, validar mediante compilación web (`flutter build web --release`), suites automatizadas y emulador/CI.

---

## 6. Nota sobre `CLAUDE.md`

`CLAUDE.md` conserva notas históricas iniciales del repositorio. Ante cualquier diferencia respecto a reglas de Firestore, suites de prueba, arquitectura pedagógica, multiagente o CI/CD, prevalecen `AGENTS.md`, `HANDOFF.md`, `CURRENT-STATE.md` y `DECISIONS.md`.
