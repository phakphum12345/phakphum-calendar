/// Resolves the person whose shifts should be imported from a local roster.
////
//// A local import must never require Google identity. If the user has not
//// entered a target name, a single distinct person in the source can be used
//// as a safe default. Multiple people are ambiguous and must be selected
//// explicitly; they are never merged into one personal schedule.
class RosterImportTargetResolution {
  const RosterImportTargetResolution({
    required this.targetNames,
    required this.availableNames,
  });

  final List<String> targetNames;
  final List<String> availableNames;

  bool get hasTarget => targetNames.isNotEmpty;
  bool get requiresSelection => targetNames.isEmpty && availableNames.length > 1;
  bool get hasNoIdentityEvidence => targetNames.isEmpty && availableNames.isEmpty;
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
      return RosterImportTargetResolution(
        targetNames: configured,
        availableNames: observed,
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
      final display = value.trim().replaceAll(RegExp(r'\\s+'), ' ');
      if (display.isEmpty) continue;
      final key = display.toLowerCase();
      byKey.putIfAbsent(key, () => display);
    }
    return List.unmodifiable(byKey.values);
  }
}
