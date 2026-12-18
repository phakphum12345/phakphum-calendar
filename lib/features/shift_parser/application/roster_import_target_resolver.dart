/// Resolves the person whose shifts should be imported from a local roster.
///
/// A local import must never require Google identity. When no target name is
/// configured, one distinct source name is a safe default. Multiple possible
/// people are ambiguous and must be selected explicitly.
class RosterImportTargetResolution {
  const RosterImportTargetResolution({
    required this.targetNames,
    required this.availableNames,
    this.configuredTargetNotFound = false,
  });

  final List<String> targetNames;
  final List<String> availableNames;
  final bool configuredTargetNotFound;

  bool get hasTarget => targetNames.isNotEmpty;

  bool get requiresSelection =>
      targetNames.isEmpty && availableNames.length > 1;

  bool get hasNoIdentityEvidence =>
      targetNames.isEmpty && availableNames.isEmpty;
}

class RosterImportTargetResolver {
  const RosterImportTargetResolver();

  RosterImportTargetResolution resolve({
    required Iterable<String> configuredTargetNames,
    required Iterable<String> observedWorkerNames,
  }) {
    final configured = _distinctNames(configuredTargetNames);
    final observed = _distinctNames(observedWorkerNames);
    if (configured.isNotEmpty) {
      final exactMatches = observed
          .where((worker) => configured.any(
                (target) => _compact(worker) == _compact(target),
              ))
          .toList(growable: false);
      if (exactMatches.length == 1) {
        return RosterImportTargetResolution(
          targetNames: exactMatches,
          availableNames: observed,
        );
      }

      final partialMatches = observed
          .where((worker) => configured.any(
                (target) => _compact(worker).contains(_compact(target)),
              ))
          .toList(growable: false);
      if (partialMatches.length == 1) {
        return RosterImportTargetResolution(
          targetNames: partialMatches,
          availableNames: observed,
        );
      }

      return RosterImportTargetResolution(
        targetNames: const [],
        availableNames: observed,
        configuredTargetNotFound: partialMatches.isEmpty,
      );
    }

    return RosterImportTargetResolution(
      targetNames: observed.length == 1 ? observed : const [],
      availableNames: observed,
    );
  }

  List<String> _distinctNames(Iterable<String> values) {
    final byKey = <String, String>{};
    for (final value in values) {
      final display = value.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (display.isEmpty) continue;
      final key = display.toLowerCase();
      byKey.putIfAbsent(key, () => display);
    }
    return List.unmodifiable(byKey.values);
  }

  String _compact(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();
}
