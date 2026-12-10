{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  xlsx の書き出し・読み込み（設計書 18 章）。中身は、データ層（uCsDataFile。段階 D8）。ここは、フォントとシートのタブ }

procedure TCsheetBook.SaveToXlsx(const AFileName: string);
var
  I: Integer;
  DefName: string;
  Sh: TCsheet;
begin
  { 標準のフォント：最初のシートの Font }
  Sh := Sheets[0];
  DefName := Sh.Font.Name;
  if (DefName = '') or SameText(DefName, 'default') then DefName := Screen.MenuFont.Name;
  CsWriteXlsx(AFileName, FDom, DataList, FActive, DefName, Sh.DefaultFontPoints);
  for I := 0 to FSheets.Count - 1 do Sheets[I].Modified := False;
end;

procedure TCsheetBook.LoadFromXlsx(const AFileName: string; out AReport: TCsXlsxReport);
var
  Src: TCsXlsxSource;
  I, OldCount, NewCount: Integer;
  Js: TJSONObject;
  Sh: TCsheet;
begin
  AReport := nil;
  Src := TCsXlsxSource.Create(AFileName);           // 誤りは ECsFormat
  try
    { 新しいシートを、先に作る。誤りがあれば、作ったものを消して、元のまま }
    OldCount := FSheets.Count;
    NewCount := Src.SheetCount;
    Inc(FNoRewrite);
    try
    try
      for I := 0 to NewCount - 1 do
      begin
        BusyStep(I, NewCount);
        Sh := AddSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, Sh.SheetRowCount, Sh.SheetColCount);
        try
          Sh.ImportJson(Js);
        finally
          Js.Free;
        end;
        if Src.DefFontName <> '' then Sh.Font.Name := Src.DefFontName;
        if Src.DefFontSize > 0 then Sh.Font.Size := Round(Src.DefFontSize);
      end;
    except
      while FSheets.Count > OldCount do DeleteSheet(FSheets.Count - 1);
      raise;
    end;
    while FSheets.Count > NewCount do DeleteSheet(0);
    for I := 0 to NewCount - 1 do
    begin
      RenameSheet(I, Src.FixedName(I));
      Sheets[I].Modified := False;
    end;
    finally
      Dec(FNoRewrite);
    end;
    if (FDom <> nil) or Src.HasNames or Src.LockStructure then
    begin
      EnsureDomain;
      Src.LoadNames(FDom, DataList);
      FDom.LockStructure := Src.LockStructure;
      FDom.BookHash := Src.BookHash;
    end;
    ResyncFormulas(Src.Report);
    SyncVisibility;
    ActiveIndex := 0;
    AReport := Src.TakeReport;                      // 呼び出した側が、解放する
  finally
    Src.Free;
  end;
end;

procedure TCsheetBook.LoadFromXlsx(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromXlsx(AFileName, R);
  R.Free;
end;

{ ---------- 段階 F8：ods。中身は、データ層（uCsDataFile_ods.inc）。xlsx と同じ形 ---------- }

procedure TCsheetBook.SaveToOds(const AFileName: string);
var
  I: Integer;
  DefName: string;
  Sh: TCsheet;
begin
  Sh := Sheets[0];
  DefName := Sh.Font.Name;
  if (DefName = '') or SameText(DefName, 'default') then DefName := Screen.MenuFont.Name;
  CsWriteOds(AFileName, FDom, DataList, FActive, DefName, Sh.DefaultFontPoints);
  for I := 0 to FSheets.Count - 1 do Sheets[I].Modified := False;
end;

procedure TCsheetBook.LoadFromOds(const AFileName: string; out AReport: TCsXlsxReport);
var
  Src: TCsOdsSource;
  I, OldCount, NewCount: Integer;
  Js: TJSONObject;
  Sh: TCsheet;
begin
  AReport := nil;
  Src := TCsOdsSource.Create(AFileName);            // 誤りは ECsFormat
  try
    OldCount := FSheets.Count;
    NewCount := Src.SheetCount;
    Inc(FNoRewrite);
    try
    try
      for I := 0 to NewCount - 1 do
      begin
        BusyStep(I, NewCount);
        Sh := AddSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, Sh.SheetRowCount, Sh.SheetColCount);
        try
          Sh.ImportJson(Js);
        finally
          Js.Free;
        end;
        if Src.DefFontName <> '' then Sh.Font.Name := Src.DefFontName;
        if Src.DefFontSize > 0 then Sh.Font.Size := Round(Src.DefFontSize);
      end;
    except
      while FSheets.Count > OldCount do DeleteSheet(FSheets.Count - 1);
      raise;
    end;
    while FSheets.Count > NewCount do DeleteSheet(0);
    for I := 0 to NewCount - 1 do
    begin
      RenameSheet(I, Src.FixedName(I));
      Sheets[I].Modified := False;
    end;
    finally
      Dec(FNoRewrite);
    end;
    if (FDom <> nil) or Src.HasNames or Src.LockStructure then
    begin
      EnsureDomain;
      Src.LoadNames(FDom, DataList);
      FDom.LockStructure := Src.LockStructure;
      FDom.BookHash := Src.BookHash;
    end;
    ResyncFormulas(Src.Report);
    SyncVisibility;
    ActiveIndex := Min(Src.ActiveSheet, NewCount - 1);
    AReport := Src.TakeReport;                      // 呼び出した側が、解放する
  finally
    Src.Free;
  end;
end;

procedure TCsheetBook.LoadFromOds(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromOds(AFileName, R);
  R.Free;
end;

{ ---------- 段階 F10：xls。中身は、データ層（uCsDataFile_xls.inc）。ods と同じ形 ---------- }

procedure TCsheetBook.SaveToXls(const AFileName: string; out AReport: TCsXlsxReport);
var
  I: Integer;
  DefName: string;
  Sh: TCsheet;
begin
  Sh := Sheets[0];
  DefName := Sh.Font.Name;
  if (DefName = '') or SameText(DefName, 'default') then DefName := Screen.MenuFont.Name;
  AReport := TCsXlsxReport.Create;
  try
    CsWriteXls(AFileName, FDom, DataList, FActive, DefName, Sh.DefaultFontPoints, AReport);
  except
    FreeAndNil(AReport);
    raise;
  end;
  for I := 0 to FSheets.Count - 1 do Sheets[I].Modified := False;
end;

procedure TCsheetBook.SaveToXls(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  SaveToXls(AFileName, R);
  R.Free;
end;

procedure TCsheetBook.LoadFromXls(const AFileName: string; out AReport: TCsXlsxReport);
var
  Src: TCsXlsSource;
  I, OldCount, NewCount: Integer;
  Js: TJSONObject;
  Sh: TCsheet;
begin
  AReport := nil;
  Src := TCsXlsSource.Create(AFileName);            // 誤りは ECsFormat
  try
    OldCount := FSheets.Count;
    NewCount := Src.SheetCount;
    Inc(FNoRewrite);
    try
    try
      for I := 0 to NewCount - 1 do
      begin
        BusyStep(I, NewCount);
        Sh := AddSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, Sh.SheetRowCount, Sh.SheetColCount);
        try
          Sh.ImportJson(Js);
        finally
          Js.Free;
        end;
        if Src.DefFontName <> '' then Sh.Font.Name := Src.DefFontName;
        if Src.DefFontSize > 0 then Sh.Font.Size := Round(Src.DefFontSize);
      end;
    except
      while FSheets.Count > OldCount do DeleteSheet(FSheets.Count - 1);
      raise;
    end;
    while FSheets.Count > NewCount do DeleteSheet(0);
    for I := 0 to NewCount - 1 do
    begin
      RenameSheet(I, Src.FixedName(I));
      Sheets[I].Modified := False;
    end;
    finally
      Dec(FNoRewrite);
    end;
    if (FDom <> nil) or Src.HasNames or Src.LockStructure then
    begin
      EnsureDomain;
      Src.LoadNames(FDom, DataList);
      FDom.LockStructure := Src.LockStructure;
      FDom.BookHash := Src.BookHash;
    end;
    ResyncFormulas(Src.Report);
    SyncVisibility;
    ActiveIndex := Min(Src.ActiveSheet, NewCount - 1);
    AReport := Src.TakeReport;                      // 呼び出した側が、解放する
  finally
    Src.Free;
  end;
end;

procedure TCsheetBook.LoadFromXls(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromXls(AFileName, R);
  R.Free;
end;

{ ---------- 段階 F11：HTML。中身は、データ層（uCsDataFile_html.inc） ---------- }

procedure TCsheetBook.SaveToHtml(const AFileName: string; out AReport: TCsXlsxReport);
var
  DefName: string;
  Sh: TCsheet;
begin
  Sh := Sheets[FActive];
  DefName := Sh.Font.Name;
  if (DefName = '') or SameText(DefName, 'default') then DefName := Screen.MenuFont.Name;
  AReport := CsSaveHtml(DataList[FActive], AFileName, DefName, Sh.DefaultFontPoints);
  Sh.Modified := False;
end;

procedure TCsheetBook.SaveToHtml(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  SaveToHtml(AFileName, R);
  R.Free;
end;

procedure TCsheetBook.LoadFromHtml(const AFileName: string; out AReport: TCsXlsxReport);
begin
  LoadTextTable(AFileName, ttHtml, AReport);
end;

{ ---------- 段階 F12：Markdown・Wiki の表 ---------- }

procedure TCsheetBook.SaveToMarkdown(const AFileName: string; out AReport: TCsXlsxReport);
begin
  AReport := CsSaveMarkdown(DataList[FActive], AFileName);
  Sheets[FActive].Modified := False;
end;

procedure TCsheetBook.SaveToMarkdown(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  SaveToMarkdown(AFileName, R);
  R.Free;
end;

procedure TCsheetBook.LoadFromMarkdown(const AFileName: string; out AReport: TCsXlsxReport);
begin
  LoadTextTable(AFileName, ttMarkdown, AReport);
end;

procedure TCsheetBook.LoadFromMarkdown(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromMarkdown(AFileName, R);
  R.Free;
end;

procedure TCsheetBook.SaveToWiki(const AFileName: string; out AReport: TCsXlsxReport);
begin
  AReport := CsSaveWiki(DataList[FActive], AFileName);
  Sheets[FActive].Modified := False;
end;

procedure TCsheetBook.SaveToWiki(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  SaveToWiki(AFileName, R);
  R.Free;
end;

procedure TCsheetBook.LoadFromWiki(const AFileName: string; out AReport: TCsXlsxReport);
begin
  LoadTextTable(AFileName, ttWiki, AReport);
end;

procedure TCsheetBook.LoadFromWiki(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromWiki(AFileName, R);
  R.Free;
end;

{ HTML・Markdown・Wiki の読み込み（表ごとにシート 1 枚） }
procedure TCsheetBook.LoadTextTable(const AFileName: string; AFormat: TCsTextTable; out AReport: TCsXlsxReport);
var
  Src: TCsHtmlSource;
  I, OldCount, NewCount: Integer;
  Js: TJSONObject;
  Sh: TCsheet;
begin
  AReport := nil;
  Src := TCsHtmlSource.Create(AFileName, AFormat);   // 誤りは ECsFormat
  try
    OldCount := FSheets.Count;
    NewCount := Src.SheetCount;
    Inc(FNoRewrite);
    try
    try
      for I := 0 to NewCount - 1 do
      begin
        BusyStep(I, NewCount);
        Sh := AddSheet('~load' + IntToStr(I));
        Js := Src.SheetJson(I, Sh.SheetRowCount, Sh.SheetColCount);
        try
          Sh.ImportJson(Js);
        finally
          Js.Free;
        end;
        if Src.DefFontName <> '' then Sh.Font.Name := Src.DefFontName;
        if Src.DefFontSize > 0 then Sh.Font.Size := Round(Src.DefFontSize);
      end;
    except
      while FSheets.Count > OldCount do DeleteSheet(FSheets.Count - 1);
      raise;
    end;
    while FSheets.Count > NewCount do DeleteSheet(0);
    for I := 0 to NewCount - 1 do
    begin
      RenameSheet(I, Src.FixedName(I));
      Sheets[I].Modified := False;
    end;
    finally
      Dec(FNoRewrite);
    end;
    if (FDom <> nil) or Src.HasNames or Src.LockStructure then
    begin
      EnsureDomain;
      Src.LoadNames(FDom, DataList);
      FDom.LockStructure := Src.LockStructure;
      FDom.BookHash := Src.BookHash;
    end;
    ResyncFormulas(Src.Report);
    SyncVisibility;
    ActiveIndex := Min(Src.ActiveSheet, NewCount - 1);
    AReport := Src.TakeReport;                      // 呼び出した側が、解放する
  finally
    Src.Free;
  end;
end;

procedure TCsheetBook.LoadFromHtml(const AFileName: string);
var
  R: TCsXlsxReport;
begin
  LoadFromHtml(AFileName, R);
  R.Free;
end;

{ ---------- 名前の定義（E15）。中身は、データ層（CsXlsxNamesXml） ---------- }

function TCsheetBook.NamesXml: string;
begin
  if FDom = nil then Result := '' else Result := CsXlsxNamesXml(FDom, DataList);
end;
