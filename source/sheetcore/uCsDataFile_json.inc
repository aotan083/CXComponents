{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：独自の形式（JSON の木の書き出し・検査・読み込み。設計書 11.1）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  JSON（独自の形式。TCsheet 設計書 11 章）  ===================== }

type
  { 大きな文字列を、少しずつ、ストリームへ書く入れ物 }
  TCsOut = class
  private
    FS: TStream;
    FBuf: string;
  public
    constructor Create(AStream: TStream);
    procedure Add(const S: string);
    procedure Flush;
  end;

constructor TCsOut.Create(AStream: TStream);
begin
  inherited Create;
  FS := AStream;
end;

procedure TCsOut.Add(const S: string);
begin
  FBuf := FBuf + S;
  if Length(FBuf) > 65536 then Flush;
end;

procedure TCsOut.Flush;
begin
  if FBuf <> '' then
  begin
    FS.WriteBuffer(FBuf[1], Length(FBuf));
    FBuf := '';
  end;
end;

function CsJsonStr(const S: string): string;
begin
  Result := '"' + StringToJSONString(S) + '"';
end;

{ 段階 F9：シートの保護の JSON（"protect":{"hash":"…","allow":[…]}） }
function CsProtectJson(AData: TCsSheetData): string;
var
  Po: TCsProtectOption;
  First: Boolean;
begin
  Result := '"protect":{';
  if AData.ProtectHash <> '' then Result := Result + '"hash":' + CsJsonStr(AData.ProtectHash) + ',';
  Result := Result + '"allow":[';
  First := True;
  for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
    if Po in AData.ProtectAllow then
    begin
      if not First then Result := Result + ',';
      Result := Result + CsJsonStr(CsProtectNames[Po]);
      First := False;
    end;
  Result := Result + ']}';
end;

function CsSortedKeys(AMap: TCsIntMap): specialize TArray<Integer>;
begin
  Result := AMap.Keys.ToArray;
  if Length(Result) > 1 then specialize TArrayHelper<Integer>.Sort(Result);
end;

{ この 1 枚を、JSON の文字（オブジェクト 1 つ）にして書く。同じ内容は、いつも同じ文字になる }
procedure CsExportSheetJson(AData: TCsSheetData; AStream: TStream);
var
  O: TCsOut;
  Keys: array of Int64;
  K: Int64;
  I, N, Id, SpR, SpC, SpAc, SpAr: Integer;
  SpF: Boolean;
  Map: array of Integer;         // 元の書式の番号 → ファイルの書式の番号
  Order: array of Integer;       // ファイルの書式の番号 → 元の書式の番号
  CK, RK: specialize TArray<Integer>;
  X: TCsCell;
  Js: TJSONObject;
  Kd: string;
  NCm: Integer;
  RichA: TJSONArray;
  Jo: TJSONObject;

  function Reg(AId: Integer): Integer;
  begin
    if Map[AId] < 0 then
    begin
      Map[AId] := Length(Order);
      SetLength(Order, Length(Order) + 1);
      Order[High(Order)] := AId;
    end;
    Result := Map[AId];
  end;

  procedure IntMap(const AName: string; AMap: TCsIntMap);
  var
    Ks: specialize TArray<Integer>;
    J: Integer;
  begin
    Ks := CsSortedKeys(AMap);
    O.Add('"' + AName + '":{');
    for J := 0 to High(Ks) do
    begin
      if J > 0 then O.Add(',');
      O.Add('"' + IntToStr(Ks[J]) + '":' + IntToStr(AMap[Ks[J]]));
    end;
    O.Add('},');
  end;

  procedure StyleMapOut(const AName: string; AMap: TCsIntMap; const Ks: specialize TArray<Integer>);
  var
    J: Integer;
  begin
    O.Add('"' + AName + '":{');
    for J := 0 to High(Ks) do
    begin
      if J > 0 then O.Add(',');
      O.Add('"' + IntToStr(Ks[J]) + '":' + IntToStr(Reg(AMap[Ks[J]])));
    end;
    O.Add('},');
  end;

  procedure IdList(const AName: string; AMap: TCsIntMap);
  var
    Ks: specialize TArray<Integer>;
    J: Integer;
  begin
    Ks := CsSortedKeys(AMap);
    O.Add('"' + AName + '":[');
    for J := 0 to High(Ks) do
    begin
      if J > 0 then O.Add(',');
      O.Add(IntToStr(Ks[J]));
    end;
    O.Add('],');
  end;

begin
  if AData.StyleCount = 0 then AData.StyleIdOf(CsDefaultStyle);   // 作っただけのシート（書式が 0 個）も書ける
  O := TCsOut.Create(AStream);
  try
    SetLength(Map, AData.StyleCount);
    for I := 0 to High(Map) do Map[I] := -1;
    Reg(0);                                           // 標準の書式が、いつも 0 番
    Reg(AData.SheetStyle);
    CK := CsSortedKeys(AData.ColStyle);
    RK := CsSortedKeys(AData.RowStyle);
    for I := 0 to High(CK) do Reg(AData.ColStyle[CK[I]]);
    for I := 0 to High(RK) do Reg(AData.RowStyle[RK[I]]);
    N := AData.Cells.Count;
    SetLength(Keys, N);
    I := 0;
    for K in AData.Cells.Keys do begin Keys[I] := K; Inc(I); end;
    if N > 1 then specialize TArrayHelper<Int64>.Sort(Keys);
    for I := 0 to N - 1 do Reg(AData.Cells[Keys[I]].Style);
    O.Add('{"name":' + CsJsonStr(AData.Name) + ',"rows":' + IntToStr(AData.RowCount) + ',"cols":' + IntToStr(AData.ColCount) +
      ',"frozenRows":' + IntToStr(AData.FrozenRows) + ',"frozenCols":' + IntToStr(AData.FrozenCols) +
      ',"defaultColWidth":' + IntToStr(AData.DefW) + ',"defaultRowHeight":' + IntToStr(AData.DefH) + ',');
    if AData.ShowGridLines then O.Add('"showGridLines":true,') else O.Add('"showGridLines":false,');
    if AData.ShowHeaders then O.Add('"showHeaders":true,') else O.Add('"showHeaders":false,');
    case AData.Visibility of
      svHidden: O.Add('"visibility":"hidden",');
      svVeryHidden: O.Add('"visibility":"veryHidden",');
    end;
    if AData.SheetProtected then O.Add(CsProtectJson(AData) + ',');
    IntMap('colWidths', AData.ColW);
    IntMap('rowHeights', AData.RowH);
    IdList('hiddenCols', AData.HidCols);
    IdList('hiddenRows', AData.HidRows);
    O.Add('"sheetStyle":' + IntToStr(Reg(AData.SheetStyle)) + ',');
    StyleMapOut('colStyles', AData.ColStyle, CK);
    StyleMapOut('rowStyles', AData.RowStyle, RK);
    { 使っている書式だけ }
    O.Add('"styles":[');
    for I := 0 to High(Order) do
    begin
      if I > 0 then O.Add(',');
      Js := CsStyleToJson(AData.Styles[Order[I]]);
      try
        O.Add(Js.AsJSON);
      finally
        Js.Free;
      end;
    end;
    O.Add('],"cells":[');
    for I := 0 to N - 1 do
    begin
      K := Keys[I];
      X := AData.Cells[K];
      case X.Kind of
        ckText: Kd := 't';
        ckNumber: Kd := 'n';
        ckBool: Kd := 'b';
        ckFormula: Kd := 'f';
        ckError: Kd := 'x';
      else
        Kd := 'e';
      end;
      if I > 0 then O.Add(',');
      O.Add('[' + IntToStr(K div CsMaxCols) + ',' + IntToStr(K mod CsMaxCols) + ',' + CsJsonStr(X.Raw) + ',' +
        IntToStr(Map[X.Style]) + ',"' + Kd + '"');
      if X.Kind in [ckNumber, ckBool, ckFormula] then O.Add(',"' + CsNumToStr(X.Num) + '"');
      if X.Kind = ckFormula then
      begin
        O.Add(',' + IntToStr(Ord(X.CKind)) + ',' + CsJsonStr(X.CText));
        { こぼれ出し：行数・列数・固定か（古いファイルには、ない） }
        if AData.SpillInfo(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), SpR, SpC, SpF) then
          O.Add(',' + IntToStr(SpR) + ',' + IntToStr(SpC) + ',' + IntToStr(Ord(SpF)));
      end
      else if X.SpillOf and AData.SpillAnchor(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), SpAc, SpAr) then
        O.Add(',' + CsJsonStr('@' + CsfColName(SpAc) + IntToStr(SpAr + 1)));
      O.Add(']');
    end;
    O.Add('],"merges":[');
    for I := 0 to AData.MergeCount - 1 do
    begin
      if I > 0 then O.Add(',');
      O.Add('[' + IntToStr(AData.Merges[I].Col1) + ',' + IntToStr(AData.Merges[I].Row1) + ',' + IntToStr(AData.Merges[I].Col2) + ',' +
        IntToStr(AData.Merges[I].Row2) + ']');
    end;
    O.Add(']');
    { 段階 F3：コメント [行, 列, "文字"]（あるときだけ） }
    NCm := 0;
    for I := 0 to N - 1 do
    begin
      X := AData.Cells[Keys[I]];
      if X.Note = '' then Continue;
      if NCm = 0 then O.Add(',"comments":[') else O.Add(',');
      Inc(NCm);
      O.Add('[' + IntToStr(Keys[I] div CsMaxCols) + ',' + IntToStr(Keys[I] mod CsMaxCols) + ',' + CsJsonStr(X.Note) + ']');
    end;
    if NCm > 0 then O.Add(']');
    { 段階 F4：ハイパーリンク [行, 列, "リンク先"]（あるときだけ） }
    NCm := 0;
    for I := 0 to N - 1 do
    begin
      X := AData.Cells[Keys[I]];
      if X.Link = '' then Continue;
      if NCm = 0 then O.Add(',"links":[') else O.Add(',');
      Inc(NCm);
      O.Add('[' + IntToStr(Keys[I] div CsMaxCols) + ',' + IntToStr(Keys[I] mod CsMaxCols) + ',' + CsJsonStr(X.Link) + ']');
    end;
    if NCm > 0 then O.Add(']');
    { 段階 F9：画像（あるときだけ。中身は base64） }
    if AData.ImageCount > 0 then
    begin
      O.Add(',"images":[');
      for I := 0 to AData.ImageCount - 1 do
        with AData.Images[I] do
        begin
          if I > 0 then O.Add(',');
          O.Add('{"col":' + IntToStr(Col) + ',"row":' + IntToStr(Row) + ',"dx":' + IntToStr(DX) + ',"dy":' + IntToStr(DY) +
            ',"w":' + IntToStr(Width) + ',"h":' + IntToStr(Height) + ',"ext":' + CsJsonStr(Ext) + ',"name":' + CsJsonStr(Name) +
            BoolToStr(Layer <> 0, ',"layer":' + IntToStr(Layer), '') + ',"data":"' + EncodeStringBase64(Data) + '"}');
        end;
      O.Add(']');
    end;
    { 段階 F9：リッチテキスト [行, 列, [並び...]]（あるときだけ） }
    NCm := 0;
    for I := 0 to N - 1 do
    begin
      X := AData.Cells[Keys[I]];
      if (X.Rich = '') or (X.Kind <> ckText) then Continue;
      RichA := CsRichToJson(AData.RichAt(Integer(Keys[I] mod CsMaxCols), Integer(Keys[I] div CsMaxCols)));
      try
        if RichA.Count = 0 then Continue;
        if NCm = 0 then O.Add(',"rich":[') else O.Add(',');
        Inc(NCm);
        O.Add('[' + IntToStr(Keys[I] div CsMaxCols) + ',' + IntToStr(Keys[I] mod CsMaxCols) + ',' + RichA.AsJSON + ']');
      finally
        RichA.Free;
      end;
    end;
    if NCm > 0 then O.Add(']');
    { 段階 F5：条件付き書式（優先の順。あるときだけ） }
    if AData.CondCount > 0 then
    begin
      O.Add(',"condFormats":[');
      for I := 0 to AData.CondCount - 1 do
      begin
        if I > 0 then O.Add(',');
        Jo := CsCondToJson(AData.CondRules[I]);
        try
          O.Add(Jo.AsJSON);
        finally
          Jo.Free;
        end;
      end;
      O.Add(']');
    end;
    { 拡張 S1：浮かぶ物・印刷の設定（あるときだけ） }
    if AData.ObjCount > 0 then
    begin
      O.Add(',"objects":[');
      for I := 0 to AData.ObjCount - 1 do
      begin
        if I > 0 then O.Add(',');
        O.Add(AData.Objs[I].ToJsonText);
      end;
      O.Add(']');
    end;
    if not CsIsDefaultPageSetup(AData.PageSetup) then
    begin
      Jo := CsPageSetupToJson(AData.PageSetup);
      try
        O.Add(',"pageSetup":' + Jo.AsJSON);
      finally
        Jo.Free;
      end;
    end;
    O.Add('}');
    O.Flush;
  finally
    O.Free;
  end;
end;

{ ---- 読み込み：すべてを検査してから、入れ替える ---- }

procedure CsBad(const AMsg: string);
begin
  raise ECsFormat.Create(AMsg);
end;

function JsGet(AObj: TJSONObject; const AName: string; ARequired: Boolean): TJSONData;
begin
  Result := AObj.Find(AName);
  if (Result = nil) and ARequired then CsBad(rsMsg + AName + rsIsMissing);
end;

function JsInt(AData: TJSONData; const AWhat: string; AMin, AMax: Int64): Int64;
begin
  if (AData = nil) or not ((AData is TJSONIntegerNumber) or (AData is TJSONInt64Number)) then CsBad(AWhat + rsIsNotAnInteger);
  Result := AData.AsInt64;
  if (Result < AMin) or (Result > AMax) then CsBad(AWhat + rsIsOutOfRange);
end;

function JsObj(AData: TJSONData; const AWhat: string): TJSONObject;
begin
  if (AData = nil) or not (AData is TJSONObject) then CsBad(AWhat + rsIsNotAnObject);
  Result := TJSONObject(AData);
end;

function JsArr(AData: TJSONData; const AWhat: string): TJSONArray;
begin
  if (AData = nil) or not (AData is TJSONArray) then CsBad(AWhat + rsIsNotAnArray);
  Result := TJSONArray(AData);
end;

function JsStr(AData: TJSONData; const AWhat: string): string;
begin
  if (AData = nil) or not (AData is TJSONString) then CsBad(AWhat + rsIsNotAString);
  Result := AData.AsString;
end;

function JsNum(AData: TJSONData; const AWhat: string): Double;
begin
  if AData is TJSONString then
  begin
    if not CsStrToNum(AData.AsString, Result) then CsBad(AWhat + rsIsNotANumber);
  end
  else if AData is TJSONNumber then Result := AData.AsFloat
  else begin Result := 0; CsBad(AWhat + rsIsNotANumber); end;
end;

{ 拡張 S1：読み込んだ物を、記録しないで足す（位置はシートの中に収める） }
procedure CsAddLoadedObj(ASheet: TCsSheetData; AObj: TCsObj);
var
  N: TCsObjs;
begin
  N := System.Copy(ASheet.Objs);
  SetLength(N, Length(N) + 1);
  N[High(N)] := AObj;
  ASheet.Objs := nil;                  // 持ち主を N に移す（SetObjs が前のものを消さないように）
  ASheet.SetObjs(N);
end;

procedure CsImportSheetData(ASheet: TCsSheetData; AData: TJSONObject; ABefore: TCsSheetNotify);
type
  TLCell = record
    Key: Int64;
    Cell: TCsCell;
    StyleIdx: Integer;
    SpAnchor: Int64;                // 子：アンカーのキー（なければ -1）
    SpRows, SpCols: Integer;        // アンカー：こぼれ出しの大きさ
    SpFixed: Boolean;
  end;
var
  Rows, Cols, FR, FC, DW, DH, SS, I, J, N, Idx: Integer;
  ShowG, ShowH: Boolean;
  Vis: TCsSheetVisibility;
  Prot: Boolean;
  PAllow: TCsProtectOptions;
  PHash: string;
  Po: TCsProtectOption;
  PArr: TJSONArray;
  PI_: Integer;
  Styles: array of TCsStyle;
  Cells: array of TLCell;
  CW, RH, CS, RS: array of record K, V: Integer; end;
  HC, HR: array of Integer;
  Mg: array of TCsRange;
  Cm: array of record K: Int64; T: string; end;     // 段階 F3：コメント
  Lk: array of record K: Int64; T: string; end;     // 段階 F4：ハイパーリンク
  Rk: array of record K: Int64; T: string; end;     // 段階 F9：リッチテキスト（CsRichEncode の形）
  Im: TCsImages;                                    // 段階 F9：画像
  ImO: TJSONObject;
  ImX: TCsImage;
  Cf: TCsCondRules;                                  // 段階 F5：条件付き書式
  Cr: TCsCondRule;
  CmX: TCsCell;
  D: TJSONData;
  Arr, One: TJSONArray;
  Ob: TJSONObject;
  Kd: string;
  Lc: TLCell;
  SpPk: Int64;
  Mp: array of Integer;
  R, C, AcC, AcR: Integer;
  NewIds: array of Integer;
  ObX: TCsObj;                                      // 拡張 S1

begin
  if AData = nil then CsBad(rsTheSheetHasNoContent);
  try
    Rows := JsInt(JsGet(AData, 'rows', True), 'rows', 1, CsMaxRows);
    Cols := JsInt(JsGet(AData, 'cols', True), 'cols', 1, CsMaxCols);
    FR := 0; FC := 0; DW := 64; DH := 20; ShowG := True; ShowH := True; Vis := svVisible;
    D := JsGet(AData, 'frozenRows', False); if D <> nil then FR := JsInt(D, 'frozenRows', 0, Rows - 1);
    D := JsGet(AData, 'frozenCols', False); if D <> nil then FC := JsInt(D, 'frozenCols', 0, Cols - 1);
    D := JsGet(AData, 'defaultColWidth', False); if D <> nil then DW := JsInt(D, 'defaultColWidth', 1, 2000);
    D := JsGet(AData, 'defaultRowHeight', False); if D <> nil then DH := JsInt(D, 'defaultRowHeight', 1, 2000);
    D := JsGet(AData, 'showGridLines', False); if D <> nil then ShowG := D.AsBoolean;
    D := JsGet(AData, 'showHeaders', False); if D <> nil then ShowH := D.AsBoolean;
    D := JsGet(AData, 'visibility', False);
    if D <> nil then
    begin
      if D.AsString = 'hidden' then Vis := svHidden
      else if D.AsString = 'veryHidden' then Vis := svVeryHidden;
    end;
    { 段階 F9：シートの保護 }
    Prot := False; PAllow := []; PHash := '';
    D := JsGet(AData, 'protect', False);
    if D <> nil then
    begin
      Prot := True;
      if JsObj(D, 'protect').Find('hash') <> nil then PHash := JsStr(TJSONObject(D).Elements['hash'], 'protect.hash');
      if TJSONObject(D).Find('allow') <> nil then
      begin
        PArr := JsArr(TJSONObject(D).Elements['allow'], 'protect.allow');
        for PI_ := 0 to PArr.Count - 1 do
          for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
            if PArr[PI_].AsString = CsProtectNames[Po] then Include(PAllow, Po);
      end;
    end;
    { 書式 }
    Arr := JsArr(JsGet(AData, 'styles', True), 'styles');
    SetLength(Styles, Arr.Count);
    for I := 0 to Arr.Count - 1 do Styles[I] := CsJsonToStyle(JsObj(Arr[I], 'styles[' + IntToStr(I) + ']'));
    if Length(Styles) = 0 then CsBad(rsThereIsNoStyle);
    SS := JsInt(JsGet(AData, 'sheetStyle', True), 'sheetStyle', 0, High(Styles));
    { セル }
    Arr := JsArr(JsGet(AData, 'cells', True), 'cells');
    SetLength(Cells, Arr.Count);
    for I := 0 to Arr.Count - 1 do
    begin
      One := JsArr(Arr[I], 'cells[' + IntToStr(I) + ']');
      if One.Count < 5 then CsBad('cells[' + IntToStr(I) + ']' + rsIsTooShort);
      R := JsInt(One[0], 'cells[].row', 0, Rows - 1);
      C := JsInt(One[1], 'cells[].col', 0, Cols - 1);
      Lc.Key := Int64(R) * CsMaxCols + C;
      Lc.Cell := Default(TCsCell);
      Lc.SpAnchor := -1;
      Lc.SpRows := 0;
      Lc.SpCols := 0;
      Lc.SpFixed := False;
      Lc.Cell.Raw := JsStr(One[2], 'cells[].raw');
      Lc.StyleIdx := JsInt(One[3], 'cells[].style', 0, High(Styles));
      Kd := JsStr(One[4], 'cells[].kind');
      if Kd = 't' then Lc.Cell.Kind := ckText
      else if Kd = 'e' then Lc.Cell.Kind := ckEmpty
      else if Kd = 'x' then Lc.Cell.Kind := ckError
      else if (Kd = 'n') or (Kd = 'b') or (Kd = 'f') then
      begin
        if Kd = 'n' then Lc.Cell.Kind := ckNumber else if Kd = 'b' then Lc.Cell.Kind := ckBool else Lc.Cell.Kind := ckFormula;
        if One.Count < 6 then CsBad('cells[' + IntToStr(I) + ']' + rsHasNoNumber);
        Lc.Cell.Num := JsNum(One[5], 'cells[].num');
        if Kd = 'f' then
        begin
          if One.Count >= 8 then
          begin
            Lc.Cell.CKind := TCsKind(JsInt(One[6], 'cells[].resultKind', 0, Ord(High(TCsKind))));
            Lc.Cell.CText := JsStr(One[7], 'cells[].resultText');
          end;
          if One.Count >= 11 then
          begin
            Lc.SpRows := JsInt(One[8], 'cells[].spillRows', 1, CsMaxRows);
            Lc.SpCols := JsInt(One[9], 'cells[].spillCols', 1, CsMaxCols);
            Lc.SpFixed := JsInt(One[10], 'cells[].spillFixed', 0, 1) <> 0;
          end;
        end;
      end
      else
        CsBad('cells[' + IntToStr(I) + ']' + rsUnknownKind + Kd + rsMsg2);
      { 子：最後の要素が、アンカーの番地（@B1） }
      if (Lc.Cell.Kind <> ckFormula) and (Lc.Cell.Kind <> ckEmpty) and (One.Count >= 5) and
         (One[One.Count - 1].JSONType = jtString) and (System.Copy(One.Strings[One.Count - 1], 1, 1) = '@') and
         (One.Count > 5) and ((Kd = 't') or (Kd = 'x') or (One.Count > 6)) then
        if CsfParseCell(System.Copy(One.Strings[One.Count - 1], 2, MaxInt), AcC, AcR) then
          Lc.SpAnchor := Int64(AcR) * CsMaxCols + AcC;
      Cells[I] := Lc;
    end;
    { 列幅・行高・非表示・行と列の書式 }
    for J := 0 to 3 do
    begin
      case J of
        0: Ob := JsObj(JsGet(AData, 'colWidths', True), 'colWidths');
        1: Ob := JsObj(JsGet(AData, 'rowHeights', True), 'rowHeights');
        2: Ob := JsObj(JsGet(AData, 'colStyles', True), 'colStyles');
      else
        Ob := JsObj(JsGet(AData, 'rowStyles', True), 'rowStyles');
      end;
      N := Ob.Count;
      case J of
        0: SetLength(CW, N);
        1: SetLength(RH, N);
        2: SetLength(CS, N);
      else
        SetLength(RS, N);
      end;
      for I := 0 to N - 1 do
      begin
        Idx := StrToIntDef(Ob.Names[I], -1);
        if Idx < 0 then CsBad(rsKey + Ob.Names[I] + rsIsNotAnInteger2);
        case J of
          0:
            begin
              if Idx >= Cols then CsBad('colWidths' + rsColumnIsOutOfRange);
              CW[I].K := Idx; CW[I].V := JsInt(Ob.Items[I], 'colWidths', 0, 100000);
            end;
          1:
            begin
              if Idx >= Rows then CsBad('rowHeights' + rsRowIsOutOfRange);
              RH[I].K := Idx; RH[I].V := JsInt(Ob.Items[I], 'rowHeights', 0, 100000);
            end;
          2:
            begin
              if Idx >= Cols then CsBad('colStyles' + rsColumnIsOutOfRange);
              CS[I].K := Idx; CS[I].V := JsInt(Ob.Items[I], 'colStyles', 0, High(Styles));
            end;
        else
          begin
            if Idx >= Rows then CsBad('rowStyles' + rsRowIsOutOfRange);
            RS[I].K := Idx; RS[I].V := JsInt(Ob.Items[I], 'rowStyles', 0, High(Styles));
          end;
        end;
      end;
    end;
    Arr := JsArr(JsGet(AData, 'hiddenCols', True), 'hiddenCols');
    SetLength(HC, Arr.Count);
    for I := 0 to Arr.Count - 1 do HC[I] := JsInt(Arr[I], 'hiddenCols[]', 0, Cols - 1);
    Arr := JsArr(JsGet(AData, 'hiddenRows', True), 'hiddenRows');
    SetLength(HR, Arr.Count);
    for I := 0 to Arr.Count - 1 do HR[I] := JsInt(Arr[I], 'hiddenRows[]', 0, Rows - 1);
    { 結合 }
    D := JsGet(AData, 'merges', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'merges');
      SetLength(Mg, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        One := JsArr(Arr[I], 'merges[]');
        if One.Count < 4 then CsBad('merges[]' + rsIsTooShort);
        Mg[I] := CsRange(JsInt(One[0], 'merges[].col1', 0, Cols - 1), JsInt(One[1], 'merges[].row1', 0, Rows - 1),
          JsInt(One[2], 'merges[].col2', 0, Cols - 1), JsInt(One[3], 'merges[].row2', 0, Rows - 1));
      end;
    end;
    { コメント（段階 F3。古いファイルには、ない） }
    D := JsGet(AData, 'comments', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'comments');
      SetLength(Cm, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        One := JsArr(Arr[I], 'comments[]');
        if One.Count < 3 then CsBad('comments[]' + rsIsTooShort);
        R := JsInt(One[0], 'comments[].row', 0, Rows - 1);
        C := JsInt(One[1], 'comments[].col', 0, Cols - 1);
        Cm[I].K := Int64(R) * CsMaxCols + C;
        Cm[I].T := JsStr(One[2], 'comments[].text');
      end;
    end;
    { ハイパーリンク（段階 F4。古いファイルには、ない） }
    D := JsGet(AData, 'links', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'links');
      SetLength(Lk, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        One := JsArr(Arr[I], 'links[]');
        if One.Count < 3 then CsBad('links[]' + rsIsTooShort);
        R := JsInt(One[0], 'links[].row', 0, Rows - 1);
        C := JsInt(One[1], 'links[].col', 0, Cols - 1);
        Lk[I].K := Int64(R) * CsMaxCols + C;
        Lk[I].T := JsStr(One[2], 'links[].target');
      end;
    end;
    { 画像（段階 F9。古いファイルには、ない）。形式の分からないものは、捨てる }
    Im := nil;
    D := JsGet(AData, 'images', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'images');
      for I := 0 to Arr.Count - 1 do
      begin
        ImO := JsObj(Arr[I], 'images[]');
        ImX := Default(TCsImage);
        ImX.Data := DecodeStringBase64(ImO.Get('data', ''));
        if not CsImageInfo(ImX.Data, ImX.Ext, ImX.Width, ImX.Height) then Continue;
        ImX.Col := EnsureRange(ImO.Get('col', 0), 0, Cols - 1);
        ImX.Row := EnsureRange(ImO.Get('row', 0), 0, Rows - 1);
        ImX.DX := Max(0, ImO.Get('dx', 0));
        ImX.DY := Max(0, ImO.Get('dy', 0));
        ImX.Width := Max(1, ImO.Get('w', ImX.Width));
        ImX.Height := Max(1, ImO.Get('h', ImX.Height));
        ImX.Name := ImO.Get('name', '');
        ImX.Layer := Max(0, ImO.Get('layer', 0));
        SetLength(Im, Length(Im) + 1);
        Im[High(Im)] := ImX;
      end;
    end;
    { リッチテキスト（段階 F9。古いファイルには、ない） }
    D := JsGet(AData, 'rich', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'rich');
      SetLength(Rk, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        One := JsArr(Arr[I], 'rich[]');
        if One.Count < 3 then CsBad('rich[]' + rsIsTooShort);
        R := JsInt(One[0], 'rich[].row', 0, Rows - 1);
        C := JsInt(One[1], 'rich[].col', 0, Cols - 1);
        Rk[I].K := Int64(R) * CsMaxCols + C;
        Rk[I].T := CsRichEncode(CsRichFromJson(JsArr(One[2], 'rich[].runs')));
      end;
    end;
    { 条件付き書式（段階 F5。古いファイルには、ない）。読めない規則・シートの外の規則は、捨てる }
    Cf := nil;
    D := JsGet(AData, 'condFormats', False);
    if D <> nil then
    begin
      Arr := JsArr(D, 'condFormats');
      for I := 0 to Arr.Count - 1 do
        if CsCondFromJson(JsObj(Arr[I], 'condFormats[]'), Cr) and (Cr.Range.Col1 < Cols) and (Cr.Range.Row1 < Rows) then
        begin
          Cr.Range.Col2 := Min(Cr.Range.Col2, Cols - 1);
          Cr.Range.Row2 := Min(Cr.Range.Row2, Rows - 1);
          SetLength(Cf, Length(Cf) + 1);
          Cf[High(Cf)] := Cr;
        end;
    end;
  except
    on E: ECsFormat do raise;
    on E: Exception do raise ECsFormat.Create(E.Message);
  end;
  { ---- ここから、入れ替える（検査は、すべて終わっている） ---- }
  if Assigned(ABefore) then ABefore(ASheet);
  ASheet.ClearUndo(False);
  { 古い式の子を、先に、片付ける（新しい子と、混ざらないように） }
  if (ASheet.Book <> nil) and ASheet.FormulasEnabled then ASheet.Book.Engine.ClearSheet(ASheet.SheetId);
  ASheet.Cells.Clear;
  ASheet.RowStyle.Clear; ASheet.ColStyle.Clear; ASheet.ColW.Clear; ASheet.RowH.Clear; ASheet.HidCols.Clear; ASheet.HidRows.Clear;
  ASheet.AutoH.Clear; ASheet.FitRows.Clear;
  ASheet.MergeCount := 0;
  SetLength(ASheet.Merges, 0);
  ASheet.StyleCount := 0;
  ASheet.StyleIndex.Clear;
  SetLength(ASheet.Styles, 0);
  ASheet.StyleIdOf(CsDefaultStyle);
  SetLength(NewIds, Length(Styles));
  for I := 0 to High(Styles) do NewIds[I] := ASheet.StyleIdOf(Styles[I]);
  ASheet.RowCount := Rows;
  ASheet.ColCount := Cols;
  ASheet.DefW := DW;
  ASheet.DefH := DH;
  ASheet.ShowGridLines := ShowG;
  ASheet.ShowHeaders := ShowH;
  ASheet.Visibility := Vis;
  ASheet.SheetProtected := Prot;
  ASheet.ProtectAllow := PAllow;
  ASheet.ProtectHash := PHash;
  ASheet.SheetStyle := NewIds[SS];
  for I := 0 to High(Cells) do
  begin
    Lc := Cells[I];
    Lc.Cell.Style := NewIds[Lc.StyleIdx];
    ASheet.Cells.AddOrSetValue(Lc.Key, Lc.Cell);
  end;
  { こぼれ出し：アンカーの大きさを持ち、範囲の中の子に、印を付ける（エンジンへは、FormulaResync が渡す） }
  if ASheet.SpillLoad = nil then ASheet.SpillLoad := specialize TDictionary<Int64, Int64>.Create;
  ASheet.SpillLoad.Clear;
  for I := 0 to High(Cells) do
    if (Cells[I].Cell.Kind = ckFormula) and ((Cells[I].SpRows * Cells[I].SpCols > 1) or Cells[I].SpFixed) and
       (Int64(Integer(Cells[I].Key mod CsMaxCols)) + Cells[I].SpCols <= CsMaxCols) and
       (Int64(Integer(Cells[I].Key div CsMaxCols)) + Cells[I].SpRows <= CsMaxRows) then
      ASheet.SpillLoad.AddOrSetValue(Cells[I].Key, ((Int64(Cells[I].SpRows) shl 16) + Cells[I].SpCols) shl 1 + Ord(Cells[I].SpFixed));
  for I := 0 to High(Cells) do
    if Cells[I].SpAnchor >= 0 then
      if ASheet.SpillLoad.TryGetValue(Cells[I].SpAnchor, SpPk) then
      begin
        AcC := Integer(Cells[I].SpAnchor mod CsMaxCols);
        AcR := Integer(Cells[I].SpAnchor div CsMaxCols);
        C := Integer(Cells[I].Key mod CsMaxCols);
        R := Integer(Cells[I].Key div CsMaxCols);
        if (C >= AcC) and (R >= AcR) and (C < AcC + Integer((SpPk shr 1) and $FFFF)) and (R < AcR + Integer(SpPk shr 17)) and
           (Cells[I].Key <> Cells[I].SpAnchor) then
        begin
          Lc := Cells[I];
          Lc.Cell.SpillOf := True;
          Lc.Cell.Style := NewIds[Lc.StyleIdx];
          ASheet.Cells.AddOrSetValue(Lc.Key, Lc.Cell);
        end;
      end;
  for I := 0 to High(CW) do ASheet.ColW.AddOrSetValue(CW[I].K, CW[I].V);
  for I := 0 to High(RH) do ASheet.RowH.AddOrSetValue(RH[I].K, RH[I].V);
  for I := 0 to High(CS) do ASheet.ColStyle.AddOrSetValue(CS[I].K, NewIds[CS[I].V]);
  for I := 0 to High(RS) do ASheet.RowStyle.AddOrSetValue(RS[I].K, NewIds[RS[I].V]);
  for I := 0 to High(HC) do ASheet.HidCols.AddOrSetValue(HC[I], 1);
  for I := 0 to High(HR) do ASheet.HidRows.AddOrSetValue(HR[I], 1);
  SetLength(ASheet.Merges, Length(Mg));
  for I := 0 to High(Mg) do ASheet.Merges[I] := Mg[I];
  ASheet.MergeCount := Length(Mg);
  ASheet.FrozenRows := FR;
  ASheet.FrozenCols := FC;
  ASheet.SetCondRules(Cf);
  for I := 0 to High(Cm) do
  begin
    if Cm[I].T = '' then Continue;
    if not ASheet.Cells.TryGetValue(Cm[I].K, CmX) then
    begin
      CmX := Default(TCsCell);
      CmX.Style := ASheet.BaseStyleId(Integer(Cm[I].K mod CsMaxCols), Integer(Cm[I].K div CsMaxCols));
    end;
    CmX.Note := Cm[I].T;
    ASheet.Cells.AddOrSetValue(Cm[I].K, CmX);
  end;
  for I := 0 to High(Lk) do
  begin
    if Lk[I].T = '' then Continue;
    if not ASheet.Cells.TryGetValue(Lk[I].K, CmX) then
    begin
      CmX := Default(TCsCell);
      CmX.Style := ASheet.BaseStyleId(Integer(Lk[I].K mod CsMaxCols), Integer(Lk[I].K div CsMaxCols));
    end;
    CmX.Link := Lk[I].T;
    ASheet.Cells.AddOrSetValue(Lk[I].K, CmX);
  end;
  ASheet.Images := Im;
  { 拡張 S1：浮かぶ物（登録されていない種類は TCsObjRaw。読めない物は捨てる）・印刷の設定（古いファイルには、ない） }
  ASheet.ClearObjs;
  D := JsGet(AData, 'objects', False);
  if D is TJSONArray then
    for I := 0 to TJSONArray(D).Count - 1 do
      if TJSONArray(D).Items[I] is TJSONObject then
        try
          ObX := CsObjFromJson(TJSONObject(TJSONArray(D).Items[I]));
          CsAddLoadedObj(ASheet, ObX);
        except
          on E: Exception do ;
        end;
  D := JsGet(AData, 'pageSetup', False);
  if D is TJSONObject then ASheet.PageSetup := CsPageSetupFromJson(TJSONObject(D))
  else ASheet.PageSetup := CsDefaultPageSetup;
  for I := 0 to High(Rk) do
  begin
    if (Rk[I].T = '') or not ASheet.Cells.TryGetValue(Rk[I].K, CmX) or (CmX.Kind <> ckText) then Continue;
    CmX.Rich := CsRichEncode(CsRichNormalize(CsRichCellText(CmX), CsRichDecode(Rk[I].T)));
    ASheet.Cells.AddOrSetValue(Rk[I].K, CmX);
  end;
  ASheet.UsedValid := False;
  ASheet.SavedVer := ASheet.CurVer;
end;

{ 本の JSON を読んで、オブジェクトにする。誤りは ECsFormat }
function CsCondToJson(const R: TCsCondRule): TJSONObject;
var
  I: Integer;
  F: TCsStyleFields;
  Sc: TJSONArray;
  Pt: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('ref', CsRangeText(R.Range));
  Result.Add('type', CsCondKindNames[R.Kind]);
  if R.Kind in [cfCellIs, cfText] then Result.Add('op', CsCondOpNames[R.Op]);
  if R.F1 <> '' then Result.Add('f1', R.F1);
  if R.F2 <> '' then Result.Add('f2', R.F2);
  if R.Text <> '' then Result.Add('text', R.Text);
  if R.Kind = cfTop10 then
  begin
    Result.Add('rank', R.Rank);
    Result.Add('bottom', R.Bottom);
    Result.Add('percent', R.Percent);
  end;
  if R.Kind = cfAverage then
  begin
    Result.Add('below', R.Below);
    Result.Add('eqAvg', R.EqualAvg);
  end;
  if R.StopIfTrue then Result.Add('stop', True);
  F := R.Format.Fields;
  if spFontColor in F then Result.Add('fc', Integer(R.Format.Style.FontColor));
  if spFill in F then Result.Add('fill', Integer(R.Format.Style.FillColor));
  if spBold in F then Result.Add('b', R.Format.Style.Bold);
  if spItalic in F then Result.Add('i', R.Format.Style.Italic);
  if spUnderline in F then Result.Add('u', Ord(R.Format.Style.Underline));
  if spStrike in F then Result.Add('s', R.Format.Style.Strike);
  if R.Kind = cfColorScale then
  begin
    Sc := TJSONArray.Create;
    for I := 0 to Min(R.ScaleN, 3) - 1 do
    begin
      Pt := TJSONObject.Create;
      Pt.Add('t', CsScaleKindNames[R.Scale[I].Kind]);
      Pt.Add('v', R.Scale[I].Value);
      Pt.Add('c', Integer(R.Scale[I].Color));
      Sc.Add(Pt);
    end;
    Result.Add('scale', Sc);
  end;
  { F5 の残り：データバー・アイコンセット }
  if R.Kind in [cfDataBar, cfIconSet] then
  begin
    Sc := TJSONArray.Create;
    for I := 0 to Min(R.ScaleN, 5) - 1 do
    begin
      Pt := TJSONObject.Create;
      Pt.Add('t', CsScaleKindNames[R.Scale[I].Kind]);
      Pt.Add('v', R.Scale[I].Value);
      if R.Scale[I].Gt then Pt.Add('gt', True);
      Sc.Add(Pt);
    end;
    Result.Add('scale', Sc);
    if R.Kind = cfDataBar then
    begin
      Result.Add('barColor', Integer(R.BarColor));
      Result.Add('minLen', R.BarMinLen);
      Result.Add('maxLen', R.BarMaxLen);
    end
    else
    begin
      Result.Add('icons', CsIconSetNames[R.Icons]);
      if R.Reverse then Result.Add('reverse', True);
    end;
    if R.HideValue then Result.Add('hideValue', True);
  end;
end;

function CsCondFromJson(O: TJSONObject; out R: TCsCondRule): Boolean;
var
  K: TCsCondKind;
  Op: TCsCondOp;
  Sk: TCsScaleKind;
  Rg: TCsRange;
  S: string;
  D: TJSONData;
  Pt: TJSONObject;
  I, U: Integer;
  Found: Boolean;
  Ic: TCsIconSet;
begin
  Result := False;
  R := Default(TCsCondRule);
  if not CsRangeFromText(O.Get('ref', ''), Rg) then Exit;
  S := O.Get('type', '');
  Found := False;
  for K := Low(TCsCondKind) to High(TCsCondKind) do
    if CsCondKindNames[K] = S then begin Found := True; Break; end;
  if not Found then Exit;
  R := CsCondRule(K, Rg);
  S := O.Get('op', '');
  for Op := Low(TCsCondOp) to High(TCsCondOp) do
    if CsCondOpNames[Op] = S then R.Op := Op;
  R.F1 := O.Get('f1', '');
  R.F2 := O.Get('f2', '');
  R.Text := O.Get('text', '');
  R.Rank := O.Get('rank', 10);
  R.Bottom := O.Get('bottom', False);
  R.Percent := O.Get('percent', False);
  R.Below := O.Get('below', False);
  R.EqualAvg := O.Get('eqAvg', False);
  R.StopIfTrue := O.Get('stop', False);
  if O.Find('fc') <> nil then begin Include(R.Format.Fields, spFontColor); R.Format.Style.FontColor := TCsColor(O.Get('fc', 0)); end;
  if O.Find('fill') <> nil then begin Include(R.Format.Fields, spFill); R.Format.Style.FillColor := TCsColor(O.Get('fill', 0)); end;
  if O.Find('b') <> nil then begin Include(R.Format.Fields, spBold); R.Format.Style.Bold := O.Get('b', False); end;
  if O.Find('i') <> nil then begin Include(R.Format.Fields, spItalic); R.Format.Style.Italic := O.Get('i', False); end;
  if O.Find('u') <> nil then
  begin
    Include(R.Format.Fields, spUnderline);
    U := O.Get('u', 0);
    if (U >= Ord(Low(TCsUnderline))) and (U <= Ord(High(TCsUnderline))) then R.Format.Style.Underline := TCsUnderline(U);
  end;
  if O.Find('s') <> nil then begin Include(R.Format.Fields, spStrike); R.Format.Style.Strike := O.Get('s', False); end;
  if K = cfColorScale then
  begin
    D := O.Find('scale');
    if not (D is TJSONArray) or (TJSONArray(D).Count < 2) then Exit;
    R.ScaleN := Min(TJSONArray(D).Count, 3);
    for I := 0 to R.ScaleN - 1 do
    begin
      if not (TJSONArray(D)[I] is TJSONObject) then Exit;
      Pt := TJSONObject(TJSONArray(D)[I]);
      R.Scale[I].Kind := skNum;
      S := Pt.Get('t', '');
      for Sk := Low(TCsScaleKind) to High(TCsScaleKind) do
        if CsScaleKindNames[Sk] = S then R.Scale[I].Kind := Sk;
      D := Pt.Find('v');
      if D is TJSONNumber then R.Scale[I].Value := D.AsFloat else R.Scale[I].Value := 0;
      R.Scale[I].Color := TCsColor(Pt.Get('c', 0));
      D := O.Find('scale');
    end;
  end;
  if K in [cfDataBar, cfIconSet] then
  begin
    if K = cfIconSet then
    begin
      S := O.Get('icons', '');
      Found := False;
      for Ic := Low(TCsIconSet) to High(TCsIconSet) do
        if CsIconSetNames[Ic] = S then begin CsSetIcons(R, Ic); Found := True; end;
      if not Found then Exit;
      R.Reverse := O.Get('reverse', False);
    end
    else
    begin
      R.BarColor := TCsColor(O.Get('barColor', Integer(R.BarColor)));
      R.BarMinLen := O.Get('minLen', 10);
      R.BarMaxLen := O.Get('maxLen', 90);
    end;
    R.HideValue := O.Get('hideValue', False);
    D := O.Find('scale');
    if not (D is TJSONArray) or (TJSONArray(D).Count <> R.ScaleN) then Exit;
    for I := 0 to R.ScaleN - 1 do
    begin
      if not (TJSONArray(D)[I] is TJSONObject) then Exit;
      Pt := TJSONObject(TJSONArray(D)[I]);
      R.Scale[I].Kind := skNum;
      S := Pt.Get('t', '');
      for Sk := Low(TCsScaleKind) to High(TCsScaleKind) do
        if CsScaleKindNames[Sk] = S then R.Scale[I].Kind := Sk;
      if Pt.Find('v') is TJSONNumber then R.Scale[I].Value := Pt.Find('v').AsFloat else R.Scale[I].Value := 0;
      R.Scale[I].Gt := Pt.Get('gt', False);
    end;
  end;
  Result := True;
end;

function CsParseDoc(AStream: TStream): TJSONObject;
var
  D: TJSONData;
  V: Int64;
begin
  Result := nil;
  if not CsIsCxls(AStream) then CsBad(rsNotACxlsFile);
  D := CsReadCxls(AStream);
  if not (D is TJSONObject) then begin D.Free; raise ECsFormat.Create(rsTheCxlsContentIsNotValid); end;
  try
    if (TJSONObject(D).Find('format') = nil) or (TJSONObject(D).Find('format').AsString <> 'CXSheet') then CsBad(rsNotACXSheetFile);
    V := JsInt(JsGet(TJSONObject(D), 'version', True), 'version', 1, MaxInt);
    if V > 1 then CsBad(rsFileOfANewerVersion + IntToStr(V) + rsMsg3);
    if JsArr(JsGet(TJSONObject(D), 'sheets', True), 'sheets').Count = 0 then CsBad(rsThereIsNoSheet);
  except
    D.Free;
    raise;
  end;
  Result := TJSONObject(D);
end;

procedure CsImportSheetJson(ASheet: TCsSheetData; AData: TJSONObject);
begin
  CsImportSheetData(ASheet, AData, nil);
  ASheet.Changed(dcStructure, CsAllRange);
end;

{ シート名の決まり（TCsheet 設計書 10.1・18.5）：1〜31 文字・\ / ? * [ ] : は使えない・最初と最後に ' は付けない }
function CsIsValidSheetName(const AName: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (AName = '') or (Trim(AName) = '') or (UTF8Length(AName) > 31) then Exit;
  for I := 1 to Length(AName) do
    if AName[I] in ['\', '/', '?', '*', '[', ']', ':'] then Exit;
  if (AName[1] = '''') or (AName[Length(AName)] = '''') then Exit;
  Result := True;
end;

procedure CsSaveSheet(ASheet: TCsSheetData; AStream: TStream);
var
  S, Nm: string;
  M: TMemoryStream;
begin
  Nm := ASheet.Name;
  if Nm = '' then ASheet.Name := 'Sheet1';
  M := nil;
  try
    M := TMemoryStream.Create;
    S := '{"format":"CXSheet","version":1,"sheets":[';
    M.WriteBuffer(S[1], Length(S));
    CsExportSheetJson(ASheet, M);
    S := ']}';
    M.WriteBuffer(S[1], Length(S));
    CsJsonTextToCxls(M, AStream);
  finally
    M.Free;
    ASheet.Name := Nm;
  end;
  ASheet.SavedVer := ASheet.CurVer;
end;

procedure CsLoadSheet(ASheet: TCsSheetData; AStream: TStream);
var
  D, Sh: TJSONObject;
  Bad, Un: Integer;
begin
  D := CsParseDoc(AStream);
  try
    Sh := JsObj(JsArr(JsGet(D, 'sheets', True), 'sheets')[0], 'sheets[0]');
    CsImportSheetData(ASheet, Sh, nil);
    if Sh.Find('name') is TJSONString then ASheet.Name := Sh.Strings['name'];
  finally
    D.Free;
  end;
  ASheet.FormulaResync(True, Bad, Un);
  ASheet.Changed(dcStructure, CsAllRange);
end;

procedure CsSaveSheetFile(ASheet: TCsSheetData; const AFileName: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmCreate);
  try
    CsSaveSheet(ASheet, F);
  finally
    F.Free;
  end;
end;

procedure CsLoadSheetFile(ASheet: TCsSheetData; const AFileName: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    CsLoadSheet(ASheet, F);
  finally
    F.Free;
  end;
end;
