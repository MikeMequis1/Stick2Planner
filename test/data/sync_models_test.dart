import 'package:flutter_test/flutter_test.dart';
import 'package:stick2planner/data/sync/sync_models.dart';

void main() {
  test('conflito usa a entidade externa e o estado do servidor', () {
    final response = SyncResponse.fromJson({
      'acks': [],
      'conflicts': [
        {
          'entity': 'tag',
          'entityId': 'tag-1',
          'server': {
            'rev': 3,
            'updatedAt': 1000,
            'deleted': false,
            'payload': '{"id":"tag-1","name":"Casa","tone":"primary","deletedAt":null}',
          },
        },
      ],
      'changes': [],
      'cursor': 3,
      'more': false,
    });

    final conflict = response.conflicts.single;
    expect(conflict.entity, 'tag');
    expect(conflict.entityId, 'tag-1');
    expect(conflict.server.entity, 'tag');
    expect(conflict.server.entityId, 'tag-1');
    expect(conflict.server.rev, 3);
    expect(conflict.server.updatedAt, DateTime.utc(1970, 1, 1, 0, 0, 1));
    expect(conflict.server.payload['name'], 'Casa');
  });

  test('replace devolve execuções protegidas como deleções', () {
    final result = SyncReplaceResult.fromJson({
      'entities': [
        {'entity': 'routine', 'entityId': 'r1', 'rev': 2},
      ],
      'deletions': [
        {'entity': 'routineExecution', 'entityId': 'exec-1', 'rev': 4},
      ],
      'cursor': 9,
    });

    expect(result.revs['routine\u0000r1'], 2);
    expect(result.deletions.single.entity, 'routineExecution');
    expect(result.deletions.single.entityId, 'exec-1');
    expect(result.deletions.single.rev, 4);
    expect(result.deletions.single.deleted, isTrue);
    expect(result.cursor, 9);
  });
}
