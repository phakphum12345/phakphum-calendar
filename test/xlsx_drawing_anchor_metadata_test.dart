import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:phakphum_calendar/features/excel_import/data/xlsx_workbook_metadata_reader.dart';

void main() {
  const reader = XlsxWorkbookMetadataReader();

  test('retains drawing object kinds and exact worksheet cell anchor coordinates', () {
    final result = reader.readEntries(_workbookEntries('''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>4</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>8</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic><xdr:nvPicPr/></xdr:pic>
          <xdr:clientData/>
        </xdr:twoCellAnchor>
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>6</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>9</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:sp><xdr:nvSpPr/></xdr:sp>
          <xdr:clientData/>
        </xdr:oneCellAnchor>
        <xdr:twoCellAnchor><xdr:clientData/></xdr:twoCellAnchor>
      </xdr:wsDr>
    '''));

    final anchors = result.worksheets['Roster']!.drawingAnchors;
    expect(anchors, hasLength(2));
    expect(anchors[0].drawingPartName, 'xl/drawings/drawing1.xml');
    expect(anchors[0].anchorType, 'twoCellAnchor');
    expect(anchors[0].objectKinds, ['pic']);
    expect(anchors[0].fromRowIndex, 2);
    expect(anchors[0].fromColumnIndex, 1);
    expect(anchors[0].toRowIndex, 8);
    expect(anchors[0].toColumnIndex, 4);
    expect(anchors[1].anchorType, 'oneCellAnchor');
    expect(anchors[1].objectKinds, ['sp']);
    expect(anchors[1].fromRowIndex, 9);
    expect(anchors[1].fromColumnIndex, 6);
    expect(anchors[1].toRowIndex, isNull);
    expect(anchors[1].hasCellOrigin, isTrue);
  });

  test('follows only the drawing relationship referenced by the worksheet', () {
    final entries = _workbookEntries('''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>4</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>8</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic/>
        </xdr:twoCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/worksheets/_rels/sheet1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdDrawing" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>
        <Relationship Id="rIdOrphan" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/orphan.xml"/>
      </Relationships>
    ''';
    entries['xl/drawings/orphan.xml'] = '''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>9</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>9</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic/>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''';

    final anchors = reader.readEntries(entries).worksheets['Roster']!.drawingAnchors;
    expect(anchors, hasLength(1));
    expect(anchors.single.drawingPartName, 'xl/drawings/drawing1.xml');
  });

  test('keeps malformed and absolute drawing anchors coordinate-unknown', () {
    final result = reader.readEntries(_workbookEntries('''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:twoCellAnchor><xdr:pic/></xdr:twoCellAnchor>
        <xdr:absoluteAnchor><xdr:pos x="0" y="0"/><xdr:ext cx="1" cy="1"/><xdr:pic/></xdr:absoluteAnchor>
        <xdr:twoCellAnchor>
          <xdr:from><xdr:ext><xdr:col>3</xdr:col></xdr:ext><xdr:row>4</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>5</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>6</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic/>
        </xdr:twoCellAnchor>
        <xdr:twoCellAnchor>
          <xdr:from><xdr:row>4</xdr:row><xdr:col>3</xdr:col><xdr:colOff>0</xdr:colOff><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>5</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>6</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic/>
        </xdr:twoCellAnchor>
      </xdr:wsDr>
    '''));

    final anchors = result.worksheets['Roster']!.drawingAnchors;
    expect(anchors, hasLength(4));
    expect(anchors.first.fromRowIndex, isNull);
    expect(anchors.first.toColumnIndex, isNull);
    expect(anchors[1].anchorType, 'absoluteAnchor');
    expect(anchors[1].hasCellOrigin, isFalse);
    expect(anchors[2].fromColumnIndex, isNull);
    expect(anchors[2].toColumnIndex, 5);
    expect(anchors[3].fromRowIndex, isNull);
    expect(anchors[3].fromColumnIndex, isNull);
    expect(result.warnings.join(' '), contains('absolute drawing anchor'));
    expect(result.warnings.join(' '), contains('ไม่มี from marker'));
  });

  test('resolves picture embeds to exact internal media package parts', () {
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>4</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>8</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic>
            <xdr:blipFill><a:blip r:embed="rIdImage1"/></xdr:blipFill>
          </xdr:pic>
        </xdr:twoCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdImage1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster-photo.png"/>
      </Relationships>
    ''';
    // Deliberately malformed image bytes exercise signature rejection while
    // retaining the exact source relationship and anchor metadata.
    entries['__part__/xl/media/roster-photo.png'] = '';

    final result = reader.readEntries(entries);
    final anchor = result.worksheets['Roster']!.drawingAnchors.single;

    expect(anchor.objectKinds, ['pic']);
    expect(anchor.fromRowIndex, 2);
    expect(anchor.fromColumnIndex, 1);
    expect(anchor.toRowIndex, 8);
    expect(anchor.toColumnIndex, 4);
    expect(anchor.mediaPartNames, ['xl/media/roster-photo.png']);
    expect(anchor.mediaReferences, hasLength(1));
    expect(anchor.mediaReferences.single.relationshipId, 'rIdImage1');
    expect(
      anchor.mediaReferences.single.mediaPartName,
      'xl/media/roster-photo.png',
    );
  });

  test('loads drawing image relationships from actual XLSX package parts', () {
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>5</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>7</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdImage"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdImage" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/embedded-roster.png"/>
      </Relationships>
    ''';

    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    archive.addFile(
      ArchiveFile(
        'xl/media/embedded-roster.png',
        4,
        Uint8List.fromList([0x89, 0x50, 0x4e, 0x47]),
      ),
    );
    final bytes = ZipEncoder().encode(archive);

    final result = reader.read(bytes);
    final anchor = result.worksheets['Roster']!.drawingAnchors.single;

    expect(anchor.mediaPartNames, ['xl/media/embedded-roster.png']);
    expect(anchor.fromRowIndex, 7);
    expect(anchor.fromColumnIndex, 5);
    expect(
      result.warnings.join(' '),
      contains('embedded media'),
    );
  });

  test('does not retain external, missing or out-of-package image targets', () {
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdExternal"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>2</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>3</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdMissing"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>3</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>4</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdOutside"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>4</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>5</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdEscape"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdExternal" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="https://example.com/roster.png" TargetMode="External"/>
        <Relationship Id="rIdOutside" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../../docProps/core.xml"/>
        <Relationship Id="rIdEscape" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../../../xl/media/escape.png"/>
      </Relationships>
    ''';

    entries['__part__/xl/media/escape.png'] = '';

    final result = reader.readEntries(entries);
    final anchors = result.worksheets['Roster']!.drawingAnchors;

    expect(anchors, hasLength(4));
    expect(anchors.every((anchor) => anchor.mediaPartNames.isEmpty), isTrue);
    expect(result.warnings.join(' '), contains('ภายนอก'));
    expect(result.warnings.join(' '), contains('rIdMissing'));
    expect(result.warnings.join(' '), contains('อยู่นอก xl/media'));
  });

  test('rejects image mapping when a non-image relationship reuses its Id', () {
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdShared"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdShared" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster-photo.png"/>
        <Relationship Id="rIdShared" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com" TargetMode="External"/>
      </Relationships>
    ''';
    entries['__part__/xl/media/roster-photo.png'] = '';

    final result = reader.readEntries(entries);
    final anchor = result.worksheets['Roster']!.drawingAnchors.single;

    expect(anchor.mediaPartNames, isEmpty);
    expect(result.warnings.join(' '), contains('relationship Id ซ้ำข้ามชนิด'));
  });

  test('keeps malformed drawing XML as unknown rather than positive evidence', () {
    final entries = _workbookEntries('''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:twoCellAnchor><xdr:pic/></xdr:twoCellAnchor>
      </xdr:wsDr>
    ''')..['xl/drawings/drawing1.xml'] = '<xdr:wsDr';
    final result = reader.readEntries(entries);

    expect(result.worksheets['Roster']!.drawingAnchors, isEmpty);
    expect(result.warnings.join(' '), contains('คงหลักฐานเป็น unknown'));
    expect(result.warnings.join(' '), isNot(contains('Workbook มี drawing anchors/objects')));
  });

  test('keeps missing worksheet drawing relationships explicitly unknown', () {
    final entries = _workbookEntries('''
      <xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">
        <xdr:twoCellAnchor><xdr:pic/></xdr:twoCellAnchor>
      </xdr:wsDr>
    ''')..remove('xl/worksheets/_rels/sheet1.xml.rels');
    final result = reader.readEntries(entries);

    expect(result.worksheets['Roster']!.drawingAnchors, isEmpty);
    expect(result.warnings.join(' '), contains('anchor evidence คงเป็น unknown'));
    expect(result.warnings.join(' '), isNot(contains('Workbook มี drawing anchors/objects')));
  });
  test('extracts validated image bytes once and preserves every drawing source', () {
    final imageBytes = Uint8List.fromList(
      img.encodePng(img.Image(width: 2, height: 3)),
    );
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdFirst"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>5</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>7</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdSecond"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdFirst" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster.png"/>
        <Relationship Id="rIdSecond" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster.png"/>
      </Relationships>
    ''';

    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    archive.addFile(
      ArchiveFile('xl/media/roster.png', imageBytes.length, imageBytes),
    );
    final bytes = ZipEncoder().encode(archive);

    final result = reader.read(bytes);

    expect(result.embeddedMediaAssets, hasLength(1));
    final asset = result.embeddedMediaAssets.single;
    expect(asset.mediaPartName, 'xl/media/roster.png');
    expect(asset.mimeType, 'image/png');
    expect(asset.width, 2);
    expect(asset.height, 3);
    expect(asset.bytes, imageBytes);
    expect(asset.sha256, startsWith('sha256:'));
    expect(asset.workbookFingerprint, startsWith('sha256:'));
    expect(asset.sources, hasLength(2));
    expect(
      asset.sources.map((source) => source.relationshipId),
      unorderedEquals(['rIdFirst', 'rIdSecond']),
    );
    expect(
      asset.sources.map((source) => source.worksheetName).toSet(),
      {'Roster'},
    );
    expect(
      asset.sources.map((source) => source.fromRowIndex),
      unorderedEquals([2, 7]),
    );
  });

  test('rejects media with forged image dimensions before decoding', () {
    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdImage"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdImage" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/oversized.png"/>
      </Relationships>
    ''';
    final oversizedHeader = Uint8List(24)
      ..setRange(0, 8, const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
      ..setRange(8, 12, const [0, 0, 0, 13])
      ..setRange(12, 16, const [0x49, 0x48, 0x44, 0x52]);
    final headerData = ByteData.sublistView(oversizedHeader);
    headerData.setUint32(16, 9000, Endian.big);
    headerData.setUint32(20, 9000, Endian.big);

    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    archive.addFile(
      ArchiveFile(
        'xl/media/oversized.png',
        oversizedHeader.length,
        oversizedHeader,
      ),
    );

    final result = reader.read(ZipEncoder().encode(archive));

    expect(result.embeddedMediaAssets, isEmpty);
    expect(result.warnings.join(' '), contains('dimension'));
  });

  test('preflight rejects Unix symbolic-link payloads before ZIP decoding', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'))
      ..addFile(ArchiveFile.string('xl/media/link', 'symbolic-link target'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final entryOffset = _centralDirectoryEntryOffset(bytes, 'xl/media/link');
    final data = ByteData.sublistView(bytes);

    // Unix creator + S_IFLNK. Archive 3.x resolves link contents during
    // ZipDecoder construction, so this must be rejected by the preflight.
    data.setUint16(entryOffset + 4, 0x0314, Endian.little);
    data.setUint32(entryOffset + 38, 0xa1ff0000, Endian.little);

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsFormatException,
    );
  });

  test('preflight accepts the OOXML data descriptor flag exception', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final encoded = Uint8List.fromList(ZipEncoder().encode(archive));
    final bytes = _withDataDescriptorFlagMismatch(
      encoded,
      'xl/workbook.xml',
    );

    // Ensure the synthetic descriptor fixture remains a decodable ZIP.
    expect(ZipDecoder().decodeBytes(bytes).files, hasLength(1));
    expect(() => reader.validateArchiveContainer(bytes), returnsNormally);
  });

  test('preflight rejects ZIP entries that exceed the expansion budget', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final entryOffset = _centralDirectoryEntryOffset(bytes, 'xl/workbook.xml');
    final data = ByteData.sublistView(bytes);
    final localHeaderOffset = data.getUint32(entryOffset + 42, Endian.little);
    const oversizedLength = 128 * 1024 * 1024 + 1;
    data.setUint32(entryOffset + 24, oversizedLength, Endian.little);
    data.setUint32(
      localHeaderOffset + 22,
      oversizedLength,
      Endian.little,
    );

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('declared uncompressed size exceeds'),
        ),
      ),
    );
  });

  test('preflight rejects ZIP64 entry sizes until extended bounds are supported', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final entryOffset = _centralDirectoryEntryOffset(bytes, 'xl/workbook.xml');
    final data = ByteData.sublistView(bytes);
    data.setUint32(entryOffset + 24, 0xffffffff, Endian.little);

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsFormatException,
    );
  });

  test('preflight rejects Zip64 sentinels in local file headers', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final centralEntry = _centralDirectoryEntryOffset(
      bytes,
      'xl/workbook.xml',
    );
    final data = ByteData.sublistView(bytes);
    final localHeaderOffset = data.getUint32(
      centralEntry + 42,
      Endian.little,
    );
    data.setUint32(localHeaderOffset + 22, 0xffffffff, Endian.little);

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('Zip64 XLSX local file entries'),
        ),
      ),
    );
  });

  test('preflight rejects a local file header signature mismatch', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final centralEntry = _centralDirectoryEntryOffset(
      bytes,
      'xl/workbook.xml',
    );
    final data = ByteData.sublistView(bytes);
    final localHeaderOffset = data.getUint32(
      centralEntry + 42,
      Endian.little,
    );
    data.setUint32(localHeaderOffset, 0xdeadbeef, Endian.little);

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsFormatException,
    );
  });

  test('preflight rejects mismatched local and central file names', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('xl/workbook.xml', '<workbook/>'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final centralEntry = _centralDirectoryEntryOffset(
      bytes,
      'xl/workbook.xml',
    );
    final data = ByteData.sublistView(bytes);
    final localHeaderOffset = data.getUint32(
      centralEntry + 42,
      Endian.little,
    );
    bytes[localHeaderOffset + 30] ^= 0x01;

    expect(
      () => reader.validateArchiveContainer(bytes),
      throwsFormatException,
    );
  });


  test('validates an animated GIF using only its first frame', () {
    final encoder = img.GifEncoder();
    for (var index = 0; index < 24; index++) {
      encoder.addFrame(img.Image(width: 2, height: 3), duration: 5);
    }
    final animatedGif = encoder.finish();
    if (animatedGif == null) {
      throw StateError('Test GIF encoder did not produce bytes.');
    }

    final entries = _workbookEntries('''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:oneCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdImage"/></xdr:blipFill></xdr:pic>
        </xdr:oneCellAnchor>
      </xdr:wsDr>
    ''');
    entries['xl/drawings/_rels/drawing1.xml.rels'] = '''
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rIdImage" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster.gif"/>
      </Relationships>
    ''';

    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    archive.addFile(
      ArchiveFile('xl/media/roster.gif', animatedGif.length, animatedGif),
    );

    final result = reader.read(ZipEncoder().encode(archive));

    expect(result.embeddedMediaAssets, hasLength(1));
    final asset = result.embeddedMediaAssets.single;
    expect(asset.mimeType, 'image/gif');
    expect(asset.width, 2);
    expect(asset.height, 3);
    expect(asset.bytes, animatedGif);
    expect(asset.firstFramePngBytes, isNotNull);
    expect(
      asset.firstFramePngBytes!.take(8).toList(),
      [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
    );
  });

}

Map<String, String> _workbookEntries(String drawingXml) => {
  'xl/workbook.xml': '''
    <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets>
    </workbook>
  ''',
  'xl/_rels/workbook.xml.rels': '''
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
    </Relationships>
  ''',
  'xl/worksheets/sheet1.xml': '''
    <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <drawing r:id="rIdDrawing"/>
    </worksheet>
  ''',
  'xl/worksheets/_rels/sheet1.xml.rels': '''
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rIdDrawing" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>
    </Relationships>
  ''',
  'xl/drawings/drawing1.xml': drawingXml,
};

Uint8List _withDataDescriptorFlagMismatch(
  Uint8List original,
  String wantedName,
) {
  final originalData = ByteData.sublistView(original);
  final entryOffset = _centralDirectoryEntryOffset(original, wantedName);
  final endRecordOffset = _endOfCentralDirectoryOffset(original);
  final centralDirectoryOffset =
      originalData.getUint32(endRecordOffset + 16, Endian.little);
  final localHeaderOffset =
      originalData.getUint32(entryOffset + 42, Endian.little);
  final localNameLength =
      originalData.getUint16(localHeaderOffset + 26, Endian.little);
  final localExtraLength =
      originalData.getUint16(localHeaderOffset + 28, Endian.little);
  final dataOffset = localHeaderOffset + 30 + localNameLength + localExtraLength;
  final crc32 = originalData.getUint32(entryOffset + 16, Endian.little);
  final compressedSize =
      originalData.getUint32(entryOffset + 20, Endian.little);
  final uncompressedSize =
      originalData.getUint32(entryOffset + 24, Endian.little);
  if (dataOffset + compressedSize != centralDirectoryOffset) {
    throw StateError('The one-entry test ZIP has unexpected trailing data.');
  }

  const descriptorLength = 16;
  final descriptor = ByteData(descriptorLength)
    ..setUint32(0, 0x08074b50, Endian.little)
    ..setUint32(4, crc32, Endian.little)
    ..setUint32(8, compressedSize, Endian.little)
    ..setUint32(12, uncompressedSize, Endian.little);
  final bytes = Uint8List(original.length + descriptorLength);
  bytes.setRange(0, centralDirectoryOffset, original);
  bytes.setRange(
    centralDirectoryOffset,
    centralDirectoryOffset + descriptorLength,
    descriptor.buffer.asUint8List(),
  );
  bytes.setRange(
    centralDirectoryOffset + descriptorLength,
    bytes.length,
    original,
    centralDirectoryOffset,
  );

  final data = ByteData.sublistView(bytes);
  const dataDescriptorFlag = 0x0008;
  final localFlags = data.getUint16(localHeaderOffset + 6, Endian.little);
  data.setUint16(
    localHeaderOffset + 6,
    localFlags | dataDescriptorFlag,
    Endian.little,
  );
  data.setUint32(localHeaderOffset + 14, 0, Endian.little);
  data.setUint32(localHeaderOffset + 18, 0, Endian.little);
  data.setUint32(localHeaderOffset + 22, 0, Endian.little);

  final updatedEndRecordOffset = endRecordOffset + descriptorLength;
  data.setUint32(
    updatedEndRecordOffset + 16,
    centralDirectoryOffset + descriptorLength,
    Endian.little,
  );
  final updatedEntryOffset = _centralDirectoryEntryOffset(bytes, wantedName);
  final centralFlags = data.getUint16(updatedEntryOffset + 8, Endian.little);
  data.setUint16(
    updatedEntryOffset + 8,
    centralFlags & ~dataDescriptorFlag,
    Endian.little,
  );
  return bytes;
}

int _endOfCentralDirectoryOffset(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final searchStart = bytes.length > 22 + 0xffff
      ? bytes.length - 22 - 0xffff
      : 0;
  for (var offset = bytes.length - 22; offset >= searchStart; offset--) {
    if (data.getUint32(offset, Endian.little) != 0x06054b50) continue;
    final commentLength = data.getUint16(offset + 20, Endian.little);
    if (offset + 22 + commentLength == bytes.length) return offset;
  }
  throw StateError('Test ZIP has no end-of-central-directory record.');
}

int _centralDirectoryEntryOffset(Uint8List bytes, String wantedName) {
  final data = ByteData.sublistView(bytes);
  final endRecordOffset = _endOfCentralDirectoryOffset(bytes);
  var cursor = data.getUint32(endRecordOffset + 16, Endian.little);
  final entryCount = data.getUint16(endRecordOffset + 10, Endian.little);
  for (var index = 0; index < entryCount; index++) {
    final nameLength = data.getUint16(cursor + 28, Endian.little);
    final extraLength = data.getUint16(cursor + 30, Endian.little);
    final commentLength = data.getUint16(cursor + 32, Endian.little);
    final name = String.fromCharCodes(
      bytes.sublist(cursor + 46, cursor + 46 + nameLength),
    );
    if (name == wantedName) return cursor;
    cursor += 46 + nameLength + extraLength + commentLength;
  }
  throw StateError('Test ZIP entry $wantedName was not found.');
}
