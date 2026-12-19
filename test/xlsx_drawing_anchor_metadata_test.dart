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
