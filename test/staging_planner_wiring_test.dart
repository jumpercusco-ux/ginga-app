import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ginga_app/core/config/ginga_environment.dart';
import 'package:ginga_app/core/theme/ginga_theme.dart';
import 'package:ginga_app/features/instructor/planificador/models/class_plan_models.dart';
import 'package:ginga_app/features/instructor/planificador/services/copilot_operation_applier.dart';
import 'package:ginga_app/features/instructor/planificador/services/planner_copilot_client.dart';
import 'package:ginga_app/features/instructor/planificador/services/planner_data_source.dart';
import 'package:ginga_app/features/instructor/planificador/services/planner_v2_engine_client.dart';
import 'package:ginga_app/features/instructor/planificador/widgets/planner_class_editor_view.dart';
import 'package:ginga_app/features/instructor/planificador/widgets/planner_hub_body.dart';

Map<String, dynamic> _mockGeneratedPlanResult(ClassPlanDraftRequest request) {
  return {
    'contract_version': '2.1.0',
    'status': 'ok',
    'plan': {
      'titulo': 'Clase Staging Simulada (${request.creationMode.id})',
      'duracion_total': request.durationMin,
      'nivel': 'Infantil',
      'audience_type': request.audienceType.id,
      'curriculum_scope': request.curriculumScope.id,
      'enfoque': request.focus,
      'objetivo': 'Practicar Ginga, Armada y Aú en participación simultánea.',
      'objetivos': ['Participación simultánea'],
      'space_snapshot': request.spaceContext.toMap(),
      'bloques': [
        {
          'block_id': 'blk_stg_1',
          'fase': 'Calentamiento y Técnica',
          'duracion_min': request.durationMin,
          'ejercicios': [
            {
              'exercise_id': 'ex_stg_1',
              'nombre': 'Ginga y Armada en parejas',
              'detalle': 'Preparación (3 min) + Desarrollo (52 min) + Cierre (5 min)',
              'duracion_min': request.durationMin,
              'organizacion': 'Todos simultáneamente',
              'seguridad': 'Separación de 2m sin acrobacias complejas.',
              'content_origin': 'ai_complementary_proposal',
              'source_origins': ['ai_complementary_proposal'],
              'activity_authoring': 'ai_complementary_proposal',
              'curriculum_movement_ids': [],
              'linked_resource_ids': [],
            },
          ],
        },
      ],
      'consejos_instructor': 'Modo simulado staging sin consumo OpenAI.',
      'continuity_applied_note': 'Sin sesión previa.',
    },
    'generation_meta': {
      'engine_version': 'planner_v2.1.0',
      'provider': 'simulated',
      'model': 'simulated-planner-v2',
      'is_simulated': true,
      'repair_attempts_used': 0,
      'transparency_notices': ['Proveedor simulado staging activo.'],
    },
    'validation_report': {
      'structural': {'passed': true},
      'pedagogical_heuristic': {'score_total': 94},
    },
    'cost_telemetry': {
      'input_tokens': 100,
      'output_tokens': 200,
      'estimated_cost_usd': 0,
      'latency_ms': 50,
    },
    'privacy_notice': {
      'pii_redactions_applied': 0,
      'redaction_categories': [],
      'injection_signals_detected': [],
    },
  };
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Staging Planner V2 & Copilot Wiring (PED-06B)', () {
    test('callFirebaseCallableTransport ejecuta HTTP onCall en Web y mapea errores', () async {
      final capturedUrls = <String>[];
      final client = MockClient((req) async {
        capturedUrls.add(req.url.toString());
        expect(req.headers['Authorization'], 'Bearer mock_id_token');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body.containsKey('data'), true);

        if (req.url.path.endsWith('/copilotoPedagogicoV1')) {
          return http.Response(
            jsonEncode({
              'error': {
                'status': 'PERMISSION_DENIED',
                'message': 'Sin permisos docentes',
                'details': {'planner_code': 'FORBIDDEN_ROLE', 'retryable': false},
              },
            }),
            403,
          );
        }

        return http.Response(
          jsonEncode({
            'result': {
              'status': 'ok',
              'nested': {'list': [{'a': 1}]},
            },
          }),
          200,
        );
      });

      final okRes = await callFirebaseCallableTransport(
        region: 'us-central1',
        functionName: 'generarPlanClaseV2',
        payload: {'request': {'foo': 'bar'}},
        timeout: const Duration(seconds: 10),
        httpClient: client,
        projectIdOverride: 'ginga-capoeira-staging',
        idTokenOverride: 'mock_id_token',
        forceWebHttpOverride: true,
      );
      expect(okRes['status'], 'ok');
      expect((okRes['nested'] as Map<String, dynamic>)['list'], isA<List<dynamic>>());
      expect(
        capturedUrls.first,
        'https://us-central1-ginga-capoeira-staging.cloudfunctions.net/generarPlanClaseV2',
      );

      await expectLater(
        () => callFirebaseCallableTransport(
          region: 'us-central1',
          functionName: 'copilotoPedagogicoV1',
          payload: {'request': {}},
          timeout: const Duration(seconds: 10),
          httpClient: client,
          projectIdOverride: 'ginga-capoeira-staging',
          idTokenOverride: 'mock_id_token',
          forceWebHttpOverride: true,
        ),
        throwsA(
          isA<PlannerV2EngineException>()
              .having((e) => e.code, 'code', 'FORBIDDEN_ROLE'),
        ),
      );
    });

    testWidgets(
      'Creación rápida y avanzada muestran Generar con IA y conectan Copiloto remoto',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        var genCalls = 0;
        var copilotCalls = 0;
        final engineClient = FirebaseFunctionsPlannerV2Client(
          callableInvoker: (payload) async {
            genCalls++;
            final rawReq = Map<String, dynamic>.from(payload['request'] as Map);
            final mode = rawReq['creation_mode'] == 'avanzada'
                ? PlannerCreationMode.advanced
                : PlannerCreationMode.quick;
            const kidsGroup = PlannerGroupProfile(
              id: 'clase_infantil_mj',
              name: 'Infantil M/J 18:00',
              source: PlannerGroupSource.realClass,
              audienceType: PlannerAudienceType.infantil,
              scheduleSummary: 'Martes y Jueves · 18:00',
              ageMin: 6,
              ageMax: 11,
              participantsCount: 12,
              defaultDistribution: ExperienceDistribution(
                principiantes: 6,
                intermedios: 4,
                avanzados: 2,
              ),
            );
            return _mockGeneratedPlanResult(
              ClassPlanDraftRequest.fromGroup(kidsGroup).copyWith(
                creationMode: mode,
              ),
            );
          },
        );
        final copilotClient = FirebaseFunctionsPlannerCopilotClient(
          callableInvoker: (payload) async {
            copilotCalls++;
            final rawReq = Map<String, dynamic>.from(payload['request'] as Map);
            return {
              'status': 'ok',
              'mode': 'consult',
              'base_draft_version': rawReq['base_draft_version'] ?? 'v1',
              'resulting_draft_version': rawReq['base_draft_version'] ?? 'v1',
              'assistant_message': 'Respuesta contextual remota del copiloto.',
              'pedagogical_notes': ['Mantener palmas y juego simultáneo.'],
              'operations': [],
              'diff_summary': [],
              'generation_meta': {
                'provider': 'simulated-copilot',
                'model': 'simulated-copilot-v1',
                'is_simulated': true,
              },
            };
          },
        );

        const kidsGroup = PlannerGroupProfile(
          id: 'clase_infantil_mj',
          name: 'Infantil M/J 18:00',
          source: PlannerGroupSource.realClass,
          audienceType: PlannerAudienceType.infantil,
          scheduleSummary: 'Martes y Jueves · 18:00',
          ageMin: 6,
          ageMax: 11,
          participantsCount: 12,
          defaultDistribution: ExperienceDistribution(
            principiantes: 6,
            intermedios: 4,
            avanzados: 2,
          ),
        );

        Future<void> pumpMode(PlannerCreationMode mode) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: gingaLightTheme,
              home: Scaffold(
                body: PlannerHubBody(
                  dataSource: InMemoryPlannerDataSource(
                    groups: const [kidsGroup],
                    plans: const [],
                    resources: const [],
                    history: const [],
                  ),
                  engineClient: engineClient,
                  copilotClient: copilotClient,
                  initialCreationMode: mode,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        // 1. Modalidad rápida: debe mostrar botón de generación (`quick_generate_v2_button`)
        await pumpMode(PlannerCreationMode.quick);
        final quickGenBtn = find.byKey(const Key('quick_generate_v2_button'));
        expect(quickGenBtn, findsOneWidget);
        await tester.ensureVisible(quickGenBtn);
        await tester.tap(quickGenBtn);
        await tester.pumpAndSettle();

        expect(genCalls, 1);
        expect(find.byType(PlannerClassEditorView), findsOneWidget);

        // Verificar Copiloto contextual conectado dentro del editor generado
        final toggleCopilotBtn = find.byKey(const Key('editor_copilot_toggle_button'));
        expect(toggleCopilotBtn, findsOneWidget);
        await tester.ensureVisible(toggleCopilotBtn);
        await tester.tap(toggleCopilotBtn);
        await tester.pumpAndSettle();

        final copilotField = find.byKey(const Key('copilot_input_field'));
        expect(copilotField, findsOneWidget);
        await tester.enterText(
          copilotField,
          '¿Qué errores debo cuidar en Armada?',
        );
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(copilotCalls, 1);
        expect(
          find.text('Respuesta contextual remota del copiloto.'),
          findsOneWidget,
        );

        // 2. Modalidad avanzada: debe mostrar botón de generación (`advanced_generate_v2_button`)
        await pumpMode(PlannerCreationMode.advanced);
        final advGenBtn = find.byKey(const Key('advanced_generate_v2_button'));
        expect(advGenBtn, findsOneWidget);
        await tester.ensureVisible(advGenBtn);
        await tester.tap(advGenBtn);
        await tester.pumpAndSettle();
        expect(genCalls, 2);
        expect(find.byType(PlannerClassEditorView), findsOneWidget);
      },
    );

    test('computeDraftVersion coincide exactamente con computeDraftVersionHash de Node.js', () {
      final samplePlan = ClassPlanModel.fromMap('v2_hash_test_01', {
        'schema_version': 2,
        'plan_status': 'draft',
        'creation_mode': 'rapida',
        'titulo': 'Ginga, Armada y Aú (Test Hash)',
        'duracion_total': 60,
        'nivel': 'Infantil',
        'audience_type': 'infantil',
        'curriculum_scope': 'infantil_fiu_pending',
        'enfoque': 'Técnica · Juegos',
        'objetivo': 'Coordinación y postura',
        'objetivos': ['Coordinación y postura'],
        'bloques': [
          {
            'block_id': 'blk_1',
            'fase': 'Calentamiento',
            'fase_tipo': 'calentamiento',
            'duracion_min': 15,
            'ejercicios': [
              {
                'exercise_id': 'ex_1',
                'nombre': 'Ginga continua con señales',
                'detalle': 'Todos simultáneamente sin filas.',
                'duracion_min': 15,
                'organizacion': 'Círculo amplio',
                'materiales': ['Pandeiro'],
                'seguridad': 'Separación de 2m',
                'diferenciacion_principiantes': 'Ritmo lento',
                'diferenciacion_intermedios': 'Cambio de base',
                'diferenciacion_avanzados': 'Esquiva baja',
                'observaciones_profesor': 'Observar postura',
                'technical_movement_refs': ['Ginga'],
                'curriculum_movement_ids': [],
                'linked_resource_ids': ['idea_res_01'],
                'tiempos_internos': [
                  {'etapa': 'Inicio', 'minutos': 5},
                  {'etapa': 'Desarrollo', 'minutos': 10},
                ],
              },
            ],
          },
        ],
        'consejos_instructor': 'Mantener fluidez.',
      });

      expect(computeDraftVersion(samplePlan), 'fbc446525261a5d9');
    });

    test('GingaEnvironment prod mantiene enableRemotePlannerV2 en false por defecto', () {
      expect(GingaEnvironment.currentEnv, GingaEnv.prod);
      expect(GingaEnvironment.enableRemotePlannerV2, false);
    });
  });
}
