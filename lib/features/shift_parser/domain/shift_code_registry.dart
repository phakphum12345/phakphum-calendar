import 'dart:convert';

import 'package:flutter/services.dart';

/// A source-specific interpretation of a roster code.
///
/// [timeExample] is descriptive evidence from a published template only.
/// It must never be used to create a shift's start/end time.
class ShiftCodeRegistryEntry {
  const ShiftCodeRegistryEntry({
    required this.id,
    required this.code,
    required this.category,
    required this.displayName,
    required this.locale,
    required this.meaning,
    required this.sourceIds,
    required this.contextual,
    required this.requiresLocalConfirmation,
    this.timeExample,
  });

  final String id;
  final String code;
  final String category;
  final String displayName;
  final String locale;
  final String meaning;
  final List<String> sourceIds;
  final bool contextual;
  final bool requiresLocalConfirmation;
  final String? timeExample;

  factory ShiftCodeRegistryEntry.fromJson(Map<String, dynamic> json) {
    return ShiftCodeRegistryEntry(
      id: _requiredString(json, 'id'),
      code: _requiredString(json, 'code'),
      category: _requiredString(json, 'category'),
      displayName: _requiredString(json, 'displayName'),
      locale: _requiredString(json, 'locale'),
      meaning: _requiredString(json, 'meaning'),
      sourceIds: _stringList(json, 'sourceIds'),
      contextual: json['contextual'] as bool? ?? true,
      requiresLocalConfirmation:
          json['requiresLocalConfirmation'] as bool? ?? true,
      timeExample: json['time'] as String?,
    );
  }
}

/// A public source that documents one or more roster layouts or legends.
class ShiftCodeRegistrySource {
  const ShiftCodeRegistrySource({
    required this.id,
    required this.name,
    required this.url,
    required this.formats,
    required this.evidence,
  });

  final String id;
  final String name;
  final String url;
  final List<String> formats;
  final String evidence;

  factory ShiftCodeRegistrySource.fromJson(Map<String, dynamic> json) {
    return ShiftCodeRegistrySource(
      id: _requiredString(json, 'id'),
      name: _requiredString(json, 'name'),
      url: _requiredString(json, 'url'),
      formats: _stringList(json, 'formats'),
      evidence: _requiredString(json, 'evidence'),
    );
  }
}

enum ShiftCodeLookupStatus {
  unknown,
  ambiguous,
  confirmationRequired,
  resolved,
}

/// Result of looking up an exact code, optionally within one source profile.
class ShiftCodeLookup {
  const ShiftCodeLookup({
    required this.code,
    required this.status,
    required this.candidates,
    required this.sourceKnown,
  });

  final String code;
  final ShiftCodeLookupStatus status;
  final List<ShiftCodeRegistryEntry> candidates;
  final bool sourceKnown;

  bool get needsReview =>
      status == ShiftCodeLookupStatus.ambiguous ||
      status == ShiftCodeLookupStatus.confirmationRequired ||
      status == ShiftCodeLookupStatus.unknown;
}

/// Read-only, evidence-backed index of roster codes.
///
/// Codes are matched exactly (including case and Thai characters). The
/// registry is a suggestion source, not an authority for local shift times.
class ShiftCodeRegistry {
  const ShiftCodeRegistry._({
    required this.schemaVersion,
    required this.registryVersion,
    required this.status,
    required this.normalizationPolicy,
    required this.sources,
    required this.entries,
  });

  final int schemaVersion;
  final String registryVersion;
  final String status;
  final String normalizationPolicy;
  final Map<String, ShiftCodeRegistrySource> sources;
  final List<ShiftCodeRegistryEntry> entries;

  factory ShiftCodeRegistry.fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Shift code registry must be a JSON object.');
    }

    final sourceRows = decoded['sources'];
    final entryRows = decoded['entries'];
    if (sourceRows is! List || entryRows is! List) {
      throw const FormatException(
        'Shift code registry requires sources and entries arrays.',
      );
    }

    final sources = <String, ShiftCodeRegistrySource>{};
    for (final row in sourceRows) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('Invalid shift code registry source.');
      }
      final item = ShiftCodeRegistrySource.fromJson(row);
      if (sources.containsKey(item.id)) {
        throw FormatException('Duplicate shift code source id: ${item.id}');
      }
      sources[item.id] = item;
    }

    final entries = <ShiftCodeRegistryEntry>[];
    final entryIds = <String>{};
    for (final row in entryRows) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('Invalid shift code registry entry.');
      }
      final item = ShiftCodeRegistryEntry.fromJson(row);
      if (!entryIds.add(item.id)) {
        throw FormatException('Duplicate shift code entry id: ${item.id}');
      }
      if (item.sourceIds.isEmpty ||
          item.sourceIds.any((id) => !sources.containsKey(id))) {
        throw FormatException(
          'Entry ${item.id} references a missing source.',
        );
      }
      entries.add(item);
    }

    return ShiftCodeRegistry._(
      schemaVersion: decoded['schemaVersion'] as int? ?? 1,
      registryVersion: decoded['registryVersion'] as String? ?? 'unknown',
      status: decoded['status'] as String? ?? 'unverified',
      normalizationPolicy:
          decoded['normalizationPolicy'] as String? ?? '',
      sources: Map.unmodifiable(sources),
      entries: List.unmodifiable(entries),
    );
  }

  ShiftCodeLookup lookup(String rawCode, {String? sourceId}) {
    final code = rawCode.trim();
    final normalizedSourceId = sourceId?.trim();
    final sourceKnown = normalizedSourceId == null ||
        sources.containsKey(normalizedSourceId);
    if (code.isEmpty || !sourceKnown) {
      return ShiftCodeLookup(
        code: code,
        status: ShiftCodeLookupStatus.unknown,
        candidates: const [],
        sourceKnown: sourceKnown,
      );
    }

    final matches = entries.where((entry) {
      if (entry.code != code) return false;
      return normalizedSourceId == null ||
          entry.sourceIds.contains(normalizedSourceId);
    }).toList(growable: false);

    final status = switch (matches.length) {
      0 => ShiftCodeLookupStatus.unknown,
      > 1 => ShiftCodeLookupStatus.ambiguous,
      _ when matches.single.contextual ||
              matches.single.requiresLocalConfirmation =>
        ShiftCodeLookupStatus.confirmationRequired,
      _ => ShiftCodeLookupStatus.resolved,
    };
    return ShiftCodeLookup(
      code: code,
      status: status,
      candidates: matches,
      sourceKnown: true,
    );
  }
}

/// Loads the bundled registry without making it part of parsing's sync path.
class ShiftCodeRegistryLoader {
  const ShiftCodeRegistryLoader({
    this.assetBundle,
    this.assetPath = 'assets/data/shift_code_registry.json',
  });

  final AssetBundle? assetBundle;
  final String assetPath;

  Future<ShiftCodeRegistry> load() async {
    final source = await (assetBundle ?? rootBundle).loadString(assetPath);
    return ShiftCodeRegistry.fromJsonString(source);
  }
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing or invalid registry field: $key');
  }
  return value;
}

List<String> _stringList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List || value.any((item) => item is! String)) {
    throw FormatException('Missing or invalid registry list: $key');
  }
  return List.unmodifiable(value.cast<String>());
}
