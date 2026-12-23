import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/database/app_database.dart';
import 'package:lifeos/core/models/lifeos_models.dart';
import 'package:lifeos/features/vault/vault_crypto.dart';

void main() {
  test('vault encrypts items and rejects a wrong passcode', () async {
    final state = AppState(MemoryLifeOSRepository());
    await state.initialize();
    final session = VaultSession(state);
    expect(await session.isSetUp(), isFalse);

    final watch = Stopwatch()..start();
    await session.create('correct horse');
    // Recorded so a slow key derivation is noticed.
    // ignore: avoid_print
    print('derive ms: ${watch.elapsedMilliseconds}');
    await session.save(
      type: 'id_card',
      title: 'National ID',
      fields: {'Full name': 'Test Person', 'ID number': '12345-6789012-3'},
    );
    expect(session.items.single.hint, '•••• 0123');

    // Nothing readable is stored.
    final stored = state.docs(Collections.vaultItems).single;
    expect(stored.data.toString(), isNot(contains('12345')));
    expect(stored.data.toString(), isNot(contains('National')));

    session.lock();
    expect(session.items, isEmpty);
    expect(await session.unlock('wrong passcode'), isFalse);
    expect(session.isUnlocked, isFalse);
    expect(await session.unlock('correct horse'), isTrue);
    expect(session.items.single.fields['ID number'], '12345-6789012-3');

    await session.reset();
    expect(await session.isSetUp(), isFalse);
    expect(state.docs(Collections.vaultItems), isEmpty);
  });
}
