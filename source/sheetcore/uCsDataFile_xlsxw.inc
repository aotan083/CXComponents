{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：xlsx の共通の道具と、書き出し（設計書 18 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  xlsx（設計書 18章）：共通・書き出し  ===================== }

const
  { 組み込みの表示形式（numFmtId）と、書式コード（日本語の Excel）。設計書 18.4 }
  XlBuiltinCount = 18;
  XlBuiltinIds: array[0..XlBuiltinCount - 1] of Integer = (0, 1, 2, 3, 4, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21);
  XlBuiltinCodes: array[0..XlBuiltinCount - 1] of string = ('General', '0', '0.00', '#,##0', '#,##0.00', '0%', '0.00%', '0.00E+00',
    '# ?/?', '# ??/??', 'yyyy/m/d', 'd-mmm-yy', 'd-mmm', 'mmm-yy', 'h:mm AM/PM', 'h:mm:ss AM/PM', 'h:mm', 'h:mm:ss');

{ 段階 F9：シートの保護（sheetProtection）。xlsx の属性は「止める」が 1：選ぶことは既定で許す（0）、ほかは既定で止める（1） }
function XlProtectXml(ASheet: TCsSheetData): string;
var
  Po: TCsProtectOption;
begin
  Result := '<sheetProtection';
  if ASheet.ProtectHash <> '' then Result := Result + ' password="' + ASheet.ProtectHash + '"';
  Result := Result + ' sheet="1" objects="1" scenarios="1"';
  for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
    if Po in [poSelectLocked, poSelectUnlocked] then
    begin
      if not (Po in ASheet.ProtectAllow) then Result := Result + ' ' + CsProtectNames[Po] + '="1"';
    end
    else if Po in ASheet.ProtectAllow then Result := Result + ' ' + CsProtectNames[Po] + '="0"';
  Result := Result + '/>';
end;

function XlBuiltinCode(AId: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to XlBuiltinCount - 1 do
    if XlBuiltinIds[I] = AId then begin Result := XlBuiltinCodes[I]; Exit; end;
  case AId of
    22: Result := 'yyyy/m/d h:mm';
    37: Result := '#,##0 ;(#,##0)';
    38: Result := '#,##0 ;[Red](#,##0)';
    39: Result := '#,##0.00;(#,##0.00)';
    40: Result := '#,##0.00;[Red](#,##0.00)';
    45: Result := 'mm:ss';
    46: Result := '[h]:mm:ss';
    47: Result := 'mm:ss.0';
    48: Result := '##0.0E+0';
    49: Result := '@';
    5: Result := '"¥"#,##0;\-"¥"#,##0';
    6: Result := '"¥"#,##0;[Red]\-"¥"#,##0';
    7: Result := '"¥"#,##0.00;\-"¥"#,##0.00';
    8: Result := '"¥"#,##0.00;[Red]\-"¥"#,##0.00';
    { 日本語の Excel の、組み込みの日付・時刻・和暦（ロケールで変わる） }
    27, 36, 50, 57: Result := '[$-411]ge.m.d';
    28, 29, 51, 54, 58: Result := '[$-411]ggge"年"m"月"d"日"';
    30: Result := 'm/d/yy';
    31: Result := 'yyyy"年"m"月"d"日"';
    32: Result := 'h"時"mm"分"';
    33: Result := 'h"時"mm"分"ss"秒"';
    34, 52, 55: Result := 'yyyy"年"m"月"';
    35, 53, 56: Result := 'm"月"d"日"';
    23..26: Result := 'yyyy/m/d';
    41..44: Result := '#,##0';
  end;
end;

function XlBuiltinId(const ACode: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to XlBuiltinCount - 1 do
    if XlBuiltinCodes[I] = ACode then begin Result := XlBuiltinIds[I]; Exit; end;
  if ACode = 'yyyy/m/d h:mm' then Result := 22
  else if ACode = 'mm:ss' then Result := 45
  else if ACode = '[h]:mm:ss' then Result := 46
  else if ACode = '@' then Result := 49;
end;

const
  XlLineNames: array[TCsLineStyle] of string = ('none', 'thin', 'medium', 'thick', 'dashed', 'dotted', 'double', 'hair',
    'mediumDashed', 'dashDot', 'mediumDashDot', 'dashDotDot', 'mediumDashDotDot', 'slantDashDot');
  XlHAlignNames: array[TCsHAlign] of string = ('general', 'left', 'center', 'right', 'fill', 'justify', 'centerContinuous', 'distributed');
  XlVAlignNames: array[TCsVAlign] of string = ('top', 'center', 'bottom', 'justify', 'distributed');
  XlPatternNames: array[TCsFillPattern] of string = ('solid', 'mediumGray', 'darkGray', 'lightGray', 'darkHorizontal', 'darkVertical',
    'darkDown', 'darkUp', 'darkGrid', 'darkTrellis', 'lightHorizontal', 'lightVertical', 'lightDown', 'lightUp', 'lightGrid',
    'lightTrellis', 'gray125', 'gray0625');

{ XML の文字にする。制御文字は _xHHHH_ にする }
function XlEsc(const S: string; AAttr: Boolean = False): string;
var
  I: Integer;
  B: Byte;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    B := Ord(S[I]);
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': if AAttr then Result := Result + '&quot;' else Result := Result + '"';
    else
      if (B < 32) and not (B in [9, 10, 13]) then Result := Result + '_x' + IntToHex(B, 4) + '_'
      else if (B = 10) and AAttr then Result := Result + '&#10;'
      else if (B = 9) and AAttr then Result := Result + '&#9;'
      else Result := Result + S[I];
    end;
  end;
end;

{ ---- 拡張 S1（設計書 TCsheet_Extension_Design.md 3.4）：xlsx の図の中の物の、読み手・書き手の登録と補助 ---- }

type
  TXlObjHandler = record
    Kind: string;
    Reader: TCsXlsxObjReader;
    Writer: TCsXlsxObjWriter;
  end;

var
  GXlObjHandlers: array of TXlObjHandler;

procedure CsRegisterXlsxObj(const AKind: string; AReader: TCsXlsxObjReader; AWriter: TCsXlsxObjWriter);
var
  I: Integer;
begin
  for I := 0 to High(GXlObjHandlers) do
    if SameText(GXlObjHandlers[I].Kind, AKind) then
    begin
      GXlObjHandlers[I].Reader := AReader;
      GXlObjHandlers[I].Writer := AWriter;
      Exit;
    end;
  I := Length(GXlObjHandlers);
  SetLength(GXlObjHandlers, I + 1);
  GXlObjHandlers[I].Kind := AKind;
  GXlObjHandlers[I].Reader := AReader;
  GXlObjHandlers[I].Writer := AWriter;
end;

function XlObjWriterOf(const AKind: string): TCsXlsxObjWriter;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(GXlObjHandlers) do
    if SameText(GXlObjHandlers[I].Kind, AKind) then Exit(GXlObjHandlers[I].Writer);
end;

function CsXmlLocal(ANode: TDOMNode): string;
var
  P: Integer;
begin
  Result := '';
  if ANode = nil then Exit;
  Result := UTF16ToUTF8(ANode.NodeName);
  P := Pos(':', Result);
  if P > 0 then Delete(Result, 1, P);
end;

function CsXmlChild(AParent: TDOMNode; const ALocalName: string): TDOMElement;
var
  N: TDOMNode;
begin
  Result := nil;
  if AParent = nil then Exit;
  N := AParent.FirstChild;
  while N <> nil do
  begin
    if (N.NodeType = ELEMENT_NODE) and (CsXmlLocal(N) = ALocalName) then Exit(TDOMElement(N));
    N := N.NextSibling;
  end;
end;

function CsXmlAttr(AElem: TDOMNode; const AName: string; const ADef: string): string;
begin
  Result := ADef;
  if (AElem <> nil) and (AElem is TDOMElement) and TDOMElement(AElem).hasAttribute(UTF8ToUTF16(AName)) then
    Result := UTF16ToUTF8(TDOMElement(AElem).GetAttribute(UTF8ToUTF16(AName)));
end;

function CsXmlEsc(const S: string): string;
begin
  Result := XlEsc(S, True);
end;

function CsXlsxAnchorBegin(AObj: TCsObj): string;
begin
  Result := '<xdr:oneCellAnchor><xdr:from><xdr:col>' + IntToStr(AObj.Col) + '</xdr:col><xdr:colOff>' +
    IntToStr(Int64(AObj.DX) * 9525) + '</xdr:colOff><xdr:row>' + IntToStr(AObj.Row) + '</xdr:row><xdr:rowOff>' +
    IntToStr(Int64(AObj.DY) * 9525) + '</xdr:rowOff></xdr:from><xdr:ext cx="' + IntToStr(Int64(AObj.Width) * 9525) +
    '" cy="' + IntToStr(Int64(AObj.Height) * 9525) + '"/>';
end;

function CsXlsxAnchorEnd: string;
begin
  Result := '<xdr:clientData/></xdr:oneCellAnchor>';
end;

procedure CsXlsxAnchorToJson(AAnchor: TDOMNode; AObj: TJSONObject);
var
  Fr, X, Body: TDOMNode;
  Col, Row, DX, DY, W, H: Int64;
  Ln: string;

  function Num(AParent: TDOMNode; const AName: string): Int64;
  var
    E: TDOMElement;
  begin
    E := CsXmlChild(AParent, AName);
    if E = nil then Exit(0);
    Result := StrToInt64Def(Trim(UTF16ToUTF8(E.TextContent)), 0);
  end;

  function Emu(const S: string): Int64;
  begin
    Result := Round(StrToInt64Def(S, 0) / 9525);
  end;

  { 物の中の xfrm（xdr:spPr/a:xfrm・xdr:xfrm（graphicFrame）・xdr:grpSpPr/a:xfrm）の ext }
  function XfrmExt: TDOMNode;
  var
    N, P: TDOMNode;
  begin
    Result := nil;
    N := AAnchor.FirstChild;
    while N <> nil do
    begin
      if N.NodeType = ELEMENT_NODE then
      begin
        P := CsXmlChild(CsXmlChild(N, 'spPr'), 'xfrm');
        if P = nil then P := CsXmlChild(N, 'xfrm');
        if P = nil then P := CsXmlChild(CsXmlChild(N, 'grpSpPr'), 'xfrm');
        if P <> nil then Exit(CsXmlChild(P, 'ext'));
      end;
      N := N.NextSibling;
    end;
  end;

begin
  Col := 0; Row := 0; DX := 0; DY := 0; W := 0; H := 0;
  Ln := CsXmlLocal(AAnchor);
  Fr := CsXmlChild(AAnchor, 'from');
  if Fr <> nil then
  begin
    Col := EnsureRange(Num(Fr, 'col'), 0, CsMaxCols - 1);
    Row := EnsureRange(Num(Fr, 'row'), 0, CsMaxRows - 1);
    DX := Max(0, Round(Num(Fr, 'colOff') / 9525));
    DY := Max(0, Round(Num(Fr, 'rowOff') / 9525));
  end
  else if CsXmlChild(AAnchor, 'pos') <> nil then
  begin
    DX := Max(0, Emu(CsXmlAttr(CsXmlChild(AAnchor, 'pos'), 'x')));
    DY := Max(0, Emu(CsXmlAttr(CsXmlChild(AAnchor, 'pos'), 'y')));
  end;
  X := XfrmExt;
  if X <> nil then begin W := Emu(CsXmlAttr(X, 'cx')); H := Emu(CsXmlAttr(X, 'cy')); end;
  if ((W <= 0) or (H <= 0)) and (CsXmlChild(AAnchor, 'ext') <> nil) then
  begin
    W := Emu(CsXmlAttr(CsXmlChild(AAnchor, 'ext'), 'cx'));
    H := Emu(CsXmlAttr(CsXmlChild(AAnchor, 'ext'), 'cy'));
  end;
  AObj.Add('col', Col); AObj.Add('row', Row); AObj.Add('dx', DX); AObj.Add('dy', DY);
  if (W > 0) and (H > 0) then
  begin
    AObj.Add('w', W);
    AObj.Add('h', H);
  end
  else if (Ln = 'twoCellAnchor') and (CsXmlChild(AAnchor, 'to') <> nil) then
  begin
    { 終わりのセル：シートを読んだあとで、列幅・行高から大きさを求める（XlResolveObjSize） }
    Body := CsXmlChild(AAnchor, 'to');
    AObj.Add('_to', TJSONArray.Create([Num(Body, 'col'), Round(Num(Body, 'colOff') / 9525), Num(Body, 'row'),
      Round(Num(Body, 'rowOff') / 9525)]));
  end;
end;

{ 書くときの入り口の中身：シートごとに、図の rels の行を集め、部品はブック全体で集める }
type
  TXlPartWriterImpl = class(TCsXlsxPartWriter)
  public
    Parts: TStringList;                 // 部品の名前（Objects に TMemoryStream）
    CTypes: TStringList;                // 部品の名前 = 種類（[Content_Types] の Override）
    Rels: string;                       // 今のシートの図の rels の行
    Counters: TStringList;              // 種類 = 次の番号
    NRel, NShape: Integer;
    NameIds: TStringList;               // 今のシートの、物の名前 = 図の中の番号（つなぎの先を書くために、先に求める）
    CurSheet: string;
    constructor Create;
    destructor Destroy; override;
    procedure BeginSheet(const AName: string; AFirstShape: Integer);
    function AddPart(const APart, AContentType, ARelType: string; const AData: RawByteString): string; override;
    procedure AddLoosePart(const APart, AContentType: string; const AData: RawByteString); override;
    function NextNo(const AKind: string): Integer; override;
    function ShapeId: Integer; override;
    function ShapeIdOfName(const AName: string): Integer; override;
    function SheetName: string; override;
  end;

constructor TXlPartWriterImpl.Create;
begin
  inherited Create;
  Parts := TStringList.Create;
  Parts.OwnsObjects := True;
  CTypes := TStringList.Create;
  Counters := TStringList.Create;
  NameIds := TStringList.Create;
end;

destructor TXlPartWriterImpl.Destroy;
begin
  Parts.Free;
  CTypes.Free;
  Counters.Free;
  NameIds.Free;
  inherited Destroy;
end;

procedure TXlPartWriterImpl.BeginSheet(const AName: string; AFirstShape: Integer);
begin
  CurSheet := AName;
  Rels := '';
  NRel := 0;
  NShape := AFirstShape;
end;

procedure TXlPartWriterImpl.AddLoosePart(const APart, AContentType: string; const AData: RawByteString);
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  if Length(AData) > 0 then M.WriteBuffer(AData[1], Length(AData));
  Parts.AddObject(APart, M);
  if AContentType <> '' then CTypes.Add(APart + '=' + AContentType);
end;

function TXlPartWriterImpl.AddPart(const APart, AContentType, ARelType: string; const AData: RawByteString): string;
var
  Tg: string;
begin
  AddLoosePart(APart, AContentType, AData);
  Inc(NRel);
  Result := 'rIdO' + IntToStr(NRel);
  { 図（xl/drawings/）から見た相対の場所 }
  Tg := APart;
  if Copy(Tg, 1, 3) = 'xl/' then Tg := '../' + Copy(Tg, 4, MaxInt);
  Rels := Rels + '<Relationship Id="' + Result + '" Type="' + XlEsc(ARelType, True) + '" Target="' + XlEsc(Tg, True) + '"/>';
end;

function TXlPartWriterImpl.NextNo(const AKind: string): Integer;
var
  I: Integer;
begin
  I := Counters.IndexOfName(AKind);
  if I < 0 then
  begin
    Counters.Add(AKind + '=2');
    Exit(1);
  end;
  Result := StrToIntDef(Counters.ValueFromIndex[I], 1);
  Counters.ValueFromIndex[I] := IntToStr(Result + 1);
end;

function TXlPartWriterImpl.ShapeId: Integer;
begin
  Result := NShape;
  Inc(NShape);
end;

function TXlPartWriterImpl.ShapeIdOfName(const AName: string): Integer;
begin
  Result := 0;
  if (AName = '') or (NameIds = nil) then Exit;
  Result := StrToIntDef(NameIds.Values[AName], 0);
end;

function TXlPartWriterImpl.SheetName: string;
begin
  Result := CurSheet;
end;

{ ---- 拡張 S1（3.3）：印刷の設定を xlsx に書く ---- }

function XlNumIn(ACm: Double): string;
begin
  Result := FormatFloat('0.####', ACm / 2.54, CsFS);
end;

{ sheetPr（worksheet のいちばん初め）：ページに合わせるとき }
function XlSheetPrXml(ASheet: TCsSheetData): string;
begin
  Result := '';
  if (ASheet.PageSetup.FitWide > 0) or (ASheet.PageSetup.FitTall > 0) then
    Result := '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>';
end;

{ printOptions・pageMargins・pageSetup・headerFooter・rowBreaks・colBreaks（hyperlinks のあと、drawing の前） }
function XlPageXml(ASheet: TCsSheetData): string;
const
  PaperNo: array[TCsPaperSize] of Integer = (9, 8, 11, 12, 13, 1, 5);
var
  P, D: TCsPageSetup;
  S, H, F: string;
  I: Integer;

  function HF(const AL, AC, AR: string): string;
  begin
    Result := '';
    if AL <> '' then Result := Result + '&L' + AL;
    if AC <> '' then Result := Result + '&C' + AC;
    if AR <> '' then Result := Result + '&R' + AR;
  end;

begin
  P := ASheet.PageSetup;
  D := CsDefaultPageSetup;
  Result := '';
  if P.PrintGrid or P.PrintHeadings or P.CenterH or P.CenterV then
  begin
    Result := '<printOptions';
    if P.CenterH then Result := Result + ' horizontalCentered="1"';
    if P.CenterV then Result := Result + ' verticalCentered="1"';
    if P.PrintHeadings then Result := Result + ' headings="1"';
    if P.PrintGrid then Result := Result + ' gridLines="1"';
    Result := Result + '/>';
  end;
  Result := Result + '<pageMargins left="' + XlNumIn(P.MarginLeft) + '" right="' + XlNumIn(P.MarginRight) + '" top="' +
    XlNumIn(P.MarginTop) + '" bottom="' + XlNumIn(P.MarginBottom) + '" header="' + XlNumIn(P.MarginHeader) + '" footer="' +
    XlNumIn(P.MarginFooter) + '"/>';
  if (P.Paper <> D.Paper) or P.Landscape or (P.Scale <> 100) or (P.FitWide > 0) or (P.FitTall > 0) or P.OverThenDown then
  begin
    S := '<pageSetup paperSize="' + IntToStr(PaperNo[P.Paper]) + '"';
    if P.Scale <> 100 then S := S + ' scale="' + IntToStr(P.Scale) + '"';
    if (P.FitWide > 0) or (P.FitTall > 0) then
      S := S + ' fitToWidth="' + IntToStr(P.FitWide) + '" fitToHeight="' + IntToStr(P.FitTall) + '"';
    if P.OverThenDown then S := S + ' pageOrder="overThenDown"';
    if P.Landscape then S := S + ' orientation="landscape"' else S := S + ' orientation="portrait"';
    Result := Result + S + '/>';
  end;
  H := HF(P.HeaderLeft, P.HeaderCenter, P.HeaderRight);
  F := HF(P.FooterLeft, P.FooterCenter, P.FooterRight);
  if (H <> '') or (F <> '') then
  begin
    Result := Result + '<headerFooter>';
    if H <> '' then Result := Result + '<oddHeader>' + XlEsc(H) + '</oddHeader>';
    if F <> '' then Result := Result + '<oddFooter>' + XlEsc(F) + '</oddFooter>';
    Result := Result + '</headerFooter>';
  end;
  if Length(P.RowBreaks) > 0 then
  begin
    Result := Result + '<rowBreaks count="' + IntToStr(Length(P.RowBreaks)) + '" manualBreakCount="' + IntToStr(Length(P.RowBreaks)) + '">';
    for I := 0 to High(P.RowBreaks) do Result := Result + '<brk id="' + IntToStr(P.RowBreaks[I]) + '" max="16383" man="1"/>';
    Result := Result + '</rowBreaks>';
  end;
  if Length(P.ColBreaks) > 0 then
  begin
    Result := Result + '<colBreaks count="' + IntToStr(Length(P.ColBreaks)) + '" manualBreakCount="' + IntToStr(Length(P.ColBreaks)) + '">';
    for I := 0 to High(P.ColBreaks) do Result := Result + '<brk id="' + IntToStr(P.ColBreaks[I]) + '" max="1048575" man="1"/>';
    Result := Result + '</colBreaks>';
  end;
end;

function XlRgb(AColor: TCsColor): string;
var
  C: TCsColor;
begin
  C := CsColorToRGB(AColor);
  Result := 'FF' + IntToHex(C and $FF, 2) + IntToHex((C shr 8) and $FF, 2) + IntToHex((C shr 16) and $FF, 2);
end;

function XlCellRef(ACol, ARow: Integer): string;
var
  N: Integer;
begin
  Result := '';
  N := ACol + 1;
  while N > 0 do
  begin
    Result := Chr(Ord('A') + (N - 1) mod 26) + Result;
    N := (N - 1) div 26;
  end;
  Result := Result + IntToStr(ARow + 1);
end;

function XlColIndex(const AName: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(AName) do
    if AName[I] in ['A'..'Z', 'a'..'z'] then Result := Result * 26 + (Ord(UpCase(AName[I])) - Ord('A') + 1)
    else Break;
  Dec(Result);
end;

function XlSplitRef(const ARef: string; out ACol, ARow: Integer): Boolean;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(ARef)) and (ARef[I] in ['A'..'Z', 'a'..'z']) do Inc(I);
  Result := (I > 1) and (I <= Length(ARef)) and TryStrToInt(Copy(ARef, I, MaxInt), ARow);
  if Result then
  begin
    ACol := XlColIndex(Copy(ARef, 1, I - 1));
    Dec(ARow);
    Result := (ACol >= 0) and (ARow >= 0);
  end;
end;

{ 数の文字（10 進で、ビット単位で戻る。xlsx の <v> に書ける形） }
function XlNum(AValue: Double): string;
begin
  Result := CsFloatText(AValue);
end;

{ ---- 読み込みで捨てた・近似した項目の一覧（設計書 18.9） ---- }

constructor TCsXlsxReport.Create;
begin
  inherited Create;
  FItems := TStringList.Create;
end;

destructor TCsXlsxReport.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TCsXlsxReport.Add(const ASheet, AItem: string; ACount: Integer);
var
  K: string;
  I: Integer;
begin
  K := ASheet + #9 + AItem;
  I := FItems.IndexOf(K);
  if I >= 0 then FItems.Objects[I] := TObject(PtrInt(FItems.Objects[I]) + ACount)
  else FItems.AddObject(K, TObject(PtrInt(ACount)));
end;

function TCsXlsxReport.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TCsXlsxReport.GetSheetName(AIndex: Integer): string;
begin
  Result := Copy(FItems[AIndex], 1, Pos(#9, FItems[AIndex]) - 1);
end;

function TCsXlsxReport.GetItemName(AIndex: Integer): string;
begin
  Result := Copy(FItems[AIndex], Pos(#9, FItems[AIndex]) + 1, MaxInt);
end;

function TCsXlsxReport.GetItemCount(AIndex: Integer): Integer;
begin
  Result := PtrInt(FItems.Objects[AIndex]);
end;

function TCsXlsxReport.Text: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Count - 1 do
  begin
    if SheetName[I] <> '' then Result := Result + SheetName[I] + rsMsg4;
    Result := Result + ItemName[I] + rsMsg5 + IntToStr(ItemCount[I]) + rsMsg6 + LineEnding;
  end;
end;

{ ---- 書き出しの、書式の表 ---- }

type
  TXlWriter = class
  public
    Fonts, Fills, Borders, NumFmts, Xfs: TStringList;     // 内容の文字 → 番号（重ならない）
    XfStyle: array of TCsStyle;
    DefName: string;
    DefSize: Integer;
    SSMap: TStringList;                                    // 共有文字列（重ならない）
    SSCount: Integer;
    NeedMeta: Boolean;                                     // 動的配列の印（cm）を使った：xl/metadata.xml が要る
    Dxfs: TStringList;                                     // 段階 F5：条件付き書式の書式（<dxf> の文字 → 番号）
    constructor Create(const ADefName: string; ADefSize: Integer);
    destructor Destroy; override;
    function FontId(const S: TCsStyle): Integer;
    function FillId(const S: TCsStyle): Integer;
    function BorderId(const S: TCsStyle): Integer;
    function NumFmtId(const S: TCsStyle): Integer;
    function XfId(const S: TCsStyle): Integer;
    function SharedString(const S: string): Integer;
    function SharedRichString(const S: string; const ARuns: TCsRichRuns; const ACell: TCsStyle): Integer;
    function StylesXml: string;
    function DxfId(const P: TCsStylePatch): Integer;
  end;

constructor TXlWriter.Create(const ADefName: string; ADefSize: Integer);
begin
  inherited Create;
  Fonts := TStringList.Create; Fills := TStringList.Create; Borders := TStringList.Create;
  NumFmts := TStringList.Create; Xfs := TStringList.Create; SSMap := TStringList.Create;
  Dxfs := TStringList.Create;
  Dxfs.CaseSensitive := True;
  Fonts.CaseSensitive := True; Fills.CaseSensitive := True; Borders.CaseSensitive := True;
  NumFmts.CaseSensitive := True; Xfs.CaseSensitive := True; SSMap.CaseSensitive := True;
  Fonts.Sorted := False;
  DefName := ADefName;
  DefSize := ADefSize;
  { 0 番：標準の書式。塗りつぶしは、0 番＝なし・1 番＝gray125（Excel の決まり） }
  Fills.Add('<fill><patternFill patternType="none"/></fill>');
  Fills.Add('<fill><patternFill patternType="gray125"/></fill>');
  FontId(CsDefaultStyle);
  BorderId(CsDefaultStyle);
  XfId(CsDefaultStyle);
end;

destructor TXlWriter.Destroy;
begin
  Fonts.Free; Fills.Free; Borders.Free; NumFmts.Free; Xfs.Free; SSMap.Free; Dxfs.Free;
  inherited Destroy;
end;

function XlIdx(AList: TStringList; const AValue: string): Integer;
begin
  Result := AList.IndexOf(AValue);
  if Result < 0 then Result := AList.Add(AValue);
end;

function TXlWriter.FontId(const S: TCsStyle): Integer;
var
  X, Nm: string;
  Sz: Double;
begin
  Nm := S.FontName;
  if Nm = '' then Nm := DefName;
  Sz := S.FontSize;
  if Sz <= 0 then Sz := DefSize;
  X := '<font>';
  if S.Bold then X := X + '<b/>';
  if S.Italic then X := X + '<i/>';
  if S.Strike then X := X + '<strike/>';
  case S.Underline of
    ulSingle: X := X + '<u/>';
    ulDouble: X := X + '<u val="double"/>';
    ulSingleAccounting: X := X + '<u val="singleAccounting"/>';
    ulDoubleAccounting: X := X + '<u val="doubleAccounting"/>';
  end;
  case S.FontScript of
    fvSuperscript: X := X + '<vertAlign val="superscript"/>';
    fvSubscript: X := X + '<vertAlign val="subscript"/>';
  end;
  X := X + '<sz val="' + XlNum(Sz) + '"/>';
  if S.FontColor <> CsClDefault then X := X + '<color rgb="' + XlRgb(S.FontColor) + '"/>';
  X := X + '<name val="' + XlEsc(Nm, True) + '"/></font>';
  Result := XlIdx(Fonts, X);
end;

function TXlWriter.FillId(const S: TCsStyle): Integer;
var
  X: string;
begin
  if S.FillColor = CsClNone then begin Result := 0; Exit; end;
  X := '<fill><patternFill patternType="' + XlPatternNames[S.FillPattern] + '"><fgColor rgb="' + XlRgb(S.FillColor) + '"/>';
  if S.FillBack <> CsClNone then X := X + '<bgColor rgb="' + XlRgb(S.FillBack) + '"/>' else X := X + '<bgColor indexed="64"/>';
  X := X + '</patternFill></fill>';
  Result := XlIdx(Fills, X);
end;

function TXlWriter.BorderId(const S: TCsStyle): Integer;
var
  X: string;
  I: Integer;

  function Side(const ATag: string; const B: TCsBorder): string;
  begin
    if B.Style = lsNone then Result := '<' + ATag + '/>'
    else Result := '<' + ATag + ' style="' + XlLineNames[B.Style] + '"><color rgb="' + XlRgb(B.Color) + '"/></' + ATag + '>';
  end;

begin
  X := '<border';
  if (S.Diagonal.Style <> lsNone) and S.DiagUp then X := X + ' diagonalUp="1"';
  if (S.Diagonal.Style <> lsNone) and S.DiagDown then X := X + ' diagonalDown="1"';
  X := X + '>' + Side('left', S.Borders[0]) + Side('right', S.Borders[2]) + Side('top', S.Borders[1]) + Side('bottom', S.Borders[3]);
  if (S.Diagonal.Style <> lsNone) and (S.DiagUp or S.DiagDown) then X := X + Side('diagonal', S.Diagonal) else X := X + '<diagonal/>';
  X := X + '</border>';
  I := XlIdx(Borders, X);
  Result := I;
end;

function TXlWriter.NumFmtId(const S: TCsStyle): Integer;
var
  I: Integer;
begin
  if (S.NumFormat = '') or SameText(S.NumFormat, 'General') then begin Result := 0; Exit; end;
  I := XlBuiltinId(S.NumFormat);
  if I >= 0 then begin Result := I; Exit; end;
  Result := 164 + XlIdx(NumFmts, S.NumFormat);
end;

function TXlWriter.XfId(const S: TCsStyle): Integer;
var
  X, A: string;
  Al: string;
begin
  Al := '';
  if S.HAlign <> haGeneral then Al := Al + ' horizontal="' + XlHAlignNames[S.HAlign] + '"';
  if S.VAlign <> vaBottom then Al := Al + ' vertical="' + XlVAlignNames[S.VAlign] + '"';
  if S.Wrap then Al := Al + ' wrapText="1"';
  if S.Indent > 0 then Al := Al + ' indent="' + IntToStr(S.Indent) + '"';
  if S.ShrinkToFit then Al := Al + ' shrinkToFit="1"';
  if S.Rotation <> 0 then Al := Al + ' textRotation="' + IntToStr(S.Rotation) + '"';
  if S.ReadingOrder <> 0 then Al := Al + ' readingOrder="' + IntToStr(S.ReadingOrder) + '"';
  X := '<xf numFmtId="' + IntToStr(NumFmtId(S)) + '" fontId="' + IntToStr(FontId(S)) + '" fillId="' + IntToStr(FillId(S)) +
    '" borderId="' + IntToStr(BorderId(S)) + '" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"';
  A := '';
  if Al <> '' then X := X + ' applyAlignment="1"';
  if S.Unlocked or S.FormulaHidden then X := X + ' applyProtection="1"';
  X := X + '>';
  if Al <> '' then X := X + '<alignment' + Al + '/>';
  if S.Unlocked or S.FormulaHidden then
  begin
    X := X + '<protection';
    if S.Unlocked then X := X + ' locked="0"';
    if S.FormulaHidden then X := X + ' hidden="1"';
    X := X + '/>';
  end;
  X := X + '</xf>';
  Result := Xfs.IndexOf(X);
  if Result < 0 then
  begin
    Result := Xfs.Add(X);
    SetLength(XfStyle, Xfs.Count);
    XfStyle[Result] := S;
  end;
end;

function TXlWriter.SharedString(const S: string): Integer;
begin
  Inc(SSCount);
  Result := SSMap.IndexOf(S);
  if Result < 0 then Result := SSMap.Add(S);
end;

{ 段階 F9：リッチテキストの共有文字列。SSMap には、#0 と <si> の中身を入れる（ふつうの文字は #0 を持たない） }
function TXlWriter.SharedRichString(const S: string; const ARuns: TCsRichRuns; const ACell: TCsStyle): Integer;
var
  I: Integer;
  X, Nm: string;
  St: TCsStyle;
  Sz: Double;
begin
  X := #0;
  for I := 0 to High(ARuns) do
  begin
    St := CsRichRunStyle(ACell, ARuns[I]);
    Nm := St.FontName;
    if Nm = '' then Nm := DefName;
    Sz := St.FontSize;
    if Sz <= 0 then Sz := DefSize;
    X := X + '<r><rPr>';
    if St.Bold then X := X + '<b/>';
    if St.Italic then X := X + '<i/>';
    if St.Strike then X := X + '<strike/>';
    case St.Underline of
      ulSingle: X := X + '<u/>';
      ulDouble: X := X + '<u val="double"/>';
      ulSingleAccounting: X := X + '<u val="singleAccounting"/>';
      ulDoubleAccounting: X := X + '<u val="doubleAccounting"/>';
    end;
    case St.FontScript of
      fvSuperscript: X := X + '<vertAlign val="superscript"/>';
      fvSubscript: X := X + '<vertAlign val="subscript"/>';
    end;
    X := X + '<sz val="' + XlNum(Sz) + '"/>';
    if St.FontColor <> CsClDefault then X := X + '<color rgb="' + XlRgb(St.FontColor) + '"/>';
    X := X + '<rFont val="' + XlEsc(Nm, True) + '"/></rPr><t xml:space="preserve">' +
      XlEsc(CsRichSlice(S, ARuns[I].Start, ARuns[I].Len)) + '</t></r>';
  end;
  Result := SharedString(X);
end;

function TXlWriter.StylesXml: string;
var
  I: Integer;
begin
  Result := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">';
  if NumFmts.Count > 0 then
  begin
    Result := Result + '<numFmts count="' + IntToStr(NumFmts.Count) + '">';
    for I := 0 to NumFmts.Count - 1 do
      Result := Result + '<numFmt numFmtId="' + IntToStr(164 + I) + '" formatCode="' + XlEsc(NumFmts[I], True) + '"/>';
    Result := Result + '</numFmts>';
  end;
  Result := Result + '<fonts count="' + IntToStr(Fonts.Count) + '">';
  for I := 0 to Fonts.Count - 1 do Result := Result + Fonts[I];
  Result := Result + '</fonts><fills count="' + IntToStr(Fills.Count) + '">';
  for I := 0 to Fills.Count - 1 do Result := Result + Fills[I];
  Result := Result + '</fills><borders count="' + IntToStr(Borders.Count) + '">';
  for I := 0 to Borders.Count - 1 do Result := Result + Borders[I];
  Result := Result + '</borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
    '<cellXfs count="' + IntToStr(Xfs.Count) + '">';
  for I := 0 to Xfs.Count - 1 do Result := Result + Xfs[I];
  Result := Result + '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>';
  if Dxfs.Count > 0 then
  begin
    Result := Result + '<dxfs count="' + IntToStr(Dxfs.Count) + '">';
    for I := 0 to Dxfs.Count - 1 do Result := Result + Dxfs[I];
    Result := Result + '</dxfs>';
  end;
  Result := Result + '</styleSheet>';
end;

{ 段階 F5：条件付き書式の書式（文字の色・太字・斜体・下線・取り消し線・塗りつぶし）の番号 }
function TXlWriter.DxfId(const P: TCsStylePatch): Integer;
const
  UNames: array[TCsUnderline] of string = ('<u val="none"/>', '<u/>', '<u val="double"/>', '<u val="singleAccounting"/>',
    '<u val="doubleAccounting"/>');
var
  S: string;
  F: TCsStyleFields;
begin
  F := P.Fields;
  S := '<dxf>';
  if F * [spFontColor, spBold, spItalic, spUnderline, spStrike] <> [] then
  begin
    S := S + '<font>';
    if spBold in F then if P.Style.Bold then S := S + '<b/>' else S := S + '<b val="0"/>';
    if spItalic in F then if P.Style.Italic then S := S + '<i/>' else S := S + '<i val="0"/>';
    if spStrike in F then if P.Style.Strike then S := S + '<strike/>' else S := S + '<strike val="0"/>';
    if spUnderline in F then S := S + UNames[P.Style.Underline];
    if (spFontColor in F) and (P.Style.FontColor <> CsClDefault) then S := S + '<color rgb="' + XlRgb(P.Style.FontColor) + '"/>';
    S := S + '</font>';
  end;
  if spFill in F then
    if P.Style.FillColor = CsClNone then S := S + '<fill><patternFill patternType="none"/></fill>'
    else S := S + '<fill><patternFill><bgColor rgb="' + XlRgb(P.Style.FillColor) + '"/></patternFill></fill>';
  S := S + '</dxf>';
  Result := XlIdx(Dxfs, S);
end;

{ 段階 F5：条件付き書式（mergeCells の後、hyperlinks の前）。優先は、並びの順 + 1 }

{ データバー・アイコンセットの <cfvo>（gte="0" は「より大きい」） }
function XlCfvos(const R: TCsCondRule; N: Integer): string;
var
  J: Integer;
begin
  Result := '';
  for J := 0 to Min(N, 5) - 1 do
  begin
    Result := Result + '<cfvo type="' + CsScaleKindNames[R.Scale[J].Kind] + '"';
    if R.Scale[J].Kind in [skNum, skPercent, skPercentile] then Result := Result + ' val="' + FloatToStr(R.Scale[J].Value, CsFS) + '"';
    if R.Scale[J].Gt then Result := Result + ' gte="0"';
    Result := Result + '/>';
  end;
end;

function XlCondXml(ASheet: TCsSheetData; AW: TXlWriter): string;
const
  TextTypes: array[coContains..coEndsWith] of string = ('containsText', 'notContainsText', 'beginsWith', 'endsWith');
var
  I, J: Integer;
  R: TCsCondRule;
  T, A, Tx, Ex: string;

  function Fm(const F: string): string;
  begin
    Result := '<formula>' + XlEsc(F) + '</formula>';
  end;

begin
  Result := '';
  for I := 0 to ASheet.CondCount - 1 do
  begin
    R := ASheet.CondRules[I];
    A := CsfColName(R.Range.Col1) + IntToStr(R.Range.Row1 + 1);
    T := CsCondKindNames[R.Kind];
    if R.Kind = cfText then
    begin
      if R.Op in [coContains..coEndsWith] then T := TextTypes[R.Op] else T := TextTypes[coContains];
    end;
    Result := Result + '<conditionalFormatting sqref="' + CsRangeText(R.Range) + '"><cfRule type="' + T + '"';
    if not (R.Kind in [cfColorScale, cfDataBar, cfIconSet]) then Result := Result + ' dxfId="' + IntToStr(AW.DxfId(R.Format)) + '"';
    Result := Result + ' priority="' + IntToStr(I + 1) + '"';
    if R.StopIfTrue then Result := Result + ' stopIfTrue="1"';
    case R.Kind of
      cfCellIs: Result := Result + ' operator="' + CsCondOpNames[R.Op] + '"';
      cfTop10:
        begin
          Result := Result + ' rank="' + IntToStr(R.Rank) + '"';
          if R.Bottom then Result := Result + ' bottom="1"';
          if R.Percent then Result := Result + ' percent="1"';
        end;
      cfAverage:
        begin
          if R.Below then Result := Result + ' aboveAverage="0"';
          if R.EqualAvg then Result := Result + ' equalAverage="1"';
        end;
      cfText:
        if R.Op in [coContains..coEndsWith] then
          Result := Result + ' operator="' + CsCondOpNames[R.Op] + '" text="' + XlEsc(R.Text, True) + '"'
        else
          Result := Result + ' operator="containsText" text="' + XlEsc(R.Text, True) + '"';
    end;
    Result := Result + '>';
    Tx := '"' + StringReplace(R.Text, '"', '""', [rfReplaceAll]) + '"';
    case R.Kind of
      cfCellIs:
        begin
          Result := Result + Fm(R.F1);
          if R.Op in [coBetween, coNotBetween] then Result := Result + Fm(R.F2);
        end;
      cfExpression: Result := Result + Fm(R.F1);
      cfText:
        begin
          case R.Op of
            coNotContains: Ex := 'ISERROR(SEARCH(' + Tx + ',' + A + '))';
            coBeginsWith: Ex := 'LEFT(' + A + ',LEN(' + Tx + '))=' + Tx;
            coEndsWith: Ex := 'RIGHT(' + A + ',LEN(' + Tx + '))=' + Tx;
          else
            Ex := 'NOT(ISERROR(SEARCH(' + Tx + ',' + A + ')))';
          end;
          Result := Result + Fm(Ex);
        end;
      cfBlanks: Result := Result + Fm('LEN(TRIM(' + A + '))=0');
      cfNoBlanks: Result := Result + Fm('LEN(TRIM(' + A + '))>0');
      cfErrors: Result := Result + Fm('ISERROR(' + A + ')');
      cfNoErrors: Result := Result + Fm('NOT(ISERROR(' + A + '))');
      cfColorScale:
        begin
          Result := Result + '<colorScale>';
          for J := 0 to Min(R.ScaleN, 3) - 1 do
          begin
            Result := Result + '<cfvo type="' + CsScaleKindNames[R.Scale[J].Kind] + '"';
            if R.Scale[J].Kind in [skNum, skPercent, skPercentile] then
              Result := Result + ' val="' + FloatToStr(R.Scale[J].Value, CsFS) + '"';
            Result := Result + '/>';
          end;
          for J := 0 to Min(R.ScaleN, 3) - 1 do Result := Result + '<color rgb="' + XlRgb(R.Scale[J].Color) + '"/>';
          Result := Result + '</colorScale>';
        end;
      cfDataBar:
        begin
          Result := Result + '<dataBar';
          if R.BarMinLen <> 10 then Result := Result + ' minLength="' + IntToStr(R.BarMinLen) + '"';
          if R.BarMaxLen <> 90 then Result := Result + ' maxLength="' + IntToStr(R.BarMaxLen) + '"';
          if R.HideValue then Result := Result + ' showValue="0"';
          Result := Result + '>' + XlCfvos(R, 2) + '<color rgb="' + XlRgb(R.BarColor) + '"/></dataBar>';
        end;
      cfIconSet:
        begin
          Result := Result + '<iconSet';
          if R.Icons <> is3TrafficLights1 then Result := Result + ' iconSet="' + CsIconSetNames[R.Icons] + '"';
          if R.HideValue then Result := Result + ' showValue="0"';
          if R.Reverse then Result := Result + ' reverse="1"';
          Result := Result + '>' + XlCfvos(R, CsIconCounts[R.Icons]) + '</iconSet>';
        end;
    end;
    Result := Result + '</cfRule></conditionalFormatting>';
  end;
end;

{ ---- 書き出し：1 枚のシート ---- }

{ ---- 段階 F4：ハイパーリンクを書く ---- }

{ シートの <hyperlinks>（なければ ''）。外へのリンクは r:id（rIdL1 から。XlLinkRels と同じ順）、中へのリンクは location }
function XlLinksXml(ASheet: TCsSheetData): string;
var
  Pp: PCsCellPair;
  Lk, Ref: string;
  NE: Integer;
begin
  Result := '';
  NE := 0;
  for Pp in ASheet.Cells.Pairs do
  begin
    Lk := Pp^.Value.Link;
    if Lk = '' then Continue;
    Ref := XlCellRef(Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols));
    if Lk[1] = '#' then
      Result := Result + '<hyperlink ref="' + Ref + '" location="' + XlEsc(Copy(Lk, 2, MaxInt), True) + '"/>'
    else
    begin
      Inc(NE);
      Result := Result + '<hyperlink ref="' + Ref + '" r:id="rIdL' + IntToStr(NE) + '"/>';
    end;
  end;
  if Result <> '' then Result := '<hyperlinks>' + Result + '</hyperlinks>';
end;

{ シートの関係に足す、外へのリンク（なければ ''） }
function XlLinkRels(ASheet: TCsSheetData): string;
var
  Pp: PCsCellPair;
  Lk: string;
  NE: Integer;
begin
  Result := '';
  NE := 0;
  for Pp in ASheet.Cells.Pairs do
  begin
    Lk := Pp^.Value.Link;
    if (Lk = '') or (Lk[1] = '#') then Continue;
    Inc(NE);
    Result := Result + '<Relationship Id="rIdL' + IntToStr(NE) +
      '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="' + XlEsc(Lk, True) +
      '" TargetMode="External"/>';
  end;
end;

function XlSheetXml(ASheet: TCsSheetData; AW: TXlWriter; AHasDrawing: Boolean): string;
var
  O: TStringBuilder;
  Keys: array of Int64;
  RowsSeen: TCsIntMap;
  RowKeys: specialize TArray<Integer>;
  I, J, N, R, C, LastR, Cnt, K0: Integer;
  K: Int64;
  X: TCsCell;
  St: TCsStyle;
  XfS, V, T, Tag, FAttr, CmAttr: string;
  Rr: TCsRichRuns;
  SpR, SpC: Integer;
  SpF: Boolean;
  ColsList: specialize TArray<Integer>;
  CW: Integer;
  Used: TCsRange;
  CK: specialize TArray<Integer>;

  { 列の、幅・非表示・書式を、1 つの文字にする（同じなら、まとめられる） }
  function ColSig(ACol: Integer): string;
  var
    W, Sid: Integer;
  begin
    if not ASheet.ColW.TryGetValue(ACol, W) then W := ASheet.DefW;
    Result := IntToStr(W) + '|' + IntToStr(Ord(ASheet.HidCols.ContainsKey(ACol))) + '|';
    if ASheet.ColStyle.TryGetValue(ACol, Sid) then Result := Result + IntToStr(AW.XfId(ASheet.Styles[Sid]));
  end;

  procedure ColGroup(AFrom, ATo: Integer);
  var
    W, Sid: Integer;
  begin
    if not ASheet.ColW.TryGetValue(AFrom, W) then W := ASheet.DefW;
    O.Append('<col min="' + IntToStr(AFrom + 1) + '" max="' + IntToStr(ATo + 1) + '" width="' + XlNum(W / 7) + '" customWidth="1"');
    if ASheet.HidCols.ContainsKey(AFrom) then O.Append(' hidden="1"');
    if ASheet.ColStyle.TryGetValue(AFrom, Sid) then O.Append(' style="' + IntToStr(AW.XfId(ASheet.Styles[Sid])) + '"');
    O.Append('/>');
  end;

begin
  O := TStringBuilder.Create;
  RowsSeen := TCsIntMap.Create;
  try
    O.Append('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding);
    O.Append('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');
    O.Append(XlSheetPrXml(ASheet));                 // 拡張 S1（worksheet のいちばん初め）
    Used := ASheet.UsedRange;
    if (Used.Col2 >= 0) and (Used.Row2 >= 0) then O.Append('<dimension ref="A1:' + XlCellRef(Used.Col2, Used.Row2) + '"/>')
    else O.Append('<dimension ref="A1"/>');
    O.Append('<sheetViews><sheetView workbookViewId="0"');
    if not ASheet.ShowGridLines then O.Append(' showGridLines="0"');
    if not ASheet.ShowHeaders then O.Append(' showRowColHeaders="0"');
    O.Append('>');
    if (ASheet.FrozenRows > 0) or (ASheet.FrozenCols > 0) then
    begin
      O.Append('<pane');
      if ASheet.FrozenCols > 0 then O.Append(' xSplit="' + IntToStr(ASheet.FrozenCols) + '"');
      if ASheet.FrozenRows > 0 then O.Append(' ySplit="' + IntToStr(ASheet.FrozenRows) + '"');
      O.Append(' topLeftCell="' + XlCellRef(ASheet.FrozenCols, ASheet.FrozenRows) + '" activePane="');
      if (ASheet.FrozenCols > 0) and (ASheet.FrozenRows > 0) then O.Append('bottomRight')
      else if ASheet.FrozenRows > 0 then O.Append('bottomLeft') else O.Append('topRight');
      O.Append('" state="frozen"/>');
    end;
    O.Append('</sheetView></sheetViews>');
    O.Append('<sheetFormatPr defaultColWidth="' + XlNum(ASheet.DefW / 7) + '" defaultRowHeight="' + XlNum(ASheet.DefH * 72 / 96) +
      '" customHeight="1"/>');
    { 列 }
    CK := CsSortedKeys(ASheet.ColW);
    ColsList := nil;
    SetLength(ColsList, 0);
    for I := 0 to High(CK) do begin SetLength(ColsList, Length(ColsList) + 1); ColsList[High(ColsList)] := CK[I]; end;
    for I in CsSortedKeys(ASheet.HidCols) do
      if not ASheet.ColW.ContainsKey(I) then begin SetLength(ColsList, Length(ColsList) + 1); ColsList[High(ColsList)] := I; end;
    for I in CsSortedKeys(ASheet.ColStyle) do
      if not ASheet.ColW.ContainsKey(I) and not ASheet.HidCols.ContainsKey(I) then
      begin SetLength(ColsList, Length(ColsList) + 1); ColsList[High(ColsList)] := I; end;
    if Length(ColsList) > 1 then specialize TArrayHelper<Integer>.Sort(ColsList);
    if Length(ColsList) > 0 then
    begin
      O.Append('<cols>');
      I := 0;
      while I <= High(ColsList) do
      begin
        { 隣り合う、同じ幅・非表示・書式の列を、まとめる }
        J := I;
        while (J < High(ColsList)) and (ColsList[J + 1] = ColsList[J] + 1) and (ColSig(ColsList[J + 1]) = ColSig(ColsList[I])) do Inc(J);
        ColGroup(ColsList[I], ColsList[J]);
        I := J + 1;
      end;
      O.Append('</cols>');
    end;
    { セル（行ごと） }
    N := ASheet.Cells.Count;
    SetLength(Keys, N);
    I := 0;
    for K in ASheet.Cells.Keys do begin Keys[I] := K; Inc(I); end;
    if N > 1 then specialize TArrayHelper<Int64>.Sort(Keys);
    { 行の属性だけの行も出す }
    for I in CsSortedKeys(ASheet.RowH) do RowsSeen.AddOrSetValue(I, 1);
    for I in CsSortedKeys(ASheet.HidRows) do RowsSeen.AddOrSetValue(I, 1);
    for I in CsSortedKeys(ASheet.RowStyle) do RowsSeen.AddOrSetValue(I, 1);
    for I := 0 to N - 1 do RowsSeen.AddOrSetValue(Integer(Keys[I] div CsMaxCols), 1);
    RowKeys := CsSortedKeys(RowsSeen);
    O.Append('<sheetData>');
    K0 := 0;
    for I := 0 to High(RowKeys) do
    begin
      R := RowKeys[I];
      O.Append('<row r="' + IntToStr(R + 1) + '"');
      if ASheet.RowH.TryGetValue(R, CW) then O.Append(' ht="' + XlNum(CW * 72 / 96) + '" customHeight="1"');
      if ASheet.HidRows.ContainsKey(R) then O.Append(' hidden="1"');
      if ASheet.RowStyle.TryGetValue(R, CW) then O.Append(' s="' + IntToStr(AW.XfId(ASheet.Styles[CW])) + '" customFormat="1"');
      { この行の、セルの範囲 }
      J := K0;
      while (J < N) and (Keys[J] div CsMaxCols = R) do Inc(J);
      if J = K0 then O.Append('/>')
      else
      begin
        O.Append('>');
        for C := K0 to J - 1 do
        begin
          K := Keys[C];
          X := ASheet.Cells[K];
          St := ASheet.Styles[X.Style];
          XfS := IntToStr(AW.XfId(St));
          Tag := '<c r="' + XlCellRef(Integer(K mod CsMaxCols), R) + '"';
          if (XfS <> '0') then Tag := Tag + ' s="' + XfS + '"';
          case X.Kind of
            ckEmpty: O.Append(Tag + '/>');
            ckNumber: O.Append(Tag + '><v>' + XlNum(X.Num) + '</v></c>');
            ckBool: O.Append(Tag + ' t="b"><v>' + IntToStr(Ord(X.Num <> 0)) + '</v></c>');
            ckError: O.Append(Tag + ' t="e"><v>' + XlEsc(X.Raw) + '</v></c>');
            ckText:
              begin
                T := X.Raw;
                if (T <> '') and (T[1] = '''') then Delete(T, 1, 1);
                Rr := nil;
                if X.Rich <> '' then Rr := ASheet.RichAt(Integer(K mod CsMaxCols), R);
                if Length(Rr) > 0 then
                  O.Append(Tag + ' t="s"><v>' + IntToStr(AW.SharedRichString(T, Rr, St)) + '</v></c>')
                else
                  O.Append(Tag + ' t="s"><v>' + IntToStr(AW.SharedString(T)) + '</v></c>');
              end;
            ckFormula:
              begin
                V := '';
                case X.CKind of
                  ckNumber: begin T := ''; V := '<v>' + XlNum(X.Num) + '</v>'; end;
                  ckBool: begin T := ' t="b"'; V := '<v>' + IntToStr(Ord(X.Num <> 0)) + '</v>'; end;
                  ckText: begin T := ' t="str"'; V := '<v>' + XlEsc(X.CText) + '</v>'; end;
                  ckError: begin T := ' t="e"'; V := '<v>' + XlEsc(X.CText) + '</v>'; end;
                else
                  T := '';
                end;
                { 配列：こぼれ出している式・固定の大きさの式（古い配列数式）・配列になりうる式 }
                SpR := 1; SpC := 1; SpF := False;
                ASheet.SpillInfo(Integer(K mod CsMaxCols), R, SpR, SpC, SpF);
                FAttr := '';
                CmAttr := '';
                if SpF then
                begin
                  FAttr := ' t="array" ref="' + XlCellRef(Integer(K mod CsMaxCols), R);
                  if SpR * SpC > 1 then FAttr := FAttr + ':' + XlCellRef(Integer(K mod CsMaxCols) + SpC - 1, R + SpR - 1);
                  FAttr := FAttr + '"';
                end
                else if (SpR * SpC > 1) or ((X.CKind = ckError) and (X.CText = '#SPILL!')) or XlNeedsDynamic(X.Raw) then
                begin
                  if SpR * SpC > 1 then
                    FAttr := ' t="array" ref="' + XlCellRef(Integer(K mod CsMaxCols), R) + ':' +
                      XlCellRef(Integer(K mod CsMaxCols) + SpC - 1, R + SpR - 1) + '"'
                  else
                    FAttr := ' t="array" ref="' + XlCellRef(Integer(K mod CsMaxCols), R) + '"';
                  CmAttr := ' cm="1"';
                  AW.NeedMeta := True;
                end;
                O.Append(Tag + T + CmAttr + '><f' + FAttr + '>' +
                  XlEsc(XlAtToSingle(XlHashToAnchor(XlPrefixLet(XlAddXlfn(Copy(X.Raw, 2, MaxInt)))))) + '</f>' + V + '</c>');
              end;
          end;
        end;
        O.Append('</row>');
        K0 := J;
      end;
    end;
    O.Append('</sheetData>');
    if ASheet.SheetProtected then O.Append(XlProtectXml(ASheet));   // 段階 F9（sheetData の直後）
    if ASheet.MergeCount > 0 then
    begin
      O.Append('<mergeCells count="' + IntToStr(ASheet.MergeCount) + '">');
      for I := 0 to ASheet.MergeCount - 1 do
        O.Append('<mergeCell ref="' + XlCellRef(ASheet.Merges[I].Col1, ASheet.Merges[I].Row1) + ':' +
          XlCellRef(ASheet.Merges[I].Col2, ASheet.Merges[I].Row2) + '"/>');
      O.Append('</mergeCells>');
    end;
    O.Append(XlCondXml(ASheet, AW));                // 段階 F5（mergeCells の後、hyperlinks の前）
    O.Append(XlLinksXml(ASheet));                   // 段階 F4（pageMargins の前）
    O.Append(XlPageXml(ASheet));                    // 拡張 S1：印刷の設定（printOptions〜colBreaks。pageMargins は必ず）
    if AHasDrawing then O.Append('<drawing r:id="rIdD1"/>');                     // 段階 F9：画像・拡張 S1：物（legacyDrawing の前）
    if ASheet.CommentCount > 0 then O.Append('<legacyDrawing r:id="rId1"/>');     // 段階 F3：コメントの枠（シートの関係の rId1）
    O.Append('</worksheet>');
    Result := O.ToString;
  finally
    RowsSeen.Free;
    O.Free;
  end;
end;

{ ---- 段階 F3：コメント（メモ）を書く ---- }

{ コメントの XML（xl/commentsN.xml） }
function XlCommentsXml(ASheet: TCsSheetData): string;
var
  Pp: PCsCellPair;
  O: TStringBuilder;
begin
  O := TStringBuilder.Create;
  try
    O.Append('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<comments xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><authors><author>TCsheet</author></authors><commentList>');
    for Pp in ASheet.Cells.Pairs do
      if Pp^.Value.Note <> '' then
        O.Append('<comment ref="' + XlCellRef(Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols)) +
          '" authorId="0"><text><t xml:space="preserve">' + XlEsc(Pp^.Value.Note) + '</t></text></comment>');
    O.Append('</commentList></comments>');
    Result := O.ToString;
  finally
    O.Free;
  end;
end;

{ 段階 F9：画像の図（xl/drawings/drawingN.xml）。1 つのセルに固定し、大きさを持つ（oneCellAnchor）。画像は rIdK（1 から） }
function XlAnyXml(const A: TStringArray): Boolean;
var
  K: Integer;
begin
  Result := False;
  for K := 0 to High(A) do
    if A[K] <> '' then Exit(True);
end;

function XlDrawingXml(ASheet: TCsSheetData; const AObjXml: TStringArray): string;
var
  I, K, N: Integer;
  Cx, Cy, Nm, Pic: string;
begin
  Result := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
    '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" ' +
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" ' +
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">';
  { 重なりの順（下から）：Layer が K の画像は、K 番目の物の前に書く（xlsx は、書いた順が重なりの順） }
  N := Length(AObjXml);
  for K := 0 to N do
  begin
    for I := 0 to ASheet.ImageCount - 1 do
      if Min(ASheet.Images[I].Layer, N) = K then
        with ASheet.Images[I] do
        begin
          Cx := IntToStr(Int64(Width) * 9525);
          Cy := IntToStr(Int64(Height) * 9525);
          Nm := Name;
          if Nm = '' then Nm := 'Picture ' + IntToStr(I + 1);
          Pic := '<xdr:oneCellAnchor><xdr:from><xdr:col>' + IntToStr(Col) + '</xdr:col><xdr:colOff>' +
            IntToStr(Int64(DX) * 9525) + '</xdr:colOff><xdr:row>' + IntToStr(Row) + '</xdr:row><xdr:rowOff>' +
            IntToStr(Int64(DY) * 9525) + '</xdr:rowOff></xdr:from><xdr:ext cx="' + Cx + '" cy="' + Cy + '"/>' +
            '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="' + IntToStr(I + 2) + '" name="' + XlEsc(Nm, True) + '"/>' +
            '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>' +
            '<xdr:blipFill><a:blip r:embed="rId' + IntToStr(I + 1) + '"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>' +
            '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="' + Cx + '" cy="' + Cy + '"/></a:xfrm>' +
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>';
          Result := Result + Pic;
        end;
    if K < N then Result := Result + AObjXml[K];            // 拡張 S1：物（登録した書き手が作ったもの。物ごと）
  end;
  Result := Result + '</xdr:wsDr>';
end;

function XlDrawingRels(ASheet: TCsSheetData; ASheetNo: Integer; const AObjRels: string): string;
var
  I: Integer;
begin
  Result := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
  for I := 0 to ASheet.ImageCount - 1 do
    Result := Result + '<Relationship Id="rId' + IntToStr(I + 1) +
      '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image' +
      IntToStr(ASheetNo) + '_' + IntToStr(I + 1) + '.' + ASheet.Images[I].Ext + '"/>';
  Result := Result + AObjRels + '</Relationships>';
end;

{ コメントの枠（VML。xl/drawings/vmlDrawingN.vml）。Excel は、これがないとコメントを出さない }
function XlCommentsVml(ASheet: TCsSheetData; ANo: Integer): string;
var
  Pp: PCsCellPair;
  O: TStringBuilder;
  C, R, K: Integer;
begin
  O := TStringBuilder.Create;
  try
    O.Append('<xml xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office" ' +
      'xmlns:x="urn:schemas-microsoft-com:office:excel">' +
      '<o:shapelayout v:ext="edit"><o:idmap v:ext="edit" data="' + IntToStr(ANo) + '"/></o:shapelayout>' +
      '<v:shapetype id="_x0000_t202" coordsize="21600,21600" o:spt="202" path="m,l,21600r21600,l21600,xe">' +
      '<v:stroke joinstyle="miter"/><v:path gradientshapeok="t" o:connecttype="rect"/></v:shapetype>');
    K := 0;
    for Pp in ASheet.Cells.Pairs do
      if Pp^.Value.Note <> '' then
      begin
        C := Integer(Pp^.Key mod CsMaxCols);
        R := Integer(Pp^.Key div CsMaxCols);
        Inc(K);
        O.Append('<v:shape id="_x0000_s' + IntToStr(ANo * 1024 + K) + '" type="#_x0000_t202" ' +
          'style="position:absolute;margin-left:59.25pt;margin-top:1.5pt;width:108pt;height:59.25pt;z-index:' + IntToStr(K) +
          ';visibility:hidden" fillcolor="#ffffe1" o:insetmode="auto"><v:fill color2="#ffffe1"/>' +
          '<v:shadow on="t" color="black" obscured="t"/><v:path o:connecttype="none"/>' +
          '<v:textbox style="mso-direction-alt:auto"><div style="text-align:left"></div></v:textbox>' +
          '<x:ClientData ObjectType="Note"><x:MoveWithCells/><x:SizeWithCells/><x:Anchor>' +
          IntToStr(C + 1) + ', 15, ' + IntToStr(Max(0, R - 1)) + ', 10, ' + IntToStr(C + 3) + ', 15, ' + IntToStr(Max(0, R - 1) + 4) +
          ', 4</x:Anchor><x:AutoFill>False</x:AutoFill><x:Row>' + IntToStr(R) + '</x:Row><x:Column>' + IntToStr(C) +
          '</x:Column></x:ClientData></v:shape>');
      end;
    O.Append('</xml>');
    Result := O.ToString;
  finally
    O.Free;
  end;
end;

{ 文字を、ストリームに入れて、zip に足す }
procedure XlAddPart(AZip: TZipper; AKeep: Classes.TList; const AName, AText: string);
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  AKeep.Add(M);
  if AText <> '' then M.WriteBuffer(AText[1], Length(AText));
  M.Position := 0;
  AZip.Entries.AddFileEntry(M, AName);          // zip を書き終えるまで、M は生かす（TZipper が持つ）
end;

procedure CsWriteXlsx(const AFileName: string; ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer;
  const ADefFont: string; ADefSize: Integer);
var
  W: TXlWriter;
  Z: TZipper;
  I: Integer;
  Parts: array of TMemoryStream;
  Ct, Rel, Wb, WbRel, SS: string;
  Xml: array of string;
  Keep: Classes.TList;
  HasCm: array of Boolean;
  AnyCm: Boolean;
  PW: TXlPartWriterImpl;               // 拡張 S1：物の部品
  ObjXml: array of TStringArray;
  ObjRels: array of string;
  HasDraw: array of Boolean;
  Wr: TCsXlsxObjWriter;
  K: Integer;
  LR, Rl: string;
  J: Integer;
  ImgExt: TStringList;
begin
  CsCheckFormatRows(ASheets, 1048576, 'xlsx');
  Keep := Classes.TList.Create;
  W := TXlWriter.Create(ADefFont, ADefSize);
  PW := TXlPartWriterImpl.Create;
  Z := TZipper.Create;
  try
    Z.FileName := AFileName;
    { 拡張 S1：物を、登録した書き手で XML にする（書き手のない種類は書かない） }
    SetLength(ObjXml, Length(ASheets));
    SetLength(ObjRels, Length(ASheets));
    SetLength(HasDraw, Length(ASheets));
    for I := 0 to Length(ASheets) - 1 do
    begin
      PW.BeginSheet(ASheets[I].Name, ASheets[I].ImageCount + 2);
      { 書き手は、1 つの物に番号を 1 つ使う。あとの物の番号も、先に分かる }
      PW.NameIds.Clear;
      J := ASheets[I].ImageCount + 2;
      for K := 0 to ASheets[I].ObjCount - 1 do
        if Assigned(XlObjWriterOf(ASheets[I].Objs[K].Kind)) then
        begin
          if (ASheets[I].Objs[K].Name <> '') and (Pos('=', ASheets[I].Objs[K].Name) = 0) then
            PW.NameIds.Values[ASheets[I].Objs[K].Name] := IntToStr(J);
          Inc(J, ASheets[I].Objs[K].XlsxIdCount);
        end;
      for K := 0 to ASheets[I].ObjCount - 1 do
      begin
        Wr := XlObjWriterOf(ASheets[I].Objs[K].Kind);
        { 物ごとに 1 つの文字（書き手がなければ ''）。重なりの順は、物の並びの順 }
        SetLength(ObjXml[I], K + 1);
        ObjXml[I][K] := '';
        if Assigned(Wr) then ObjXml[I][K] := Wr(ASheets[I].Objs[K], PW);
      end;
      ObjRels[I] := PW.Rels;
      HasDraw[I] := (ASheets[I].ImageCount > 0) or (ObjRels[I] <> '') or XlAnyXml(ObjXml[I]);
    end;
    SetLength(Xml, Length(ASheets));
    for I := 0 to Length(ASheets) - 1 do Xml[I] := XlSheetXml(ASheets[I], W, HasDraw[I]);
    SetLength(HasCm, Length(ASheets));
    AnyCm := False;
    for I := 0 to Length(ASheets) - 1 do
    begin
      HasCm[I] := ASheets[I].CommentCount > 0;
      if HasCm[I] then AnyCm := True;
    end;
    Ct := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
      '<Default Extension="xml" ContentType="application/xml"/>';
    if AnyCm then Ct := Ct + '<Default Extension="vml" ContentType="application/vnd.openxmlformats-officedocument.vmlDrawing"/>';
    { 段階 F9：画像の形式と、図 }
    ImgExt := TStringList.Create;
    try
      for I := 0 to Length(ASheets) - 1 do
        for J := 0 to ASheets[I].ImageCount - 1 do
          if ImgExt.IndexOf(ASheets[I].Images[J].Ext) < 0 then ImgExt.Add(ASheets[I].Images[J].Ext);
      for J := 0 to ImgExt.Count - 1 do
        Ct := Ct + '<Default Extension="' + ImgExt[J] + '" ContentType="' + CsImageMime(ImgExt[J]) + '"/>';
    finally
      ImgExt.Free;
    end;
    for I := 0 to Length(ASheets) - 1 do
      if HasDraw[I] then
        Ct := Ct + '<Override PartName="/xl/drawings/drawing' + IntToStr(I + 1) +
          '.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>';
    for I := 0 to PW.CTypes.Count - 1 do                                  // 拡張 S1：物の部品
      Ct := Ct + '<Override PartName="/' + XlEsc(PW.CTypes.Names[I], True) + '" ContentType="' +
        XlEsc(PW.CTypes.ValueFromIndex[I], True) + '"/>';
    Ct := Ct + '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>';
    for I := 0 to Length(ASheets) - 1 do
      if HasCm[I] then
        Ct := Ct + '<Override PartName="/xl/comments' + IntToStr(I + 1) +
          '.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml"/>';
    for I := 0 to Length(ASheets) - 1 do
      Ct := Ct + '<Override PartName="/xl/worksheets/sheet' + IntToStr(I + 1) +
        '.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>';
    if W.NeedMeta then
      Ct := Ct + '<Override PartName="/xl/metadata.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheetMetadata+xml"/>';
    Ct := Ct + '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' +
      '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>';
    Rel := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>';
    Wb := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">';
    { 段階 F9：ブックの保護（bookViews の前） }
    if (ABook <> nil) and ABook.LockStructure then
    begin
      Wb := Wb + '<workbookProtection';
      if ABook.BookHash <> '' then Wb := Wb + ' workbookPassword="' + ABook.BookHash + '"';
      Wb := Wb + ' lockStructure="1"/>';
    end;
    Wb := Wb + '<bookViews><workbookView activeTab="' + IntToStr(Max(0, AActive)) + '"/></bookViews><sheets>';
    WbRel := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
    for I := 0 to Length(ASheets) - 1 do
    begin
      Wb := Wb + '<sheet name="' + XlEsc(ASheets[I].Name, True) + '" sheetId="' + IntToStr(I + 1) + '"';
      case ASheets[I].Visibility of
        svHidden: Wb := Wb + ' state="hidden"';
        svVeryHidden: Wb := Wb + ' state="veryHidden"';
      end;
      Wb := Wb + ' r:id="rId' + IntToStr(I + 1) + '"/>';
      WbRel := WbRel + '<Relationship Id="rId' + IntToStr(I + 1) +
        '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet' + IntToStr(I + 1) + '.xml"/>';
    end;
    Wb := Wb + '</sheets>' + CsXlsxNamesXml(ABook, ASheets) + '</workbook>';
    WbRel := WbRel + '<Relationship Id="rId' + IntToStr(Length(ASheets) + 1) +
      '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>' +
      '<Relationship Id="rId' + IntToStr(Length(ASheets) + 2) +
      '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>';
    if W.NeedMeta then
      WbRel := WbRel + '<Relationship Id="rId' + IntToStr(Length(ASheets) + 3) +
        '" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sheetMetadata" Target="metadata.xml"/>';
    WbRel := WbRel + '</Relationships>';
    SS := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="' + IntToStr(W.SSCount) + '" uniqueCount="' +
      IntToStr(W.SSMap.Count) + '">';
    for I := 0 to W.SSMap.Count - 1 do
      if (W.SSMap[I] <> '') and (W.SSMap[I][1] = #0) then
        SS := SS + '<si>' + System.Copy(W.SSMap[I], 2, MaxInt) + '</si>'       // 段階 F9：リッチテキスト
      else
        SS := SS + '<si><t xml:space="preserve">' + XlEsc(W.SSMap[I]) + '</t></si>';
    SS := SS + '</sst>';
    XlAddPart(Z, Keep, '[Content_Types].xml', Ct);
    XlAddPart(Z, Keep, '_rels/.rels', Rel);
    XlAddPart(Z, Keep, 'xl/workbook.xml', Wb);
    XlAddPart(Z, Keep, 'xl/_rels/workbook.xml.rels', WbRel);
    XlAddPart(Z, Keep, 'xl/styles.xml', W.StylesXml);
    XlAddPart(Z, Keep, 'xl/sharedStrings.xml', SS);
    if W.NeedMeta then
      XlAddPart(Z, Keep, 'xl/metadata.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
        '<metadata xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
        'xmlns:xda="http://schemas.microsoft.com/office/spreadsheetml/2017/dynamicarray">' +
        '<metadataTypes count="1"><metadataType name="XLDAPR" minSupportedVersion="120000" copy="1" pasteAll="1" ' +
        'pasteValues="1" merge="1" splitFirst="1" rowColShift="1" clearFormats="1" clearComments="1" assign="1" ' +
        'coerce="1" cellMeta="1"/></metadataTypes>' +
        '<futureMetadata name="XLDAPR" count="1"><bk><extLst><ext uri="{bdbb8cdc-fa1e-496e-a857-3c3f30c029c3}">' +
        '<xda:dynamicArrayProperties fDynamic="1" fCollapsed="0"/></ext></extLst></bk></futureMetadata>' +
        '<cellMetadata count="1"><bk><rc t="1" v="0"/></bk></cellMetadata></metadata>');
    for I := 0 to Length(ASheets) - 1 do XlAddPart(Z, Keep, 'xl/worksheets/sheet' + IntToStr(I + 1) + '.xml', Xml[I]);
    for I := 0 to Length(ASheets) - 1 do
    begin
      { シートの関係：コメント（rId1・rId2）と、外へのリンク（rIdL…。段階 F4） }
      LR := XlLinkRels(ASheets[I]);
      if HasDraw[I] then
      begin
        LR := LR + '<Relationship Id="rIdD1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" ' +
          'Target="../drawings/drawing' + IntToStr(I + 1) + '.xml"/>';
        XlAddPart(Z, Keep, 'xl/drawings/drawing' + IntToStr(I + 1) + '.xml', XlDrawingXml(ASheets[I], ObjXml[I]));
        if (ASheets[I].ImageCount > 0) or (ObjRels[I] <> '') then
          XlAddPart(Z, Keep, 'xl/drawings/_rels/drawing' + IntToStr(I + 1) + '.xml.rels', XlDrawingRels(ASheets[I], I + 1, ObjRels[I]));
        for J := 0 to ASheets[I].ImageCount - 1 do
          XlAddPart(Z, Keep, 'xl/media/image' + IntToStr(I + 1) + '_' + IntToStr(J + 1) + '.' + ASheets[I].Images[J].Ext,
            ASheets[I].Images[J].Data);
      end;
      if HasCm[I] or (LR <> '') then
      begin
        Rl := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
        if HasCm[I] then
          Rl := Rl + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/vmlDrawing" ' +
            'Target="../drawings/vmlDrawing' + IntToStr(I + 1) + '.vml"/>' +
            '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments" ' +
            'Target="../comments' + IntToStr(I + 1) + '.xml"/>';
        XlAddPart(Z, Keep, 'xl/worksheets/_rels/sheet' + IntToStr(I + 1) + '.xml.rels', Rl + LR + '</Relationships>');
      end;
      if HasCm[I] then
      begin
        XlAddPart(Z, Keep, 'xl/comments' + IntToStr(I + 1) + '.xml', XlCommentsXml(ASheets[I]));
        XlAddPart(Z, Keep, 'xl/drawings/vmlDrawing' + IntToStr(I + 1) + '.vml', XlCommentsVml(ASheets[I], I + 1));
      end;
    end;
    for I := 0 to PW.Parts.Count - 1 do                                    // 拡張 S1：物の部品
      with TMemoryStream(PW.Parts.Objects[I]) do
      begin
        LR := '';
        SetLength(LR, Size);
        if Size > 0 then Move(Memory^, LR[1], Size);
        XlAddPart(Z, Keep, PW.Parts[I], LR);
      end;
    Z.SaveToFile(AFileName);
  finally
    Z.Free;
    for I := 0 to Keep.Count - 1 do TObject(Keep[I]).Free;
    Keep.Free;
    W.Free;
    PW.Free;
  end;
end;
