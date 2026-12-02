import 'dart:convert';
import 'dart:typed_data';
import '../models/class_plan_models.dart';
import '../models/copilot_models.dart';
import 'class_plan_editor_operations.dart';

const _sha256K = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

int _rotr32(int x, int n) {
  final u = x & 0xFFFFFFFF;
  return ((u >>> n) | (u << (32 - n))) & 0xFFFFFFFF;
}

/// SHA-256 puro en Dart compatible con Dart VM y Dart2JS Web (32-bit safe).
String _sha256Hex16(List<int> inputBytes) {
  final bitLen = inputBytes.length * 8;
  final padLen = ((inputBytes.length + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(padLen);
  padded.setAll(0, inputBytes);
  padded[inputBytes.length] = 0x80;
  final hiLen = bitLen ~/ 0x100000000;
  final loLen = bitLen & 0xFFFFFFFF;
  padded[padLen - 8] = (hiLen >>> 24) & 0xFF;
  padded[padLen - 7] = (hiLen >>> 16) & 0xFF;
  padded[padLen - 6] = (hiLen >>> 8) & 0xFF;
  padded[padLen - 5] = hiLen & 0xFF;
  padded[padLen - 4] = (loLen >>> 24) & 0xFF;
  padded[padLen - 3] = (loLen >>> 16) & 0xFF;
  padded[padLen - 2] = (loLen >>> 8) & 0xFF;
  padded[padLen - 1] = loLen & 0xFF;

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var offset = 0; offset < padLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final j = offset + i * 4;
      w[i] = ((padded[j] << 24) |
              (padded[j + 1] << 16) |
              (padded[j + 2] << 8) |
              padded[j + 3]) &
          0xFFFFFFFF;
    }
    for (var i = 16; i < 64; i++) {
      final w15 = w[i - 15];
      final w2 = w[i - 2];
      final s0 = _rotr32(w15, 7) ^ _rotr32(w15, 18) ^ ((w15 & 0xFFFFFFFF) >>> 3);
      final s1 = _rotr32(w2, 17) ^ _rotr32(w2, 19) ^ ((w2 & 0xFFFFFFFF) >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF;
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    var f = h5;
    var g = h6;
    var h = h7;

    for (var i = 0; i < 64; i++) {
      final S1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
      final temp1 = (h + S1 + ch + _sha256K[i] + w[i]) & 0xFFFFFFFF;
      final S0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (S0 + maj) & 0xFFFFFFFF;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
    h5 = (h5 + f) & 0xFFFFFFFF;
    h6 = (h6 + g) & 0xFFFFFFFF;
    h7 = (h7 + h) & 0xFFFFFFFF;
  }

  return '${h0.toRadixString(16).padLeft(8, '0')}'
      '${h1.toRadixString(16).padLeft(8, '0')}';
}

/// Calcula la firma determinista SHA-256 (16 hex) del borrador abierto, alineada
/// campo por campo con `computeDraftVersionHash` en `functions/planner_v2/copilot_schema.js`.
String computeDraftVersion(ClassPlanModel plan) {
  final canonical = {
    'titulo': plan.titulo.trim(),
    'duracion_total': plan.duracionTotal,
    'audience_type': plan.audienceType.id,
    'curriculum_scope': plan.curriculumScope.id,
    'enfoque': plan.enfoque.trim(),
    'objetivos': plan.objetivos.map((o) => o.trim()).toList(),
    'consejos_instructor': (plan.consejosInstructor ?? '').trim(),
    'bloques': [
      for (final b in plan.bloques)
        {
          'block_id': b.blockId,
          'fase': b.fase.trim(),
          'fase_tipo': b.faseTipo ?? '',
          'duracion_min': b.duracionMin,
          'ejercicios': [
            for (final e in b.ejercicios)
              {
                'exercise_id': e.exerciseId,
                'nombre': e.nombre.trim(),
                'tipo_actividad': '',
                'detalle': e.detalle.trim(),
                'duracion_min': e.duracionMin ?? 0,
                'organizacion': (e.organizacion ?? '').trim(),
                'materiales': e.materiales.map((m) => m.trim()).toList(),
                'seguridad': (e.safetyNote ?? '').trim(),
                'diferenciacion_principiantes': (e.differentiationBeginner ?? '').trim(),
                'diferenciacion_intermedios': (e.differentiationIntermediate ?? '').trim(),
                'diferenciacion_avanzados': (e.differentiationAdvanced ?? '').trim(),
                'sugerencias_ia': (e.aiSuggestions ?? '').trim(),
                'observaciones_profesor': (e.observacionesProfesor ?? '').trim(),
                'technical_movement_refs': e.technicalMovementRefs,
                'curriculum_movement_ids': e.curriculumMovementIds,
                'linked_resource_ids': e.linkedResourceIds,
                'tiempos_internos': [
                  for (final t in e.internalTimings)
                    {'etapa': t.etapa.trim(), 'minutos': t.minutos},
                ],
              },
          ],
        },
    ],
  };

  return _sha256Hex16(utf8.encode(jsonEncode(canonical)));
}

/// Aplica propuestas validadas del Copiloto de forma estrictamente inmutable,
/// verificando versión del borrador y preservando IDs/orígenes no afectados.
class CopilotOperationApplier {
  static ClassPlanModel applyProposal({
    required ClassPlanModel currentPlan,
    required CopilotTurnResponse proposal,
    List<PlannerResourceItem> availableResources = const [],
  }) {
    final currentVersion = computeDraftVersion(currentPlan);
    if (proposal.baseDraftVersion.isNotEmpty &&
        proposal.baseDraftVersion != currentVersion) {
      throw const CopilotDraftConflictException();
    }

    if (proposal.proposedPlan != null) {
      // Preservar metadatos locales de editor (id, createdAt, vecesImpartida, ultimaEjecucion)
      return proposal.proposedPlan!.copyWith(
        id: currentPlan.id,
        createdAt: currentPlan.createdAt,
        updatedAt: DateTime.now(),
        vecesImpartida: currentPlan.vecesImpartida,
        ultimaEjecucion: currentPlan.ultimaEjecucion,
        duplicatedFromPlanId: currentPlan.duplicatedFromPlanId,
        continuityContext: currentPlan.continuityContext,
      );
    }

    return applyTypedOperations(
      currentPlan: currentPlan,
      operations: proposal.operations,
      availableResources: availableResources,
    );
  }

  static ClassPlanModel applyTypedOperations({
    required ClassPlanModel currentPlan,
    required List<CopilotOperation> operations,
    List<PlannerResourceItem> availableResources = const [],
  }) {
    var working = currentPlan;
    final resById = {for (final r in availableResources) r.resourceId: r};

    for (final op in operations) {
      switch (op.type) {
        case 'update_exercise':
          working = _patchExercise(working, op, resetBindings: false);
          break;
        case 'replace_exercise':
          working = _patchExercise(working, op, resetBindings: true);
          break;
        case 'add_exercise':
          if (op.blockId != null) {
            final newId = op.exerciseId ??
                ClassPlanEditorOperations.nextId(
                  'ex_copilot',
                  working.bloques
                      .expand((b) => b.ejercicios)
                      .map((e) => e.exerciseId)
                      .toSet(),
                );
            final dur = op.duracionMin ?? 5;
            final newEx = ClassPlanExercise.manualBlank(
              exerciseId: newId,
              nombre: op.nombre ?? 'Actividad complementaria',
              duracionMin: dur,
            ).copyWith(
              detalle: op.detalle ?? '',
              organizacion: op.organizacion ?? 'Todos simultáneamente',
              safetyNote: op.seguridad,
              differentiationBeginner: op.diferenciacionPrincipiantes,
              differentiationIntermediate: op.diferenciacionIntermedios,
              differentiationAdvanced: op.diferenciacionAvanzados,
              aiSuggestions: op.sugerenciasIa,
              technicalMovementRefs: op.technicalMovementRefs ?? const [],
              internalTimings: op.tiemposInternos ?? const [],
              contentOrigin: ContentOrigin.aiComplementaryProposal,
            );
            working = ClassPlanEditorOperations.addExercise(
              working,
              op.blockId!,
              newEx,
            );
          }
          break;
        case 'remove_exercise':
          if (op.blockId != null && op.exerciseId != null) {
            working = ClassPlanEditorOperations.deleteExercise(
              working,
              op.blockId!,
              op.exerciseId!,
            );
          }
          break;
        case 'update_block':
          if (op.blockId != null) {
            working = ClassPlanEditorOperations.updateBlock(
              working,
              op.blockId!,
              fase: op.fase,
              duracionMin: op.duracionMin,
            );
          }
          break;
        case 'add_block':
          working = ClassPlanEditorOperations.addBlock(
            working,
            fase: op.fase ?? 'Nuevo bloque',
            duracionMin: op.duracionMin ?? 10,
          );
          break;
        case 'remove_block':
          if (op.blockId != null) {
            working = ClassPlanEditorOperations.deleteBlock(working, op.blockId!);
          }
          break;
        case 'redistribute_duration':
          final target = (op.targetDurationMin ?? op.duracionMin ?? 45).clamp(20, 180);
          working = _redistributeExactDuration(working, target);
          break;
        case 'link_resource':
          if (op.blockId != null && op.exerciseId != null && op.resourceId != null) {
            final res = resById[op.resourceId!];
            working = _linkResourceToExercise(
              working,
              op.blockId!,
              op.exerciseId!,
              op.resourceId!,
              res,
              op.resourceUsageNote,
            );
          }
          break;
        case 'update_internal_timings':
          if (op.blockId != null && op.exerciseId != null && op.tiemposInternos != null) {
            working = _patchExercise(
              working,
              CopilotOperation(
                type: 'update_internal_timings',
                blockId: op.blockId,
                exerciseId: op.exerciseId,
                tiemposInternos: op.tiemposInternos,
              ),
              resetBindings: false,
            );
          }
          break;
      }
    }
    return working;
  }

  static ClassPlanModel _patchExercise(
    ClassPlanModel plan,
    CopilotOperation op, {
    required bool resetBindings,
  }) {
    if (op.blockId == null || op.exerciseId == null) return plan;
    for (final b in plan.bloques) {
      if (b.blockId != op.blockId) continue;
      for (final e in b.ejercicios) {
        if (e.exerciseId != op.exerciseId) continue;
        final safeMovs = (plan.audienceType == PlannerAudienceType.adultos &&
                plan.curriculumScope == PlannerCurriculumScope.adultoFiu)
            ? (op.curriculumMovementIds ??
                (resetBindings ? const <String>[] : e.curriculumMovementIds))
            : const <String>[];
        final updated = e.copyWith(
          nombre: op.nombre ?? e.nombre,
          detalle: op.detalle ?? e.detalle,
          duracionMin: op.duracionMin ?? e.duracionMin,
          organizacion: op.organizacion ?? e.organizacion,
          materiales: op.materiales ?? e.materiales,
          safetyNote: op.seguridad ?? e.safetyNote,
          differentiationBeginner:
              op.diferenciacionPrincipiantes ?? e.differentiationBeginner,
          differentiationIntermediate:
              op.diferenciacionIntermedios ?? e.differentiationIntermediate,
          differentiationAdvanced:
              op.diferenciacionAvanzados ?? e.differentiationAdvanced,
          aiSuggestions: op.sugerenciasIa ?? e.aiSuggestions,
          technicalMovementRefs:
              op.technicalMovementRefs ?? e.technicalMovementRefs,
          curriculumMovementIds: safeMovs,
          linkedResourceIds:
              resetBindings ? const <String>[] : e.linkedResourceIds,
          resourceUsageNotes:
              resetBindings ? const <String, String>{} : e.resourceUsageNotes,
          clearVideoReferenceNote: resetBindings,
          internalTimings: op.tiemposInternos ?? e.internalTimings,
        );
        return ClassPlanEditorOperations.updateExercise(plan, b.blockId, updated);
      }
    }
    return plan;
  }

  static ClassPlanModel _linkResourceToExercise(
    ClassPlanModel plan,
    String blockId,
    String exerciseId,
    String resourceId,
    PlannerResourceItem? res,
    String? usageNote,
  ) {
    for (final b in plan.bloques) {
      if (b.blockId != blockId) continue;
      for (final e in b.ejercicios) {
        if (e.exerciseId != exerciseId) continue;
        final nextIds = {...e.linkedResourceIds, resourceId}.toList();
        final nextNotes = Map<String, String>.from(e.resourceUsageNotes);
        nextNotes[resourceId] = (usageNote != null && usageNote.trim().isNotEmpty)
            ? usageNote.trim()
            : (res?.notes ?? 'Integrar "${res?.title ?? resourceId}" en la dinámica.');
        final updated = e.copyWith(
          linkedResourceIds: nextIds,
          resourceUsageNotes: nextNotes,
          contentOrigin: ContentOrigin.teacherResource,
          videoReferenceNote: (res?.hasExternalVideo == true)
              ? 'Recurso con video externo: integrado únicamente según título y notas escritas del profesor (el motor no inspecciona visualmente el video).'
              : e.videoReferenceNote,
        );
        return ClassPlanEditorOperations.updateExercise(plan, blockId, updated);
      }
    }
    return plan;
  }

  static List<int> _distributeMinutes(int total, List<int> weights) {
    if (weights.isEmpty) return const [];
    final safeTotal = total < weights.length ? weights.length : total;
    final sumW = weights.fold<int>(0, (a, b) => a + (b > 0 ? b : 1));
    final out = [
      for (final w in weights)
        ((safeTotal * (w > 0 ? w : 1)) / sumW).floor().clamp(1, safeTotal),
    ];
    var diff = safeTotal - out.fold<int>(0, (a, b) => a + b);
    var idx = 0;
    while (diff > 0) {
      out[idx % out.length] += 1;
      diff--;
      idx++;
    }
    while (diff < 0) {
      var maxIdx = 0;
      for (var i = 1; i < out.length; i++) {
        if (out[i] > out[maxIdx]) maxIdx = i;
      }
      if (out[maxIdx] <= 1) break;
      out[maxIdx] -= 1;
      diff++;
    }
    return out;
  }

  static ClassPlanModel _redistributeExactDuration(ClassPlanModel plan, int targetTotal) {
    if (plan.bloques.isEmpty) {
      return ClassPlanEditorOperations.updateMetadata(plan, duracionTotal: targetTotal);
    }
    final bWeights = [for (final b in plan.bloques) b.duracionMin.clamp(2, 180)];
    final newBlockDurs = _distributeMinutes(targetTotal, bWeights);
    final nextBlocks = <ClassPlanBlock>[];
    for (var bi = 0; bi < plan.bloques.length; bi++) {
      final blk = plan.bloques[bi];
      final bDur = newBlockDurs[bi];
      if (blk.ejercicios.isEmpty) {
        nextBlocks.add(blk.copyWith(duracionMin: bDur));
        continue;
      }
      final eWeights = [
        for (final e in blk.ejercicios) (e.duracionMin ?? 5).clamp(1, 180),
      ];
      final newExDurs = _distributeMinutes(bDur, eWeights);
      final nextExs = <ClassPlanExercise>[];
      for (var ei = 0; ei < blk.ejercicios.length; ei++) {
        final ex = blk.ejercicios[ei];
        final eDur = newExDurs[ei];
        List<PlannerInternalTiming> nextTimings;
        if (eDur < 4) {
          nextTimings = [
            PlannerInternalTiming(
              etapa: ex.internalTimings.isNotEmpty
                  ? ex.internalTimings.first.etapa
                  : 'Ejecución continua',
              minutos: eDur,
            ),
          ];
        } else if (ex.internalTimings.length >= 2) {
          final sDurs = _distributeMinutes(
            eDur,
            ex.internalTimings.map((t) => t.minutos.clamp(1, 90)).toList(),
          );
          nextTimings = [
            for (var si = 0; si < ex.internalTimings.length; si++)
              PlannerInternalTiming(
                etapa: ex.internalTimings[si].etapa,
                minutos: sDurs[si],
              ),
          ];
        } else {
          final p1 = (eDur / 3).floor().clamp(1, eDur - 1);
          nextTimings = [
            PlannerInternalTiming(etapa: 'Preparación y señales', minutos: p1),
            PlannerInternalTiming(etapa: 'Práctica guiada', minutos: eDur - p1),
          ];
        }
        nextExs.add(ex.copyWith(duracionMin: eDur, internalTimings: nextTimings));
      }
      nextBlocks.add(blk.copyWith(duracionMin: bDur, ejercicios: nextExs));
    }
    return plan.copyWith(
      schemaVersion: 2,
      duracionTotal: targetTotal,
      bloques: nextBlocks,
      updatedAt: DateTime.now(),
    );
  }
}
