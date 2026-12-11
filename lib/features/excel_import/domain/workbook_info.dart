import 'import_file.dart';
import 'worksheet_info.dart';

class WorkbookInfo {
  WorkbookInfo({
    required this.file,
    required List<WorksheetInfo> worksheets,
    List<String> metadataWarnings = const [],
    List<WorkbookDefinedNameInfo> definedNames = const [],
  }) : definedNames = List.unmodifiable(definedNames),
       worksheets = List.unmodifiable(worksheets),
       metadataWarnings = List.unmodifiable(metadataWarnings);

  final ImportFile file;
  final List<WorksheetInfo> worksheets;
  /// OOXML defined names retained as source metadata; never auto-applied as mappings.
  final List<WorkbookDefinedNameInfo> definedNames;

  /// Source metadata that could not be read reliably. These warnings do not
  /// erase otherwise readable worksheets or imply that missing metadata is false.
  final List<String> metadataWarnings;

  int get worksheetCount => worksheets.length;
}

class WorkbookDefinedNameInfo {
  const WorkbookDefinedNameInfo({
    required this.name,
    required this.formula,
    this.localSheetId,
    this.hidden = false,
  });

  final String name;
  final String formula;
  final int? localSheetId;
  final bool hidden;
}
