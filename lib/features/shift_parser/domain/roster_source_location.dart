/// Describes what a source locator actually represents. Coordinates are never
/// assumed to be original worksheet coordinates merely because they are numeric.
enum RosterSourceLocationKind {
  originalGridCell,
  ocrTextSequence,
  imageBoundingBox,
  pdfTextGeometry,
  generatedSequence,
  unknown,
}

/// Optional normalized image/PDF rectangle, with origin at the top-left.
class RosterSourceBounds {
  RosterSourceBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  }) {
    if (!left.isFinite || !top.isFinite || !right.isFinite || !bottom.isFinite ||
        left < 0 || top < 0 || right > 1 || bottom > 1 ||
        right <= left || bottom <= top) {
      throw ArgumentError('Source bounds must be a non-empty rectangle within 0..1.');
    }
  }

  final double left;
  final double top;
  final double right;
  final double bottom;
}

/// Original/cropped image lineage. A null crop rectangle is explicitly unknown;
/// OCR observation bounds remain in cropped-image normalized coordinates.
class RosterImageProvenance {
  RosterImageProvenance({
    required this.sourceFileName,
    required this.originalFingerprint,
    required this.croppedFingerprint,
    required this.originalWidth,
    required this.originalHeight,
    required this.croppedWidth,
    required this.croppedHeight,
    required this.cropRectInOriginalImage,
  }) {
    if (sourceFileName.trim().isEmpty ||
        originalFingerprint.trim().isEmpty ||
        croppedFingerprint.trim().isEmpty) {
      throw ArgumentError('Image provenance identifiers must not be empty.');
    }
    if (originalWidth <= 0 ||
        originalHeight <= 0 ||
        croppedWidth <= 0 ||
        croppedHeight <= 0) {
      throw ArgumentError('Image dimensions must be positive.');
    }
    final rect = cropRectInOriginalImage;
    if (rect != null &&
        (rect.left < 0 ||
            rect.top < 0 ||
            rect.right > originalWidth ||
            rect.bottom > originalHeight ||
            rect.right <= rect.left ||
            rect.bottom <= rect.top)) {
      throw ArgumentError('Crop rectangle must be inside the original image.');
    }
  }

  final String sourceFileName;
  final String originalFingerprint;
  final String croppedFingerprint;
  final int originalWidth;
  final int originalHeight;
  final int croppedWidth;
  final int croppedHeight;
  final RosterImagePixelRect? cropRectInOriginalImage;

  bool get hasOriginalImageTransform => cropRectInOriginalImage != null;

  /// Maps a normalized OCR box in the cropped bitmap back to normalized
  /// coordinates in the orientation-normalized original image.
  ///
  /// The crop rectangle must have been measured by the crop UI in the same
  /// pixel coordinate space represented by [originalWidth] and
  /// [originalHeight]. This method deliberately refuses to guess when the
  /// cropper did not provide that rectangle. Rotation and mirroring must be
  /// normalized before this mapping is used.
  RosterSourceBounds mapCroppedBoundsToOriginalImage(
    RosterSourceBounds croppedBounds,
  ) {
    final crop = cropRectInOriginalImage;
    if (crop == null) {
      throw StateError(
        'Cannot map OCR geometry while the crop rectangle is unknown.',
      );
    }

    final cropWidth = crop.right - crop.left;
    final cropHeight = crop.bottom - crop.top;
    return RosterSourceBounds(
      left: (crop.left + croppedBounds.left * cropWidth) / originalWidth,
      top: (crop.top + croppedBounds.top * cropHeight) / originalHeight,
      right: (crop.left + croppedBounds.right * cropWidth) / originalWidth,
      bottom: (crop.top + croppedBounds.bottom * cropHeight) / originalHeight,
    );
  }

  Map<String, Object?> toMap() => {
    'sourceFileName': sourceFileName,
    'originalFingerprint': originalFingerprint,
    'croppedFingerprint': croppedFingerprint,
    'originalDimensions': {
      'width': originalWidth,
      'height': originalHeight,
    },
    'croppedDimensions': {
      'width': croppedWidth,
      'height': croppedHeight,
    },
    'cropRectInOriginalImage': cropRectInOriginalImage?.toMap(),
    'cropTransformStatus': hasOriginalImageTransform ? 'known' : 'unknown',
    'ocrGeometryCoordinateSpace': 'cropped_image_normalized',
  };
}

class RosterImagePixelRect {
  const RosterImagePixelRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;

  Map<String, int> toMap() => {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };
}

/// Typed source evidence for a roster assignment.
class RosterSourceLocation {
  const RosterSourceLocation._({
    required this.kind,
    required this.reference,
    this.rowIndex,
    this.columnIndex,
    this.pageIndex,
    this.bounds,
  });

  factory RosterSourceLocation.originalGridCell({
    required String reference,
    required int rowIndex,
    required int columnIndex,
    int? pageIndex,
  }) => _grid(
    kind: RosterSourceLocationKind.originalGridCell,
    reference: reference,
    rowIndex: rowIndex,
    columnIndex: columnIndex,
    pageIndex: pageIndex,
  );

  factory RosterSourceLocation.ocrTextSequence({
    required String reference,
    required int rowIndex,
    required int columnIndex,
    int? pageIndex,
  }) => _grid(
    kind: RosterSourceLocationKind.ocrTextSequence,
    reference: reference,
    rowIndex: rowIndex,
    columnIndex: columnIndex,
    pageIndex: pageIndex,
  );

  factory RosterSourceLocation.imageBoundingBox({
    required String reference,
    required RosterSourceBounds bounds,
    int? pageIndex,
  }) => RosterSourceLocation._(
    kind: RosterSourceLocationKind.imageBoundingBox,
    reference: _requireReference(reference),
    pageIndex: pageIndex,
    bounds: bounds,
  );

  factory RosterSourceLocation.pdfTextGeometry({
    required String reference,
    required RosterSourceBounds bounds,
    int? pageIndex,
  }) => RosterSourceLocation._(
    kind: RosterSourceLocationKind.pdfTextGeometry,
    reference: _requireReference(reference),
    pageIndex: pageIndex,
    bounds: bounds,
  );

  factory RosterSourceLocation.generatedSequence({
    required String reference,
    required int rowIndex,
    required int columnIndex,
    int? pageIndex,
  }) => _grid(
    kind: RosterSourceLocationKind.generatedSequence,
    reference: reference,
    rowIndex: rowIndex,
    columnIndex: columnIndex,
    pageIndex: pageIndex,
  );

  factory RosterSourceLocation.unknown({String reference = 'unknown'}) =>
      RosterSourceLocation._(
        kind: RosterSourceLocationKind.unknown,
        reference: _requireReference(reference),
      );

  static RosterSourceLocation _grid({
    required RosterSourceLocationKind kind,
    required String reference,
    required int rowIndex,
    required int columnIndex,
    int? pageIndex,
  }) {
    if (rowIndex < 0 || columnIndex < 0 || (pageIndex != null && pageIndex < 0)) {
      throw ArgumentError('Source sequence indices must be zero-based and non-negative.');
    }
    return RosterSourceLocation._(
      kind: kind,
      reference: _requireReference(reference),
      rowIndex: rowIndex,
      columnIndex: columnIndex,
      pageIndex: pageIndex,
    );
  }

  static String _requireReference(String value) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, 'reference', 'Must not be empty.');
    }
    return value;
  }

  final RosterSourceLocationKind kind;
  final String reference;
  /// Zero-based source-grid or recognized-text sequence row, when applicable.
  final int? rowIndex;
  /// Zero-based source-grid or recognized-text sequence column, when applicable.
  final int? columnIndex;
  /// Zero-based PDF page index when this locator belongs to a PDF source.
  final int? pageIndex;
  /// Present only when the OCR/PDF provider supplied geometric evidence.
  final RosterSourceBounds? bounds;
}


/// Provider-supplied OCR geometry. This is a word/line observation, never an inferred roster cell.
class RosterSourceObservation {
  RosterSourceObservation({
    required this.id,
    required this.text,
    required this.bounds,
    this.confidence,
    this.pageIndex,
    this.sourceAssetId,
    this.coordinateSpace = 'cropped_image_normalized_top_left',
    this.textRedacted = false,
  }) {
    if (id.trim().isEmpty ||
        (!textRedacted && text.trim().isEmpty) ||
        coordinateSpace.trim().isEmpty ||
        (sourceAssetId != null && sourceAssetId!.trim().isEmpty) ||
        (pageIndex != null && pageIndex! < 0)) {
      throw ArgumentError('OCR observation identity, text and coordinate space must not be empty.');
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 100)) {
      throw ArgumentError.value(confidence, 'confidence');
    }
  }

  final String id;
  final String text;
  final RosterSourceBounds bounds;
  final double? confidence;
  /// Zero-based PDF page index; null for single-image/non-PDF sources.
  final int? pageIndex;
  /// Stable worksheet/drawing-anchor occurrence identity for embedded XLSX OCR.
  final String? sourceAssetId;
  final String coordinateSpace;
  /// True when durable provenance intentionally omits OCR text for privacy.
  final bool textRedacted;
}
