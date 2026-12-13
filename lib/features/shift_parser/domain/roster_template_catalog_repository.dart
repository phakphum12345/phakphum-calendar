import 'roster_template_catalog.dart';

/// Persistence boundary for user-scoped roster layout templates.
abstract interface class RosterTemplateCatalogRepository {
  Future<RosterTemplateCatalog> load();

  /// Persists and reads back the exact catalog snapshot.
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog catalog);
}
