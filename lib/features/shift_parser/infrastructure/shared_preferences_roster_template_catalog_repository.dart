import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/roster_template_catalog.dart';
import '../domain/roster_template_catalog_repository.dart';

class RosterTemplateCatalogCodec {
  const RosterTemplateCatalogCodec();

  static const formatVersion = 1;

  String encode(RosterTemplateCatalog catalog) => jsonEncode({
    'formatVersion': formatVersion,
    'templates': catalog.templates.map((item) => item.toJson()).toList(),
  });

  RosterTemplateCatalog decode(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('Malformed roster template catalog: $error');
    }
    if (decoded is! Map<String, Object?> ||
        decoded['formatVersion'] != formatVersion ||
        decoded['templates'] is! List) {
      throw const FormatException('Unsupported roster template catalog.');
    }
    final raw = decoded['templates'] as List;
    if (raw.any((item) => item is! Map<String, Object?>)) {
      throw const FormatException('Invalid roster template catalog entry.');
    }
    return RosterTemplateCatalog(
      raw
          .cast<Map<String, Object?>>()
          .map(RosterTemplateRecord.fromJson),
    );
  }
}

/// Local persistence boundary for reviewer-approved reusable layout templates.
/// The catalog stores no staff names, assignments, or raw OCR text.
class SharedPreferencesRosterTemplateCatalogRepository
    implements RosterTemplateCatalogRepository {
  factory SharedPreferencesRosterTemplateCatalogRepository({
    required String userNamespace,
    SharedPreferencesAsync? preferences,
    RosterTemplateCatalogCodec codec = const RosterTemplateCatalogCodec(),
  }) {
    if (userNamespace.trim().isEmpty) {
      throw ArgumentError.value(
        userNamespace,
        'userNamespace',
        'A stable authenticated user namespace is required.',
      );
    }
    return SharedPreferencesRosterTemplateCatalogRepository._(
      userNamespace.trim(),
      preferences,
      codec,
    );
  }

  SharedPreferencesRosterTemplateCatalogRepository._(
    this._userNamespace,
    this._preferences,
    this.codec,
  );

  static const storageKeyPrefix = 'shift_tools.roster_template_catalog.v1';

  final String _userNamespace;
  SharedPreferencesAsync? _preferences;
  final RosterTemplateCatalogCodec codec;

  String get storageKey =>
      '$storageKeyPrefix.${sha256.convert(utf8.encode(_userNamespace))}';

  SharedPreferencesAsync get _store =>
      _preferences ??= SharedPreferencesAsync();

  @override
  Future<RosterTemplateCatalog> load() async {
    final payload = await _store.getString(storageKey);
    return payload == null
        ? RosterTemplateCatalog(const [])
        : codec.decode(payload);
  }

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog catalog) async {
    await _store.setString(storageKey, codec.encode(catalog));
    final payload = await _store.getString(storageKey);
    if (payload == null) {
      throw StateError('Roster template catalog read-back failed.');
    }
    return codec.decode(payload);
  }
}
