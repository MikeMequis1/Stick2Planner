import '../../core/date_only.dart';
import '../entities/routine.dart';

/// Persistência local das rotinas e do estado por ocorrência.
abstract interface class RoutineRepository {
  Future<List<Routine>> loadAll();

  /// Salva a rotina e suas atividades; itens removidos são apagados.
  Future<void> save(Routine routine);

  /// Exclui a rotina e suas atividades.
  ///
  /// Com [keepHistory], os registros de execução permanecem com snapshots de
  /// nome/atividade; caso contrário, são apagados junto com a rotina.
  Future<void> delete(String id, {bool keepHistory = true});

  Future<void> setCompletion({
    required String routineItemId,
    required DateOnly date,
    required bool completed,
    required DateTime at,
  });

  Future<void> setIntervalCompletion({
    required String intervalId,
    required DateOnly date,
    required bool completed,
    required DateTime at,
  });

  /// Registra uma execução; `dedupeKey` garante idempotência.
  Future<bool> recordExecution(RoutineExecution execution);

  Future<List<RoutineExecution>> loadExecutions();
}
