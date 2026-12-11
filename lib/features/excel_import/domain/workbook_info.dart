import 'import_file.dart';
import 'worksheet_info.dart';

class WorkbookInfo {
  WorkbookInfo({
    required this.file,
    required List<WorksheetInfo> worksheets,
    List<String> metadataWarnings = const [],
  }) : worksheets = List.unmodifiable(worksheets),
       metadataWarnings = List.unmodifiable(metadataWarnings);

  final ImportFile file;
  final List<WorksheetInfo> worksheets;

  /// Source metadata that could not be read reliably. These warnings do not
  /// erase otherwise readable worksheets or imply that missing metadata is false.
  final List<String> metadataWarnings;

  int get worksheetCount => worksheets.length;
}
