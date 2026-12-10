{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：名前の定義の JSON と、ブック（全シート）の保存・読み込み（独自の形式）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ ---------- 名前の定義（E15）：`"names":[[名前, 範囲, 定義], …]`。範囲は -1 = ブック全体・0 から = シートの番号。
  非表示の名前は、4 つ目に 1 ---------- }

procedure CsNameAt(ABook: TCsWorkbook; const ASheets: TCsSheetList; AIndex: Integer; out AName: string;
  out AScopeIndex: Integer; out ADef: string);
var
  Sc, I: Integer;
  Hd: Boolean;
begin
  ABook.Engine.NameAt(AIndex, AName, Sc, ADef, Hd);
  AScopeIndex := -1;
  if Sc < 0 then Exit;
  AScopeIndex := -2;
  for I := 0 to High(ASheets) do
    if ASheets[I].SheetId = Sc then
    begin
      AScopeIndex := I;
      Exit;
    end;
end;

function CsNameHidden(ABook: TCsWorkbook; AIndex: Integer): Boolean;
var
  Nm, Df: string;
  Sc: Integer;
begin
  ABook.Engine.NameAt(AIndex, Nm, Sc, Df, Result);
end;

function CsNamesJson(ABook: TCsWorkbook; const ASheets: TCsSheetList): string;
var
  I, Sc: Integer;
  Nm, Df: string;
  First: Boolean;
begin
  Result := '';
  if (ABook = nil) or (ABook.Engine.NameCount = 0) then Exit;
  Result := ',"names":[';
  First := True;
  for I := 0 to ABook.Engine.NameCount - 1 do
  begin
    CsNameAt(ABook, ASheets, I, Nm, Sc, Df);
    if Sc = -2 then Continue;
    if not First then Result := Result + ',';
    First := False;
    Result := Result + '[' + CsJsonStr(Nm) + ',' + IntToStr(Sc) + ',' + CsJsonStr(Df);
    if CsNameHidden(ABook, I) then Result := Result + ',1';
    Result := Result + ']';
  end;
  Result := Result + ']';
end;

procedure CsLoadJsonNames(ABook: TCsWorkbook; const ASheets: TCsSheetList; AData: TJSONObject);
var
  Arr, It: TJSONArray;
  I, Sc: Integer;
  E: TCsfEngine;
  Hd: Boolean;
begin
  { 段階 F9：ブックの保護（名前と一緒に、ブックの値として読む） }
  ABook.LockStructure := AData.Find('bookProtect') is TJSONObject;
  ABook.BookHash := '';
  if ABook.LockStructure then ABook.BookHash := TJSONObject(AData.Find('bookProtect')).Get('hash', '');
  E := ABook.Engine;
  E.ClearNames;
  if not (AData.Find('names') is TJSONArray) then Exit;
  Arr := TJSONArray(AData.Find('names'));
  E.BeginUpdate;
  try
    for I := 0 to Arr.Count - 1 do
    begin
      It := JsArr(Arr[I], 'names[]');
      if It.Count < 3 then CsBad(rsADefinedNameIsNotValid);
      Sc := Integer(JsInt(It[1], 'names[]', -1, Length(ASheets) - 1));
      if Sc >= 0 then Sc := ASheets[Sc].SheetId;
      Hd := (It.Count >= 4) and (It[3].JSONType = jtNumber) and (It[3].AsInteger = 1);
      E.LoadName(JsStr(It[0], 'names[]'), JsStr(It[2], 'names[]'), Sc, Hd);
    end;
  finally
    E.EndUpdate;
  end;
end;

{ ---- ブック：全シート ---- }

procedure CsWriteBookJson(ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer; AStream: TStream);
var
  S: string;
  I: Integer;
begin
  S := '{"format":"CXSheet","version":1,"active":' + IntToStr(AActive) + ',"sheets":[';
  AStream.WriteBuffer(S[1], Length(S));
  for I := 0 to High(ASheets) do
  begin
    if I > 0 then begin S := ','; AStream.WriteBuffer(S[1], 1); end;
    CsExportSheetJson(ASheets[I], AStream);
  end;
  S := ']' + CsNamesJson(ABook, ASheets);
  { 段階 F9：ブックの保護 }
  if (ABook <> nil) and ABook.LockStructure then
  begin
    S := S + ',"bookProtect":{';
    if ABook.BookHash <> '' then S := S + '"hash":' + CsJsonStr(ABook.BookHash);
    S := S + '}';
  end;
  S := S + '}';
  AStream.WriteBuffer(S[1], Length(S));
end;

procedure CsWriteBook(ABook: TCsWorkbook; const ASheets: TCsSheetList; AActive: Integer; AStream: TStream);
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    CsWriteBookJson(ABook, ASheets, AActive, M);
    CsJsonTextToCxls(M, AStream);
  finally
    M.Free;
  end;
end;

procedure CsResyncBook(ABook: TCsWorkbook; const ASheets: TCsSheetList; AReport: TCsXlsxReport);
var
  I, Bad, Un: Integer;
begin
  for I := 0 to High(ASheets) do
  begin
    ASheets[I].FormulaResync(False, Bad, Un);
    if AReport <> nil then
    begin
      if Bad > 0 then AReport.Add(ASheets[I].Name, rsFormulasUnsupportedReferencesOr, Bad);
      if Un > 0 then AReport.Add(ASheets[I].Name, rsFormulasUnsupportedFunctions, Un);
    end;
  end;
  if ABook <> nil then ABook.Engine.Calculate;
end;

procedure CsSaveBook(ABook: TCsWorkbook; AStream: TStream);
var
  L: TCsSheetList;
  I: Integer;
begin
  L := ABook.SheetList;
  if Length(L) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  CsWriteBook(ABook, L, 0, AStream);
  for I := 0 to High(L) do L[I].SavedVer := L[I].CurVer;
end;

{ 読み込みの終わり：新しいシートだけにする（前のシートを外す）・名前を付ける・式を合わせる }
procedure CsFinishLoad(ABook: TCsWorkbook; const AOld, ANew: TCsSheetList; const ANames: array of string);
var
  I: Integer;
begin
  for I := 0 to High(AOld) do ABook.DropSheet(AOld[I]);
  for I := 0 to High(ANew) do ANew[I].Name := ANames[I];
end;

procedure CsDropNew(ABook: TCsWorkbook; const ANew: TCsSheetList);
var
  I: Integer;
begin
  for I := 0 to High(ANew) do
    if ANew[I] <> nil then ABook.DropSheet(ANew[I]);
end;

procedure CsLoadBook(ABook: TCsWorkbook; AStream: TStream);
var
  D: TJSONObject;
  Arr: TJSONArray;
  I, N: Integer;
  Names: array of string;
  Old, New_: TCsSheetList;
begin
  D := CsParseDoc(AStream);
  try
    Arr := JsArr(JsGet(D, 'sheets', True), 'sheets');
    N := Arr.Count;
    SetLength(Names, N);
    for I := 0 to N - 1 do
    begin
      Names[I] := JsStr(JsGet(JsObj(Arr[I], 'sheets[]'), 'name', True), 'name');
      if not CsIsValidSheetName(Names[I]) then CsBad(rsSheetName + Names[I] + rsIsNotValid);
    end;
    Old := ABook.SheetList;
    SetLength(New_, N);
    for I := 0 to N - 1 do New_[I] := nil;
    { 新しいシートを、先に作る。1 枚でも誤りがあれば、作ったものを消して、元のまま }
    try
      for I := 0 to N - 1 do
      begin
        New_[I] := ABook.NewSheet('~load' + IntToStr(I));
        CsImportSheetData(New_[I], JsObj(Arr[I], 'sheets[]'), nil);
      end;
    except
      CsDropNew(ABook, New_);
      raise;
    end;
    CsFinishLoad(ABook, Old, New_, Names);
    CsLoadJsonNames(ABook, New_, D);
    CsResyncBook(ABook, New_, nil);
    for I := 0 to N - 1 do
    begin
      New_[I].SavedVer := New_[I].CurVer;
      New_[I].Changed(dcStructure, CsAllRange);
    end;
  finally
    D.Free;
  end;
end;

function CsFileKindOf(const AFileName: string): TCsFileKind;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  if E = '.cxls' then Result := fkCxls
  else if E = '.xlsx' then Result := fkXlsx
  else if E = '.xls' then Result := fkXls
  else if E = '.ods' then Result := fkOds
  else if E = '.csv' then Result := fkCsv
  else if (E = '.html') or (E = '.htm') then Result := fkHtml
  else if (E = '.md') or (E = '.markdown') then Result := fkMarkdown
  else if E = '.wiki' then Result := fkWiki
  else raise ECsFormat.Create(rsTheExtension + ExtractFileExt(AFileName) +
    rsIsNotSupportedCxlsXlsxXls);
end;

procedure CsSaveBookFile(ABook: TCsWorkbook; const AFileName: string; out AReport: TCsXlsxReport);
var
  F: TFileStream;
  L: TCsSheetList;
  K: TCsFileKind;
begin
  AReport := nil;
  K := CsFileKindOf(AFileName);                // 知らない拡張子は、ファイルを作る前に断る
  L := ABook.SheetList;
  if Length(L) = 0 then raise ECsFormat.Create(rsThereIsNoSheet);
  case K of
    fkCxls:
      begin
        F := TFileStream.Create(AFileName, fmCreate);
        try
          CsSaveBook(ABook, F);
        finally
          F.Free;
        end;
      end;
    fkXlsx: CsSaveXlsx(ABook, AFileName);
    fkOds: CsSaveOds(ABook, AFileName);
    fkXls: AReport := CsSaveXls(ABook, AFileName);
    fkCsv: CsSaveCsv(L[0], AFileName);
    fkHtml: AReport := CsSaveHtml(L[0], AFileName);
    fkMarkdown: AReport := CsSaveMarkdown(L[0], AFileName);
    fkWiki: AReport := CsSaveWiki(L[0], AFileName);
  end;
end;

procedure CsSaveBookFile(ABook: TCsWorkbook; const AFileName: string);
var
  R: TCsXlsxReport;
begin
  CsSaveBookFile(ABook, AFileName, R);
  R.Free;
end;

procedure CsLoadBookFile(ABook: TCsWorkbook; const AFileName: string; out AReport: TCsXlsxReport);
var
  F: TFileStream;
  L: TCsSheetList;
  K: TCsFileKind;
begin
  AReport := nil;
  K := CsFileKindOf(AFileName);
  case K of
    fkCxls:
      begin
        F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
        try
          CsLoadBook(ABook, F);
        finally
          F.Free;
        end;
      end;
    fkXlsx: AReport := CsLoadXlsx(ABook, AFileName);
    fkOds: AReport := CsLoadOds(ABook, AFileName);
    fkXls: AReport := CsLoadXls(ABook, AFileName);
    fkCsv:
      begin
        L := ABook.SheetList;
        if Length(L) = 0 then CsLoadCsv(ABook.NewSheet('Sheet1'), AFileName)
        else CsLoadCsv(L[0], AFileName);
      end;
    fkHtml: AReport := CsLoadHtml(ABook, AFileName);
    fkMarkdown: AReport := CsLoadMarkdown(ABook, AFileName);
    fkWiki: AReport := CsLoadWiki(ABook, AFileName);
  end;
end;

procedure CsLoadBookFile(ABook: TCsWorkbook; const AFileName: string);
var
  R: TCsXlsxReport;
begin
  CsLoadBookFile(ABook, AFileName, R);
  R.Free;
end;
