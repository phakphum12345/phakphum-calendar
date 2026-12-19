import 'import_file.dart';
import 'worksheet_info.dart';
import 'xlsx_embedded_media_asset.dart';

class WorkbookInfo {
  WorkbookInfo({
    required this.file,
    required List<WorksheetInfo> worksheets,
    List<String> metadataWarnings = const [],
    List<WorkbookDefinedNameInfo> definedNames = const [],
    List<XlsxEmbeddedMediaAsset> embeddedMediaAssets = const [],
  }) : definedNames = List.unmodifiable(definedNames),
       worksheets = List.unmodifiable(worksheets),
       metadataWarnings = List.unmodifiable(metadataWarnings),
       embeddedMediaAssets = List.unmodifiable(embeddedMediaAssets);

  final ImportFile file;
  final List<WorksheetInfo> worksheets;
  /// OOXML defined names retained as source metadata; never auto-applied as mappings.
  final List<WorkbookDefinedNameInfo> definedNames;

  /// Source metadata that could not be read reliably. These warnings do not
  /// erase otherwise readable worksheets or imply that missing metadata is false.
  final List<String> metadataWarnings;

  /// Bounded, validated images found through internal worksheet drawing links.
  /// This is source evidence only and is never converted into roster cells.
  final List<XlsxEmbeddedMediaAsset> embeddedMediaAssets;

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
