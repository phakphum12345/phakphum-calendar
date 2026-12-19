import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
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
    // The metadata reader records the package part name but never reads image
    // bytes or invokes OCR during workbook metadata extraction.
    entries['__part__/xl/media/roster-photo.png'] = '';

    final result = reader.readEntries(entries);
    final anchor = result.worksheets['Roster']!.drawingAnchors.single;

    expect(anchor.objectKinds, ['pic']);
    expect(anchor.fromRowIndex, 2);
    expect(anchor.fromColumnIndex, 1);
    expect(anchor.toRowIndex, 8);
    expect(anchor.toColumnIndex, 4);
    expect(anchor.mediaPartNames, ['xl/media/roster-photo.png']);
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
    final bytes = ZipEncoder().encode(archive)!;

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