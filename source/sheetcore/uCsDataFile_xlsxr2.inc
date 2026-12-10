{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：xlsx の読み込み：コメント・ブックの XML・画面なしのブック（設計書 18 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ ---- 段階 F3：コメント（メモ）を読む ---- }

{ APath のパーツから見た、関係の Target を、zip の中の名前にする（'../comments1.xml' → 'xl/comments1.xml'） }
function XlRelTarget(const APath, ATarget: string): string;
var
  Parts: TStringList;
  S: string;
  I: Integer;
begin
  if (ATarget <> '') and (ATarget[1] = '/') then Exit(Copy(ATarget, 2, MaxInt));
  S := APath;
  I := Length(S);
  while (I > 0) and (S[I] <> '/') do Dec(I);
  S := Copy(S, 1, I) + ATarget;
  Parts := TStringList.Create;
  try
    Parts.StrictDelimiter := True;
    Parts.Delimiter := '/';
    Parts.DelimitedText := S;
    I := 0;
    while I < Parts.Count do
      if Parts[I] = '..' then
      begin
        Parts.Delete(I);
        if I > 0 then begin Parts.Delete(I - 1); Dec(I); end;
      end
      else if (Parts[I] = '.') or (Parts[I] = '') then Parts.Delete(I)
      else Inc(I);
    Result := '';
    for I := 0 to Parts.Count - 1 do
    begin
      if I > 0 then Result := Result + '/';
      Result := Result + Parts[I];
    end;
  finally
    Parts.Free;
  end;
end;

{ コメントの文字：中の t を、全部つなぐ（ふりがな rPh の中は除く） }
procedure XlCmtText(N: TDOMNode; var AText: string);
var
  Cn: TDOMNode;
begin
  Cn := N.FirstChild;
  while Cn <> nil do
  begin
    if Cn.NodeType = ELEMENT_NODE then
    begin
      if XlLocal(Cn) = 't' then AText := AText + UTF16ToUTF8(Cn.TextContent)
      else if XlLocal(Cn) <> 'rPh' then XlCmtText(Cn, AText);
    end;
    Cn := Cn.NextSibling;
  end;
end;

{ シート（APath）の関係から、コメントのパーツを探して読む。なければ nil。要素は [行, 列, "文字"] }
function XlReadComments(AR: TXlReader; const APath: string; ALinks: TStringList): TJSONArray;
var
  RelPath, CmPath, Tx, Ty: string;
  I, CC, RR: Integer;
  Rels, D: TXMLDocument;
  X, L, Cm: TDOMNode;
  One: TJSONArray;
  M: TMemoryStream;
begin
  Result := nil;
  I := Length(APath);
  while (I > 0) and (APath[I] <> '/') do Dec(I);
  RelPath := Copy(APath, 1, I) + '_rels/' + Copy(APath, I + 1, MaxInt) + '.rels';
  ALinks.Clear;
  AR.DrawPath := '';
  Rels := AR.Doc(RelPath);
  if Rels = nil then Exit;
  CmPath := '';
  try
    X := Rels.DocumentElement.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'Relationship') then
      begin
        Ty := XlAttr(X, 'Type');
        if (CmPath = '') and (Copy(Ty, Length(Ty) - 8, 9) = '/comments') then
          CmPath := XlRelTarget(APath, XlAttr(X, 'Target'))
        else if (AR.DrawPath = '') and (Copy(Ty, Length(Ty) - 7, 8) = '/drawing') then
          AR.DrawPath := XlRelTarget(APath, XlAttr(X, 'Target'))      // 段階 F9：画像の図
        else if Copy(Ty, Length(Ty) - 9, 10) = '/hyperlink' then
          ALinks.Add(XlAttr(X, 'Id') + '=' + XlAttr(X, 'Target'));      // 外へのリンクは、そのまま（相対のファイル名も）
      end;
      X := X.NextSibling;
    end;
  finally
    Rels.Free;
  end;
  if CmPath = '' then Exit;
  { 文字の頭の改行（Excel は「名前:」の次の続きを、改行で始める）を残すため、空白を残して読む }
  I := AR.Files.IndexOf(CmPath);
  if I < 0 then Exit;
  M := TMemoryStream(AR.Files.Objects[I]);
  M.Position := 0;
  D := nil;
  try
    ReadXMLFile(D, M, [xrfPreserveWhiteSpace]);
  except
    on E: Exception do raise ECsFormat.Create(CmPath + rsCannotReadAsXML + E.Message);
  end;
  try
    Result := TJSONArray.Create;
    L := XlChild(D.DocumentElement, 'commentList');
    Cm := nil;
    if L <> nil then Cm := L.FirstChild;
    while Cm <> nil do
    begin
      if (Cm.NodeType = ELEMENT_NODE) and (XlLocal(Cm) = 'comment') and CsfParseCell(XlAttr(Cm, 'ref'), CC, RR) and
         (CC >= 0) and (RR >= 0) and (CC < CsMaxCols) and (RR < CsMaxRows) then
      begin
        Tx := '';
        X := XlChild(Cm, 'text');
        if X <> nil then XlCmtText(X, Tx);
        Tx := StringReplace(Tx, #13#10, #10, [rfReplaceAll]);
        if Tx <> '' then
        begin
          One := TJSONArray.Create;
          One.Add(RR);
          One.Add(CC);
          One.Add(Tx);
          Result.Add(One);
        end;
      end;
      Cm := Cm.NextSibling;
    end;
  finally
    D.Free;
  end;
end;

{ ---- 拡張 S1：読むときの入り口の中身 ---- }
type
  TXlPartReaderImpl = class(TCsXlsxPartReader)
  public
    AR: TXlReader;
    RelMap: TStringList;                // 図の rels（番号 = 部品の名前）
    function RelTarget(const ARelId: string): string; override;
    function PartData(const APart: string): RawByteString; override;
    function PartDoc(const APart: string): TXMLDocument; override;
    function PartRelTarget(const APart, ARelId: string): string; override;
    procedure Skipped(const AItem: string); override;
  end;

procedure TXlPartReaderImpl.Skipped(const AItem: string);
begin
  AR.ObjNotes.Add(AItem);
end;

function TXlPartReaderImpl.RelTarget(const ARelId: string): string;
begin
  Result := RelMap.Values[ARelId];
end;

function TXlPartReaderImpl.PartData(const APart: string): RawByteString;
var
  K: Integer;
  M: TMemoryStream;
begin
  Result := '';
  K := AR.Files.IndexOf(APart);
  if K < 0 then K := AR.Files.IndexOf(LowerCase(APart));
  if K < 0 then Exit;
  M := TMemoryStream(AR.Files.Objects[K]);
  SetLength(Result, M.Size);
  if M.Size > 0 then Move(M.Memory^, Result[1], M.Size);
end;

function TXlPartReaderImpl.PartDoc(const APart: string): TXMLDocument;
var
  K: Integer;
begin
  K := AR.ChartParts.IndexOf(LowerCase(APart));
  if K >= 0 then AR.ChartParts.Delete(K);
  Result := AR.Doc(APart);
  if Result = nil then Result := AR.Doc(LowerCase(APart));
end;

function TXlPartReaderImpl.PartRelTarget(const APart, ARelId: string): string;
var
  I: Integer;
  Rels: TXMLDocument;
  X: TDOMNode;
begin
  Result := '';
  I := Length(APart);
  while (I > 0) and (APart[I] <> '/') do Dec(I);
  Rels := PartDoc(Copy(APart, 1, I) + '_rels/' + Copy(APart, I + 1, MaxInt) + '.rels');
  if Rels = nil then Exit;
  try
    X := Rels.DocumentElement.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'Relationship') and (XlAttr(X, 'Id') = ARelId) then
        Exit(XlRelTarget(APart, XlAttr(X, 'Target')));
      X := X.NextSibling;
    end;
  finally
    Rels.Free;
  end;
end;

{ 拡張 S1：画像でないアンカーを、登録した読み手に順に渡す。読めた物の JSON を返す（なければ nil） }
function XlReadObjAnchor(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(GXlObjHandlers) do
    if Assigned(GXlObjHandlers[I].Reader) then
    begin
      try
        Result := GXlObjHandlers[I].Reader(AAnchor, ACtx);
      except
        Result := nil;
      end;
      if Result <> nil then
      begin
        if Result.Find('kind') = nil then Result.Add('kind', GXlObjHandlers[I].Kind);
        Exit;
      end;
    end;
end;

{ つなぎ（G3）：読んだ物の JSON を見て、線の端の「くっつけ先の番号（xid）と接続点（0 から）」を、名前と接続点（1 から）に直す。
  名前のない先には、名前を付ける。直したあと、番号の項目は消す }
procedure XlLinkObjs(AObjs: TJSONArray);
var
  I, J, K, Id: Integer;
  O, T: TJSONObject;
  Pre, Nm, Key: string;

  function FindById(AId: Integer): TJSONObject;
  var
    Q: Integer;
  begin
    Result := nil;
    if AId <= 0 then Exit;
    for Q := 0 to AObjs.Count - 1 do
      if (AObjs[Q] is TJSONObject) and (TJSONObject(AObjs[Q]).Get('xid', 0) = AId) then Exit(TJSONObject(AObjs[Q]));
  end;

  function NameUsed(const AName: string): Boolean;
  var
    Q: Integer;
  begin
    Result := False;
    for Q := 0 to AObjs.Count - 1 do
      if (AObjs[Q] is TJSONObject) and (TJSONObject(AObjs[Q]).Get('name', '') = AName) then Exit(True);
  end;

begin
  for I := 0 to AObjs.Count - 1 do
  begin
    if not (AObjs[I] is TJSONObject) then Continue;
    O := TJSONObject(AObjs[I]);
    for K := 0 to 1 do
    begin
      if K = 0 then Pre := 's' else Pre := 'e';
      Id := O.Get(Pre + 'Xid', 0);
      if Id > 0 then
      begin
        T := FindById(Id);
        if (T <> nil) and (T <> O) then
        begin
          Nm := T.Get('name', '');
          if Nm = '' then
          begin
            Nm := 'Object' + IntToStr(Id);
            J := 1;
            while NameUsed(Nm) do begin Inc(J); Nm := 'Object' + IntToStr(Id) + '_' + IntToStr(J); end;
            T.Add('name', Nm);
          end;
          if O.Find(Pre + 'Name') <> nil then O.Delete(Pre + 'Name');
          O.Add(Pre + 'Name', Nm);
          if O.Find(Pre + 'Cx') <> nil then O.Delete(Pre + 'Cx');
          O.Add(Pre + 'Cx', O.Get(Pre + 'Xidx', 0) + 1);
        end;
      end;
      for Key in [Pre + 'Xid', Pre + 'Xidx'] do
        if O.Find(Key) <> nil then O.Delete(Key);
    end;
  end;
  for I := 0 to AObjs.Count - 1 do
    if (AObjs[I] is TJSONObject) and (TJSONObject(AObjs[I]).Find('xid') <> nil) then TJSONObject(AObjs[I]).Delete('xid');
end;

{ 拡張 S1：twoCellAnchor の終わりのセル（"_to"）から、大きさを求める（シートの列幅・行高・非表示から） }
procedure XlResolveObjSize(ASheetJson: TJSONObject; AObj: TJSONObject);
var
  T: TJSONArray;
  CW, RH: TJSONObject;
  HidC, HidR: TJSONArray;
  DW, DH, I, C1, C2, R1, R2: Integer;
  W, H: Int64;

  function Hidden(A: TJSONArray; V: Integer): Boolean;
  var
    K: Integer;
  begin
    Result := False;
    if A = nil then Exit;
    for K := 0 to A.Count - 1 do
      if A.Integers[K] = V then Exit(True);
  end;

  function ColW(C: Integer): Integer;
  begin
    if Hidden(HidC, C) then Exit(0);
    if (CW <> nil) and (CW.Find(IntToStr(C)) <> nil) then Result := CW.Integers[IntToStr(C)] else Result := DW;
  end;

  function RowH(R: Integer): Integer;
  begin
    if Hidden(HidR, R) then Exit(0);
    if (RH <> nil) and (RH.Find(IntToStr(R)) <> nil) then Result := RH.Integers[IntToStr(R)] else Result := DH;
  end;

begin
  if not (AObj.Find('_to') is TJSONArray) then Exit;
  T := AObj.Arrays['_to'];
  CW := nil; RH := nil; HidC := nil; HidR := nil;
  if ASheetJson.Find('colWidths') is TJSONObject then CW := ASheetJson.Objects['colWidths'];
  if ASheetJson.Find('rowHeights') is TJSONObject then RH := ASheetJson.Objects['rowHeights'];
  if ASheetJson.Find('hiddenCols') is TJSONArray then HidC := ASheetJson.Arrays['hiddenCols'];
  if ASheetJson.Find('hiddenRows') is TJSONArray then HidR := ASheetJson.Arrays['hiddenRows'];
  DW := ASheetJson.Get('defaultColWidth', 64);
  DH := ASheetJson.Get('defaultRowHeight', 20);
  C1 := AObj.Get('col', 0); R1 := AObj.Get('row', 0);
  C2 := EnsureRange(T.Integers[0], C1, CsMaxCols - 1);
  R2 := EnsureRange(T.Integers[2], R1, CsMaxRows - 1);
  W := 0;
  for I := C1 to C2 - 1 do Inc(W, ColW(I));
  W := W - AObj.Get('dx', 0) + T.Integers[1];
  H := 0;
  for I := R1 to R2 - 1 do Inc(H, RowH(I));
  H := H - AObj.Get('dy', 0) + T.Integers[3];
  AObj.Delete('_to');
  AObj.Add('w', Max(1, W));
  AObj.Add('h', Max(1, H));
end;

{ 段階 F9：画像の図（drawingN.xml）を読む。画像（xdr:pic）は JSON の "images" の形の並びに、ほかの図形・グラフは ANOther に数える。
  拡張 S1：画像でない物は、登録した読み手が読めれば AObjs（物の JSON の並び）に入れ、読めなければ ANOther に数える }
function XlReadDrawing(AR: TXlReader; const APath: string; out ANOther: Integer; out AObjs: TJSONArray): TJSONArray;
var
  D, Rels: TXMLDocument;
  RelMap: TStringList;
  A, Pic, Fr, X, Bl: TDOMNode;
  I, K, Col, Row, DX, DY, W, H, NW, NH: Integer;
  RelPath, Ln, Id, Tg, Ext, Nm: string;
  Data: RawByteString;
  M: TMemoryStream;
  O: TJSONObject;
  Ctx: TXlPartReaderImpl;              // 拡張 S1

  function Num(AParent: TDOMNode; const AName: string): Int64;
  var
    E: TDOMElement;
  begin
    E := XlChild(AParent, AName);
    if E = nil then Exit(0);
    Result := StrToInt64Def(Trim(UTF16ToUTF8(E.TextContent)), 0);
  end;

  function Emu(const S: string): Integer;
  begin
    Result := Round(StrToInt64Def(S, 0) / 9525);
  end;

begin
  Result := nil;
  ANOther := 0;
  AObjs := nil;
  D := AR.Doc(APath);
  if D = nil then Exit;
  RelMap := TStringList.Create;
  Ctx := TXlPartReaderImpl.Create;
  Ctx.AR := AR;
  Ctx.RelMap := RelMap;
  try
    I := Length(APath);
    while (I > 0) and (APath[I] <> '/') do Dec(I);
    RelPath := Copy(APath, 1, I) + '_rels/' + Copy(APath, I + 1, MaxInt) + '.rels';
    Rels := AR.Doc(RelPath);
    if Rels <> nil then
      try
        X := Rels.DocumentElement.FirstChild;
        while X <> nil do
        begin
          if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'Relationship') then
            RelMap.Values[XlAttr(X, 'Id')] := XlRelTarget(APath, XlAttr(X, 'Target'));
          X := X.NextSibling;
        end;
      finally
        Rels.Free;
      end;
    Result := TJSONArray.Create;
    A := D.DocumentElement.FirstChild;
    while A <> nil do
    begin
      Ln := '';
      if A.NodeType = ELEMENT_NODE then Ln := XlLocal(A);
      if (Ln = 'twoCellAnchor') or (Ln = 'oneCellAnchor') or (Ln = 'absoluteAnchor') then
      begin
        Pic := XlChild(A, 'pic');
        Bl := nil;
        if Pic <> nil then Bl := XlChild(XlChild(Pic, 'blipFill'), 'blip');
        Id := '';
        if Bl <> nil then Id := XlAttr(Bl, 'r:embed');
        Tg := '';
        if Id <> '' then Tg := RelMap.Values[Id];
        K := -1;
        if Tg <> '' then K := AR.Files.IndexOf(Tg);
        Data := '';
        if K >= 0 then
        begin
          M := TMemoryStream(AR.Files.Objects[K]);
          SetLength(Data, M.Size);
          if M.Size > 0 then Move(M.Memory^, Data[1], M.Size);
        end;
        if (Data = '') or not CsImageInfo(Data, Ext, NW, NH) then
        begin
          { 拡張 S1：画像でない物は、登録した読み手に }
          O := nil;
          if Pic = nil then O := XlReadObjAnchor(A, Ctx);
          if O = nil then Inc(ANOther)
          else
          begin
            if AObjs = nil then AObjs := TJSONArray.Create;
            AObjs.Add(O);
          end;
        end
        else
        begin
          Col := 0; Row := 0; DX := 0; DY := 0;
          Fr := XlChild(A, 'from');
          if Fr <> nil then
          begin
            Col := EnsureRange(Num(Fr, 'col'), 0, CsMaxCols - 1);
            Row := EnsureRange(Num(Fr, 'row'), 0, CsMaxRows - 1);
            DX := Max(0, Round(Num(Fr, 'colOff') / 9525));
            DY := Max(0, Round(Num(Fr, 'rowOff') / 9525));
          end
          else if XlChild(A, 'pos') <> nil then
          begin
            DX := Max(0, Emu(XlAttr(XlChild(A, 'pos'), 'x')));
            DY := Max(0, Emu(XlAttr(XlChild(A, 'pos'), 'y')));
          end;
          W := 0; H := 0;
          X := XlChild(XlChild(XlChild(Pic, 'spPr'), 'xfrm'), 'ext');
          if X <> nil then begin W := Emu(XlAttr(X, 'cx')); H := Emu(XlAttr(X, 'cy')); end;
          if ((W <= 0) or (H <= 0)) and (XlChild(A, 'ext') <> nil) then
          begin
            W := Emu(XlAttr(XlChild(A, 'ext'), 'cx'));
            H := Emu(XlAttr(XlChild(A, 'ext'), 'cy'));
          end;
          if (W <= 0) or (H <= 0) then begin W := NW; H := NH; end;
          Nm := XlAttr(XlChild(XlChild(Pic, 'nvPicPr'), 'cNvPr'), 'name');
          O := TJSONObject.Create;
          O.Add('col', Col); O.Add('row', Row); O.Add('dx', DX); O.Add('dy', DY);
          O.Add('w', W); O.Add('h', H); O.Add('ext', Ext); O.Add('name', Nm);
          O.Add('data', EncodeStringBase64(Data));
          if (AObjs <> nil) and (AObjs.Count > 0) then O.Add('layer', AObjs.Count);   // これより前に読んだ物の数 = 重なりの順（G4）
          Result.Add(O);
        end;
      end;
      A := A.NextSibling;
    end;
  finally
    Ctx.Free;
    RelMap.Free;
    D.Free;
  end;
end;

{ 1 枚のシートの XML を読んで、独自の形式の JSON（TJSONObject）にする。
  段階 P4：UTF-8 の XML は、木を作らずに、順に読む。読めないときは、木で読む（誤りの文も、前と同じ）。
  段階 F3：シートの関係から、コメントも読む（読めたら、legacyDrawing を「持てないもの」に数えない） }
function XlSheetToJson(AR: TXlReader; const APath, AName: string; ADefRows, ADefCols: Integer): TJSONObject;
var
  Cm, One, Im, Ob: TJSONArray;
  I, MR, MC, NOther: Integer;
begin
  Im := nil;
  Ob := nil;
  Cm := XlReadComments(AR, APath, AR.LinkRels);
  try
    NOther := 0;
    if AR.DrawPath <> '' then Im := XlReadDrawing(AR, AR.DrawPath, NOther, Ob);
    AR.CmtFound := Cm <> nil;
    AR.DrawFound := Im <> nil;
    Result := XlSheetToJsonBody(AR, APath, AName, ADefRows, ADefCols);
    AR.CmtFound := False;
    AR.DrawFound := False;
    if NOther > 0 then AR.Report.Add(AName, rsPicturesChartsAndShapes, NOther);
    for I := 0 to AR.ObjNotes.Count - 1 do AR.Report.Add(AName, AR.ObjNotes[I], 1);
    AR.ObjNotes.Clear;
    if (Im <> nil) and (Im.Count > 0) then
    begin
      MR := Result.Integers['rows'];
      MC := Result.Integers['cols'];
      for I := 0 to Im.Count - 1 do
      begin
        MR := Max(MR, TJSONObject(Im[I]).Integers['row'] + 1);
        MC := Max(MC, TJSONObject(Im[I]).Integers['col'] + 1);
      end;
      Result.Integers['rows'] := MR;
      Result.Integers['cols'] := MC;
      Result.Add('images', Im);
      Im := nil;
    end;
    FreeAndNil(Im);
    { 拡張 S1：物（大きさが終わりのセルで書かれた物は、列幅・行高から求める） }
    if (Ob <> nil) and (Ob.Count > 0) then
    begin
      MR := Result.Integers['rows'];
      MC := Result.Integers['cols'];
      for I := 0 to Ob.Count - 1 do
      begin
        XlResolveObjSize(Result, TJSONObject(Ob[I]));
        MR := Max(MR, TJSONObject(Ob[I]).Get('row', 0) + 1);
        MC := Max(MC, TJSONObject(Ob[I]).Get('col', 0) + 1);
      end;
      Result.Integers['rows'] := MR;
      Result.Integers['cols'] := MC;
      XlLinkObjs(Ob);
      Result.Add('objects', Ob);
      Ob := nil;
    end;
    FreeAndNil(Ob);
    if (Cm <> nil) and (Cm.Count > 0) then
    begin
      MR := Result.Integers['rows'];
      MC := Result.Integers['cols'];
      for I := 0 to Cm.Count - 1 do
      begin
        One := Cm.Arrays[I];
        MR := Max(MR, One.Integers[0] + 1);
        MC := Max(MC, One.Integers[1] + 1);
      end;
      Result.Integers['rows'] := MR;
      Result.Integers['cols'] := MC;
      Result.Add('comments', Cm);
      Cm := nil;
    end;
  finally
    Cm.Free;
    Im.Free;
    Ob.Free;                           // 拡張 S1
  end;
end;

function CsXlsxNamesXml(ABook: TCsWorkbook; const ASheets: TCsSheetList): string;
var
  I, Sc: Integer;
  Nm, Df, Body: string;
begin
  Result := '';
  if (ABook = nil) or (ABook.Engine.NameCount = 0) then Exit;
  for I := 0 to ABook.Engine.NameCount - 1 do
  begin
    CsNameAt(ABook, ASheets, I, Nm, Sc, Df);
    if Sc = -2 then Continue;            // 消えたシートの名前
    Body := Copy(Df, 2, MaxInt);
    Body := XlAtToSingle(XlHashToAnchor(XlPrefixLet(XlAddXlfn(Body))));
    Result := Result + '<definedName name="' + XlEsc(Nm, True) + '"';
    if Sc >= 0 then Result := Result + ' localSheetId="' + IntToStr(Sc) + '"';
    if CsNameHidden(ABook, I) then Result := Result + ' hidden="1"';
    Result := Result + '>' + XlEsc(Body) + '</definedName>';
  end;
  if Result <> '' then Result := '<definedNames>' + Result + '</definedNames>';
end;

{ ---- xlsx を読む：ブックの XML・シートの一覧・書式（TCsXlsxSource） ---- }

constructor TCsXlsxSource.Create(const AFileName: string);
var
  AR: TXlReader;
  Wb, Rels: TXMLDocument;
  N, X: TDOMNode;
  I, K: Integer;
  Id, Nm, Tg, St: string;
  RelMap: TStringList;
begin
  inherited Create;
  FNames := TStringList.Create;
  FTargets := TStringList.Create;
  AR := TXlReader.Create;
  FR := AR;
  Wb := nil;
  Rels := nil;
  RelMap := TStringList.Create;
  try
    AR.Unzip(AFileName);
    Wb := AR.Doc('xl/workbook.xml');
    if Wb = nil then raise ECsFormat.Create(rsXlWorkbookXmlIsMissingNot);
    Rels := AR.Doc('xl/_rels/workbook.xml.rels');
    if Rels <> nil then
    begin
      X := Rels.DocumentElement.FirstChild;
      while X <> nil do
      begin
        if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'Relationship') then RelMap.Values[XlAttr(X, 'Id')] := XlAttr(X, 'Target');
        X := X.NextSibling;
      end;
    end;
    N := XlChild(Wb.DocumentElement, 'workbookPr');
    AR.Date1904 := XlAttrBool(N, 'date1904', False);
    N := XlChild(Wb.DocumentElement, 'workbookProtection');
    if (N <> nil) and XlAttrBool(N, 'lockStructure', False) then
    begin
      LockStructure := True;
      BookHash := UpperCase(XlAttr(N, 'workbookPassword'));
    end;
    N := XlChild(Wb.DocumentElement, 'sheets');
    X := nil;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'sheet') then
      begin
        Nm := XlAttr(X, 'name');
        Id := XlAttr(X, 'id');
        if X is TDOMElement then
          for K := 0 to X.Attributes.Length - 1 do
            if XlLocal(X.Attributes[K]) = 'id' then Id := UTF16ToUTF8(X.Attributes[K].NodeValue);
        Tg := RelMap.Values[Id];
        if Tg = '' then Tg := 'worksheets/sheet' + IntToStr(FNames.Count + 1) + '.xml';
        if (Tg <> '') and (Tg[1] = '/') then Tg := Copy(Tg, 2, MaxInt) else Tg := 'xl/' + Tg;
        St := XlAttr(X, 'state', 'visible');
        { 段階 F9：非表示のシートを持つ（Objects に 1 非表示・2 とても非表示） }
        if St = 'hidden' then FNames.AddObject(Nm, TObject(PtrInt(1)))
        else if St = 'veryHidden' then FNames.AddObject(Nm, TObject(PtrInt(2)))
        else FNames.Add(Nm);
        FTargets.Add(Tg);
      end;
      X := X.NextSibling;
    end;
    if FNames.Count = 0 then raise ECsFormat.Create(rsThereIsNoSheet);

    for I := 0 to AR.Files.Count - 1 do
    begin
      Nm := LowerCase(AR.Files[I]);
      if (Pos('xl/charts/', Nm) = 1) and (Pos('.xml', Nm) > 0) and (Pos('_rels', Nm) = 0) then AR.ChartParts.Add(Nm)
      else if (Pos('xl/pivot', Nm) = 1) and (Pos('definition', Nm) > 0) then AR.Report.Add('', rsPivotTables, 1)
      else if Nm = 'xl/vbaproject.bin' then AR.Report.Add('', rsMacros, 1);
    end;
    AR.LoadTheme;
    AR.LoadSharedStrings;
    AR.LoadStyles;
    FWb := Wb;
    Wb := nil;
  finally
    Wb.Free;
    Rels.Free;
    RelMap.Free;
  end;
end;

destructor TCsXlsxSource.Destroy;
begin
  FWb.Free;
  FR.Free;
  FNames.Free;
  FTargets.Free;
  inherited Destroy;
end;

function TCsXlsxSource.GetReport: TCsXlsxReport;
begin
  Result := TXlReader(FR).Report;
end;

function TCsXlsxSource.SheetCount: Integer;
begin
  Result := FNames.Count;
end;

function TCsXlsxSource.SheetName(AIndex: Integer): string;
begin
  Result := FNames[AIndex];
end;

function TCsXlsxSource.FixedName(AIndex: Integer): string;
begin
  Result := FNames[AIndex];
  Result := StringReplace(StringReplace(StringReplace(Result, '/', '_', [rfReplaceAll]), '\', '_', [rfReplaceAll]), ':', '_', [rfReplaceAll]);
  Result := StringReplace(StringReplace(StringReplace(StringReplace(Result, '?', '_', [rfReplaceAll]), '*', '_', [rfReplaceAll]), '[', '_', [rfReplaceAll]), ']', '_', [rfReplaceAll]);
  while (Result <> '') and (Result[1] = '''') do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] = '''') do Delete(Result, Length(Result), 1);
  if UTF8Length(Result) > 31 then Result := UTF8Copy(Result, 1, 31);
  if Trim(Result) = '' then Result := 'Sheet' + IntToStr(AIndex + 1);
end;

function TCsXlsxSource.SheetJson(AIndex, ADefRows, ADefCols: Integer): TJSONObject;
begin
  Result := XlSheetToJson(TXlReader(FR), FTargets[AIndex], FNames[AIndex], ADefRows, ADefCols);
  case PtrInt(FNames.Objects[AIndex]) of
    1: Result.Add('visibility', 'hidden');
    2: Result.Add('visibility', 'veryHidden');
  end;
end;

function TCsXlsxSource.HasNames: Boolean;
begin
  Result := XlChild(TXMLDocument(FWb).DocumentElement, 'definedNames') <> nil;
end;

{ `<definedNames>` を、エンジンの名前にする（規則は調べない。解けない定義も、持つ）。localSheetId は ASheets の番号 }
procedure TCsXlsxSource.LoadNames(ABook: TCsWorkbook; const ASheets: TCsSheetList);
var
  N, X: TDOMNode;
  Nm, Body: string;
  Sc: Integer;
  E: TCsfEngine;
begin
  N := XlChild(TXMLDocument(FWb).DocumentElement, 'definedNames');
  E := ABook.Engine;
  E.ClearNames;
  if N = nil then Exit;
  E.BeginUpdate;
  try
    X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'definedName') then
      begin
        Nm := XlAttr(X, 'name');
        Sc := XlAttrInt(X, 'localSheetId', -1);
        if (Sc >= 0) and (Sc < Length(ASheets)) then Sc := ASheets[Sc].SheetId else Sc := -1;
        Body := Trim(UTF16ToUTF8(X.TextContent));
        if (Nm <> '') and (Body <> '') then
          E.LoadName(Nm, '=' + XlStripXlfn(Body), Sc, XlAttrBool(X, 'hidden', False));
      end;
      X := X.NextSibling;
    end;
  finally
    E.EndUpdate;
  end;
end;

function TCsXlsxSource.TakeReport: TCsXlsxReport;
begin
  { グラフの読み手が開かなかった部品だけ、「持てないもの」に数える }
  if TXlReader(FR).ChartParts.Count > 0 then
    TXlReader(FR).Report.Add('', rsCharts, TXlReader(FR).ChartParts.Count);
  TXlReader(FR).ChartParts.Clear;
  Result := TXlReader(FR).Report;
  TXlReader(FR).Report := nil;
end;

function TCsXlsxSource.DefFontName: string;
begin
  Result := TXlReader(FR).DefFontName;
end;

function TCsXlsxSource.DefFontSize: Double;
begin
  Result := TXlReader(FR).DefFontSize;
end;

{ ---- 画面なしのブック：xlsx ---- }

procedure CsSaveXlsx(ABook: TCsWorkbook; const AFileName: string; const ADefFont: string; ADefSize: Integer);
var
  L: TCsSheetList;
  I: Integer;
begin
  L := ABook.SheetList;
  if Length(L) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  CsWriteXlsx(AFileName, ABook, L, 0, ADefFont, ADefSize);
  for I := 0 to High(L) do L[I].SavedVer := L[I].CurVer;
end;

function CsLoadXlsx(ABook: TCsWorkbook; const AFileName: string): TCsXlsxReport;
var
  Src: TCsXlsxSource;
  Old, New_: TCsSheetList;
  Names: array of string;
  I, N: Integer;
  Js: TJSONObject;
begin
  Src := TCsXlsxSource.Create(AFileName);
  try
    N := Src.SheetCount;
    Old := ABook.SheetList;
    SetLength(New_, N);
    SetLength(Names, N);
    for I := 0 to N - 1 do
    begin
      New_[I] := nil;
      Names[I] := Src.FixedName(I);
    end;
    { 新しいシートを、先に作る。誤りがあれば、作ったものを消して、元のまま }
    try
      for I := 0 to N - 1 do
      begin
        New_[I] := ABook.NewSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, New_[I].RowCount, New_[I].ColCount);
        try
          CsImportSheetData(New_[I], Js, nil);
        finally
          Js.Free;
        end;
      end;
    except
      CsDropNew(ABook, New_);
      raise;
    end;
    CsFinishLoad(ABook, Old, New_, Names);
    Src.LoadNames(ABook, New_);
    ABook.LockStructure := Src.LockStructure;
    ABook.BookHash := Src.BookHash;
    CsResyncBook(ABook, New_, Src.Report);
    for I := 0 to N - 1 do
    begin
      New_[I].SavedVer := New_[I].CurVer;
      New_[I].Changed(dcStructure, CsAllRange);
    end;
    Result := Src.TakeReport;
  finally
    Src.Free;
  end;
end;
