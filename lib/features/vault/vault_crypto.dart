import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/app/app_state.dart';
import 'package:lifeos/core/models/lifeos_models.dart';

/// Field layout for each kind of vault item.
class VaultType {
  const VaultType(this.label, this.icon, this.fields, {this.secret = const {}});

  final String label;
  final IconData icon;
  final List<String> fields;

  /// Fields hidden until revealed.
  final Set<String> secret;
}

const vaultTypes = <String, VaultType>{
  'id_card': VaultType(
    'ID card',
    Icons.badge_outlined,
    ['Full name', 'ID number', 'Date of birth', 'Issue date', 'Expiry date'],
    secret: {'ID number'},
  ),
  'passport': VaultType(
    'Passport',
    Icons.menu_book_outlined,
    [
      'Full name',
      'Passport number',
      'Nationality',
      'Issue date',
      'Expiry date',
    ],
    secret: {'Passport number'},
  ),
  'licence': VaultType(
    'Driving licence',
    Icons.directions_car_outlined,
    ['Full name', 'Licence number', 'Category', 'Expiry date'],
    secret: {'Licence number'},
  ),
  'bank': VaultType(
    'Bank account',
    Icons.account_balance_outlined,
    ['Bank', 'Account title', 'Account number', 'IBAN', 'Branch code'],
    secret: {'Account number', 'IBAN'},
  ),
  'card': VaultType(
    'Payment card',
    Icons.credit_card_rounded,
    ['Cardholder', 'Card number', 'Expiry (MM/YY)', 'CVV', 'PIN'],
    secret: {'Card number', 'CVV', 'PIN'},
  ),
  'login': VaultType(
    'Password',
    Icons.key_rounded,
    ['Website or app', 'Username or email', 'Password'],
    secret: {'Password'},
  ),
  'wifi': VaultType(
    'Wi-Fi',
    Icons.wifi_rounded,
    ['Network name', 'Password'],
    secret: {'Password'},
  ),
  'note': VaultType('Secure note', Icons.sticky_note_2_outlined, ['Note']),
};

/// A decrypted vault item. It exists only in memory while the vault is open.
class VaultItem {
  const VaultItem({
    required this.id,
    required this.type,
    required this.title,
    required this.fields,
    required this.updatedAt,
    this.favorite = false,
  });

  final String id;
  final String type;
  final String title;
  final Map<String, String> fields;
  final DateTime updatedAt;
  final bool favorite;

  VaultType get kind => vaultTypes[type] ?? vaultTypes['note']!;

  /// A safe one-line hint: the last four characters of the first secret.
  String get hint {
    for (final field in kind.fields) {
      final value = fields[field]?.trim() ?? '';
      if (value.isEmpty) continue;
      if (kind.secret.contains(field)) {
        final clean = value.replaceAll(RegExp(r'\s|-'), '');
        return clean.length <= 4
            ? '••••'
            : '•••• ${clean.substring(clean.length - 4)}';
      }
    }
    return kind.label;
  }

  Map<String, Object?> toJson() => {
    'type': type,
    'title': title,
    'fields': fields,
    'favorite': favorite,
  };
}

/// Passcode-derived AES-256-GCM encryption. The key is derived with
/// PBKDF2-HMAC-SHA256 and never stored; only a salt and an encrypted check
/// value are kept, so a wrong passcode is detected without revealing data.
class VaultCrypto {
  const VaultCrypto._();

  static const saltKey = 'vault.salt';
  static const iterationsKey = 'vault.iterations';
  static const verifierKey = 'vault.verifier';
  static const defaultIterations = 120000;
  static const _check = 'lifeos-vault-v1';
  static final _aes = AesGcm.with256bits();

  static List<int> randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  /// Runs in a background isolate so the UI stays smooth while deriving.
  static Future<List<int>> deriveKey(
    String passcode,
    List<int> salt,
    int iterations,
  ) {
    return Isolate.run(() async {
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final key = await pbkdf2.deriveKeyFromPassword(
        password: passcode,
        nonce: salt,
      );
      return key.extractBytes();
    });
  }

  static Future<String> encrypt(List<int> key, String plaintext) async {
    final box = await _aes.encryptString(plaintext, secretKey: SecretKey(key));
    return base64Encode(box.concatenation());
  }

  /// Throws [SecretBoxAuthenticationError] for a wrong key or tampered data.
  static Future<String> decrypt(List<int> key, String encoded) async {
    final box = SecretBox.fromConcatenation(
      base64Decode(encoded),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
    );
    return _aes.decryptString(box, secretKey: SecretKey(key));
  }
}

/// The open-or-closed state of the vault. The key lives only here, in
/// memory, and is dropped on [lock].
class VaultSession extends ChangeNotifier {
  VaultSession(this.appState);

  final AppState appState;
  List<int>? _key;
  List<VaultItem> items = const [];

  bool get isUnlocked => _key != null;

  Future<bool> isSetUp() async =>
      (await appState.repository.readSetting(VaultCrypto.verifierKey) ?? '')
          .isNotEmpty;

  Future<void> create(String passcode) async {
    if (passcode.length < 6) {
      throw ArgumentError('Use at least 6 characters.');
    }
    final salt = VaultCrypto.randomBytes(16);
    const iterations = VaultCrypto.defaultIterations;
    final key = await VaultCrypto.deriveKey(passcode, salt, iterations);
    final verifier = await VaultCrypto.encrypt(key, VaultCrypto._check);
    final repo = appState.repository;
    await repo.writeSetting(VaultCrypto.saltKey, base64Encode(salt));
    await repo.writeSetting(VaultCrypto.iterationsKey, '$iterations');
    await repo.writeSetting(VaultCrypto.verifierKey, verifier);
    _key = key;
    items = const [];
    notifyListeners();
  }

  /// Returns false for a wrong passcode.
  Future<bool> unlock(String passcode) async {
    final repo = appState.repository;
    final salt = await repo.readSetting(VaultCrypto.saltKey);
    final verifier = await repo.readSetting(VaultCrypto.verifierKey);
    if (salt == null || verifier == null || verifier.isEmpty) return false;
    final iterations =
        int.tryParse(await repo.readSetting(VaultCrypto.iterationsKey) ?? '') ??
        VaultCrypto.defaultIterations;
    final key = await VaultCrypto.deriveKey(
      passcode,
      base64Decode(salt),
      iterations,
    );
    try {
      if (await VaultCrypto.decrypt(key, verifier) != VaultCrypto._check) {
        return false;
      }
    } on SecretBoxAuthenticationError {
      return false;
    }
    _key = key;
    await reload();
    return true;
  }

  Future<void> reload() async {
    final key = _key;
    if (key == null) return;
    final decrypted = <VaultItem>[];
    for (final doc in appState.docs(Collections.vaultItems)) {
      final blob = doc.str('blob');
      if (blob == null) continue;
      try {
        final json = jsonDecode(
          await VaultCrypto.decrypt(key, blob),
        ) as Map<String, Object?>;
        decrypted.add(
          VaultItem(
            id: doc.id,
            type: json['type'] as String? ?? 'note',
            title: json['title'] as String? ?? '',
            fields: {
              for (final MapEntry(:key, :value)
                  in ((json['fields'] as Map?) ?? const {}).entries)
                '$key': '$value',
            },
            favorite: json['favorite'] == true,
            updatedAt: doc.updatedAt,
          ),
        );
      } on SecretBoxAuthenticationError {
        // An item that fails authentication is skipped, never shown garbled.
      }
    }
    items = decrypted;
    notifyListeners();
  }

  Future<void> save({
    required String type,
    required String title,
    required Map<String, String> fields,
    bool favorite = false,
    String? id,
  }) async {
    final key = _key;
    if (key == null) throw StateError('The vault is locked.');
    if (title.trim().isEmpty) throw ArgumentError('Give this item a name.');
    final cleaned = {
      for (final MapEntry(:key, :value) in fields.entries)
        if (value.trim().isNotEmpty) key: value.trim(),
    };
    final item = VaultItem(
      id: id ?? '',
      type: type,
      title: title.trim(),
      fields: cleaned,
      favorite: favorite,
      updatedAt: DateTime.now(),
    );
    final blob = await VaultCrypto.encrypt(key, jsonEncode(item.toJson()));
    await appState.putDoc(Collections.vaultItems, {
      'blob': blob,
      'v': 1,
    }, id: id);
    await reload();
  }

  Future<void> delete(String id) async {
    await appState.deleteDoc(id);
    await reload();
  }

  /// Erases every item and the passcode. Used when the passcode is lost.
  Future<void> reset() async {
    for (final doc in appState.docs(Collections.vaultItems)) {
      await appState.repository.deleteDocument(doc.id);
    }
    final repo = appState.repository;
    await repo.writeSetting(VaultCrypto.verifierKey, '');
    await repo.writeSetting(VaultCrypto.saltKey, '');
    await appState.refresh(notifyLoading: false);
    lock();
  }

  void lock() {
    _key = null;
    items = const [];
    notifyListeners();
  }
}
