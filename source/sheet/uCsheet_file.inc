{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  保存・読み込み（JSON・CSV。設計書 11 章）。中身は、データ層（uCsDataFile。段階 D8）。ここは、画面の後始末 }

{ データ層の色を、画面の設定に合わせる（initialization で置く） }
function CsheetColorToRGB(AColor: TCsColor): TCsColor;
begin
  Result := ColorToRGB(AColor);
end;

{ この 1 枚を、JSON の文字（オブジェクト 1 つ）にして書く }
procedure TCsheet.ExportJson(AStream: TStream);
begin
  CsExportSheetJson(FData, AStream);
end;

{ 読み込み：検査が通ったあと、入れ替える前に（データ層から呼ばれる） }
procedure TCsheet.ImportBefore(AData: TCsSheetData);
begin
  if FMode <> smReady then CancelEdit;
  ClearUndo;
  FData.FrozenRows := 0;
  FData.FrozenCols := 0;
  FixFrozen;
end;

procedure TCsheet.ImportJson(AData: TJSONObject);
var
  XBad, XUn: Integer;
  OldH, NewH: Boolean;
begin
  OldH := FData.ShowHeaders;
  CsImportSheetData(FData, AData, @ImportBefore);       // 誤りは ECsFormat（シートは元のまま）
  RowCount := FData.RowCount + 1;
  ColCount := FData.ColCount + 1;
  NewH := FData.ShowHeaders;
  if NewH <> OldH then
  begin
    FData.ShowHeaders := OldH;
    ShowHeaders := NewH;
  end;
  FixFrozen;
  AfterStructure;
  Select_(0, 0, 0, 0, False, False);
  EnsureVisible(0, 0);
  SetModifiedProp(False);
  if BookOf = nil then FormulaResync(True, XBad, XUn);      // ブックの中のシートは、ブックが、全部読んでから合わせる
  FData.Changed(dcStructure, CsAllRange);
end;

{ ---- ファイル全体（独自の形式。1 枚だけの本として） ---- }

procedure TCsheet.SaveToStream(AStream: TStream);
begin
  CsSaveSheet(FData, AStream);
  SetModifiedProp(False);
end;

procedure TCsheet.LoadFromStream(AStream: TStream);
var
  D: TJSONObject;
  Sh: TJSONObject;
begin
  D := CsParseDoc(AStream);
  try
    Sh := JsObj(JsArr(JsGet(D, 'sheets', True), 'sheets')[0], 'sheets[0]');
    ImportJson(Sh);
    if Sh.Find('name') is TJSONString then FData.Name := Sh.Strings['name'];
  finally
    D.Free;
  end;
end;

procedure CsheetFileKindOnly(const AFileName: string);
begin
  if not (CsFileKindOf(AFileName) in [fkCxls, fkCsv]) then
    raise ECsFormat.Create(rsASingleSheetCanBeSaved + ExtractFileExt(AFileName));
end;

procedure TCsheet.SaveToFile(const AFileName: string);
var
  F: TFileStream;
begin
  CsheetFileKindOnly(AFileName);
  if CsFileKindOf(AFileName) = fkCsv then
  begin
    SaveToCsv(AFileName);
    Exit;
  end;
  F := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(F);
  finally
    F.Free;
  end;
end;

procedure TCsheet.LoadFromFile(const AFileName: string);
var
  F: TFileStream;
begin
  CsheetFileKindOnly(AFileName);
  if CsFileKindOf(AFileName) = fkCsv then
  begin
    LoadFromCsv(AFileName);
    Exit;
  end;
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(F);
  finally
    F.Free;
  end;
end;

{ ---- CSV（設計書 11.2） ---- }

procedure TCsheet.SaveToCsv(const AFileName: string; const ARange: TCsRange; AEncoding: TCsEncoding);
begin
  CheckRange(ARange);
  CsSaveCsv(FData, AFileName, ARange, AEncoding);
end;

procedure TCsheet.SaveToCsv(const AFileName: string; AEncoding: TCsEncoding);
begin
  CsSaveCsv(FData, AFileName, AEncoding);
end;

function TCsheet.LoadFromCsv(const AFileName: string; AStartCol, AStartRow: Integer; AEncoding: TCsEncoding): Integer;
var
  Box: TCsRange;
  Any: Boolean;
begin
  CheckCell(AStartCol, AStartRow);
  if FMode <> smReady then CommitEdit;
  if FStrict then Result := CsLoadCsvEx(FData, AFileName, AStartCol, AStartRow, AEncoding, Today, @StrictCheck, Box, Any)
  else Result := CsLoadCsvEx(FData, AFileName, AStartCol, AStartRow, AEncoding, Today, nil, Box, Any);
  if Any then
  begin
    FitRowsOf(Box);
    SetModified(True);
    Select_(Box.Col1, Box.Row1, Box.Col2, Box.Row2, False, False);
    FData.Changed(dcStructure, CsAllRange);
    if Assigned(FOnRangeChange) then FOnRangeChange(Self, Box);
  end;
end;

{ ---- TCsheetBook：全シート ---- }

{ シートのデータの並び（タブの順） }
function TCsheetBook.DataList: TCsSheetList;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, FSheets.Count);
  for I := 0 to FSheets.Count - 1 do Result[I] := TCsheet(FSheets[I]).FData;
end;

procedure TCsheetBook.SaveToStream(AStream: TStream);
var
  I: Integer;
begin
  CsWriteBook(FDom, DataList, FActive, AStream);
  for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).Modified := False;
end;

procedure TCsheetBook.LoadFromStream(AStream: TStream);
var
  D: TJSONObject;
  Arr: TJSONArray;
  I, OldCount, NewCount, Act: Integer;
  Names: array of string;
  Sh: TCsheet;
begin
  D := CsParseDoc(AStream);
  try
    Arr := JsArr(JsGet(D, 'sheets', True), 'sheets');
    NewCount := Arr.Count;
    SetLength(Names, NewCount);
    for I := 0 to NewCount - 1 do
    begin
      Names[I] := JsStr(JsGet(JsObj(Arr[I], 'sheets[]'), 'name', True), 'name');
      if not IsValidSheetName(Names[I]) then CsBad(rsSheetName + Names[I] + rsIsNotValid);
    end;
    OldCount := FSheets.Count;
    { 新しいシートを、先に作る。1 枚でも誤りがあれば、作ったものを消して、元のまま }
    Inc(FNoRewrite);
    try
      try
        for I := 0 to NewCount - 1 do
        begin
          BusyStep(I, NewCount);
          Sh := AddSheet('~load' + IntToStr(I));
          Sh.ImportJson(JsObj(Arr[I], 'sheets[]'));
        end;
      except
        while FSheets.Count > OldCount do DeleteSheet(FSheets.Count - 1);
        raise;
      end;
      while FSheets.Count > NewCount do DeleteSheet(0);
      for I := 0 to NewCount - 1 do RenameSheet(I, Names[I]);
    finally
      Dec(FNoRewrite);
    end;
    LoadJsonNames(D);
    ResyncFormulas(nil);
    Act := 0;
    if D.Find('active') is TJSONIntegerNumber then Act := EnsureRange(D.Integers['active'], 0, NewCount - 1);
    SyncVisibility;
    ActiveIndex := Act;
  finally
    D.Free;
  end;
end;

procedure TCsheetBook.SaveToFile(const AFileName: string; out AReport: TCsXlsxReport);
var
  F: TFileStream;
begin
  AReport := nil;
  BusyBegin(True);
  try
  case CsFileKindOf(AFileName) of          // 知らない拡張子は、ファイルを作る前に ECsFormat
    fkCxls:
      begin
        F := TFileStream.Create(AFileName, fmCreate);
        try
          SaveToStream(F);
        finally
          F.Free;
        end;
      end;
    fkXlsx: SaveToXlsx(AFileName);
    fkOds: SaveToOds(AFileName);
    fkXls: SaveToXls(AFileName, AReport);
    fkCsv: Sheets[FActive].SaveToCsv(AFileName);
    fkHtml: SaveToHtml(AFileName, AReport);
    fkMarkdown: SaveToMarkdown(AFileName, AReport);
    fkWiki: SaveToWiki(AFileName, AReport);
  end;
  finally
    BusyEnd;
  end;
end;

procedure TCsheetBook.SaveToFile(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  SaveToFile(AFileName, R);
  R.Free;
end;

{ 読み込み中は、今見えているシートを隠す（読み込みの間は、画面を描き直せない。シートのスクロールバーだけが、
  OS に先に描かれて、空の枠の上に出てしまうのを防ぐ）。終わったら、今のシートだけを見せる }
procedure TCsheetBook.LoadFromFile(const AFileName: string; out AReport: TCsXlsxReport);
var
  I: Integer;
begin
  for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).Visible := False;
  BusyBegin(False);
  try
    LoadFromFileCore(AFileName, AReport);
  finally
    BusyEnd;
    for I := 0 to FSheets.Count - 1 do
      TCsheet(FSheets[I]).Visible := (I = FActive);        // 今のシートだけを見せる（始めから隠れていたときも）
  end;
end;

procedure TCsheetBook.LoadFromFileCore(const AFileName: string; out AReport: TCsXlsxReport);
var
  F: TFileStream;
begin
  AReport := nil;
  case CsFileKindOf(AFileName) of
    fkCxls:
      begin
        F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
        try
          LoadFromStream(F);
        finally
          F.Free;
        end;
      end;
    fkXlsx: LoadFromXlsx(AFileName, AReport);
    fkOds: LoadFromOds(AFileName, AReport);
    fkXls: LoadFromXls(AFileName, AReport);
    fkCsv: Sheets[FActive].LoadFromCsv(AFileName);
    fkHtml: LoadFromHtml(AFileName, AReport);
    fkMarkdown: LoadFromMarkdown(AFileName, AReport);
    fkWiki: LoadFromWiki(AFileName, AReport);
  end;
end;

procedure TCsheetBook.LoadFromFile(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromFile(AFileName, R);
  R.Free;
end;

{ ---------- 名前の定義（E15）。中身は、データ層（CsNamesJson・CsLoadJsonNames） ---------- }

function TCsheetBook.NamesJson: string;
begin
  if FDom = nil then Result := '' else Result := CsNamesJson(FDom, DataList);
end;

procedure TCsheetBook.LoadJsonNames(AData: TObject);
var
  D: TJSONObject;
begin
  D := TJSONObject(AData);
  if (FDom = nil) and not (D.Find('names') is TJSONArray) and not (D.Find('bookProtect') is TJSONObject) then Exit;
  EnsureDomain;
  CsLoadJsonNames(FDom, DataList, D);
end;
