{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  TCsheet の作成・数式（TCsFormulaDomain・エンジンとの結びつき。TCsFormula_Design.md 8 章） }

{ =====================  TCsheet：作る・持ち方  ===================== }

constructor TCsheet.Create(AOwner: TComponent);
begin
  FData := TCsSheetData.Create;
  FLinkDown := Point(-1, -1);
  FSelImage := -1;
  FSelObj := -1;
  FLineSnapObj := -1;
  FLineSnapSite := 0;
  FFillHandle := True;
  FData.AddListener(@DataChanged);
  FData.Owner := Self;
  FData.OnNeedBook := @NeedBook;
  FData.OnCircular := @CircularHit;
  FData.OnFormulaResults := @FormulaResults;
  FData.OnRecorded := @DataRecorded;
  FData.OnModify := @DataModify;
  FData.OnChangedRange := @DataChangedRange;
  FZoom := 100;
  FAutoFitMax := 400;
  FMiniOn := True;
  FCellMenu := True;
  FHeaderMenu := True;
  FData.ShowHeaders := True;
  FData.ShowGridLines := True;
  FGridLineColor := $E0E0E0;
  FSizing := True;
  inherited Create(AOwner);
  StyleIdOf(CsDefaultStyle);                 // 0 番 = 標準
  FDragTimer := TTimer.Create(Self);
  FDragTimer.Enabled := False;
  FDragTimer.Interval := 50;
  FDragTimer.OnTimer := @DragTick;
  Options := [goThumbTracking];
  DoubleBuffered := True;
  FixedCols := 1;
  FixedRows := 1;
  ColCount := 27;
  RowCount := 1001;
  FSizing := False;
  FInp := TCsInput.Create(Self);
  FInp.Sheet := Self;
  FInp.Parent := Self;
  FInp.BorderStyle := bsNone;
  FInp.ScrollBars := ssNone;
  FInp.WordWrap := False;
  FInp.WantTabs := True;
  FInp.WantReturns := True;
  FImeMode := imDontCare;
  FInp.ImeMode := FImeMode;
  FInp.TabStop := False;
  FInp.OnKeyDown := @InpKeyDown;
  FInp.OnUTF8KeyPress := @InpUTF8KeyPress;
  FInp.OnChange := @InpChange;
  FInp.OnExit := @InpExit;
  FSel := CsRange(0, 0, 0, 0);
  ApplySizes;
end;

var
  CsCutSeq: Integer = 0;
  CsCutInfo: record
    Valid: Boolean;
    Sheet: TCsheet;
    Id: Integer;
    Rect: TCsRange;
  end;

{ 式のセルの結果を、定数のセルにする（値だけの貼り付け） }
function CsFormulaValueCell(const X: TCsCell): TCsCell;
var
  Cat: TCsNumCategory;
  Fmt: string;
begin
  Result := Default(TCsCell);
  Result.Style := X.Style;
  case X.CKind of
    ckNumber: begin Result.Kind := ckNumber; Result.Num := X.Num; Result.Raw := CsNumToStr(X.Num); end;
    ckBool: begin Result.Kind := ckBool; Result.Num := X.Num; if X.Num <> 0 then Result.Raw := 'TRUE' else Result.Raw := 'FALSE'; end;
    ckError: begin Result.Kind := ckError; Result.Raw := X.CText; end;
    ckText:
      begin
        CsParseInput(X.CText, 0, False, Result, Cat, Fmt);
        if Result.Kind <> ckText then CsParseInput(Chr(39) + X.CText, 0, False, Result, Cat, Fmt);
        Result.Style := X.Style;
      end;
  else
    Result := X;
  end;
end;

{ =====================  数式（TCsFormula_Design.md 8 章）  ===================== }

{ セル → 数式エンジンの値（CsCellValueTo など）は、データ層（uCsData。段階 D6） }

{ xlsx の式の文字の直し（`_xlfn.` など）は、データ層（uCsDataFile。段階 D8） }

{ 数式のホスト（TCsFormulaDomain = TCsWorkbook）は、データ層（uCsData。段階 D6） }

{ ブックのシートのデータ → 画面のシート（画面なしのシートは nil） }
function CsOwnerSheet(AData: TCsSheetData): TCsheet;
begin
  if (AData <> nil) and (AData.Owner is TCsheet) then Result := TCsheet(AData.Owner) else Result := nil;
end;

{ ---------- TCsheet：数式エンジンとの結びつき ---------- }

function TCsheet.BookOf: TCsheetBook;
begin
  if FGroup <> nil then Result := FGroup
  else if Owner is TCsheetBook then Result := TCsheetBook(Owner)
  else Result := nil;
end;

function TCsheet.GetDomain(ACreate: Boolean): TCsFormulaDomain;
begin
  Result := FData.GetBook(ACreate);
end;

{ データ層が、加わるブックを尋ねる（FData.OnNeedBook）：シートのグループ（TCsheetBook）があれば、そのブック。なければ、自分のブック }
function TCsheet.NeedBook(AData: TCsSheetData; ACreate: Boolean): TCsWorkbook;
var
  B: TCsheetBook;
begin
  B := BookOf;
  if B <> nil then
  begin
    Result := B.FDom;
    if (Result = nil) and ACreate then Result := B.EnsureDomain;
  end
  else
  begin
    Result := FData.OwnBook;
    if (Result = nil) and ACreate then
    begin
      FData.OwnBook := TCsWorkbook.Create;
      Result := FData.OwnBook;
    end;
  end;
  if (Result <> nil) and (FData.Book <> Result) then JoinDomain(Result);
end;

procedure TCsheet.JoinDomain(ADomain: TCsFormulaDomain);
begin
  { ブックの読み込みの間（JSON・xlsx）は、式を登録しない。読み終わったあと、ブックが ResyncFormulas で、
    全部のシートを登録し直す（ここで登録すると、同じ式を 2 回、解析・登録することになる。高速化） }
  FData.JoinBook(ADomain, not ((BookOf <> nil) and (BookOf.FNoRewrite > 0)));
end;

procedure TCsheet.LeaveDomain;
begin
  FData.LeaveBook;
end;

procedure TCsheet.CircularHit(AData: TCsSheetData; ACol, ARow: Integer);
begin
  if Assigned(FOnCircular) then FOnCircular(Self, ACol, ARow);
end;

{ 式の結果が変わった：高さを合わせる行を測り、描き直しを頼む }
procedure TCsheet.FormulaResults(AData: TCsSheetData);
var
  R: Integer;
begin
  if csDestroying in ComponentState then Exit;
  if FData.FormulaFit.Count > 0 then
    for R in FData.FormulaFit.Keys.ToArray do
    begin
      FData.FormulaFit.Remove(R);
      FitRow(R);
    end;
  FData.Changed(dcCells, CsAllRange);       // 式の結果が変わった（画面は、知らせを受けて描き直す）
end;

function TCsheet.StrictCheck(const ARaw: string; ACol, ARow: Integer): Boolean;
var
  M: string;
begin
  Result := FormulaCheck(ARaw, ACol, ARow, M);
end;

function TCsheet.GetFormulasEnabled: Boolean;
begin
  Result := FData.FormulasEnabled;
end;

function TCsheet.GetSheetNm: string;
begin
  Result := FData.Name;
end;

procedure TCsheet.SetSheetNm(const AValue: string);
begin
  FData.Name := AValue;
end;

{ セル (ACol, ARow) の内容が変わった。エンジンの式・依存を合わせる }
procedure TCsheet.FormulaSync(ACol, ARow: Integer; ARefresh: Boolean);
begin
  FData.FormulaSync(ACol, ARow, ARefresh);
end;

procedure TCsheet.FormulaSyncKey(AKey: Int64; ARefresh: Boolean);
begin
  FData.FormulaSyncKey(AKey, ARefresh);
end;

{ 行の非表示が変わった：SUBTOTAL・AGGREGATE を、計算し直す }
procedure TCsheet.HiddenChanged;
begin
  FData.HiddenChanged;
end;

procedure TCsheet.FormulaResync(ACalc: Boolean; out ABad, AUnres: Integer);
begin
  FData.FormulaResync(ACalc, ABad, AUnres);
end;

{ 入力した式の検査。誤りなら、OnFormulaError を起こして False }
function TCsheet.FormulaCheck(const ARaw: string; ACol, ARow: Integer; out AMsg: string): Boolean;
var
  D: TCsFormulaDomain;
  Er: TCsfParseError;
begin
  AMsg := '';
  Result := True;
  if not FData.FormulasEnabled then Exit;
  D := GetDomain(True);
  if D = nil then Exit;
  if D.Engine.CheckText(ARaw, Er) then Exit;
  Result := False;
  AMsg := Er.Msg;
  if Assigned(FOnFormulaError) then FOnFormulaError(Self, ACol, ARow, ARaw, Er.Pos, Er.Msg);
end;

{ 式の参照を直す中身は、データ層（段階 D7） }
procedure TCsheet.AdjustOwn(const E: TCsfEdit; AJournal: TCsheet);
begin
  if AJournal = nil then FData.AdjustOwn(E, nil) else FData.AdjustOwn(E, AJournal.FData);
end;

procedure TCsheet.AdjustFormulas(const E: TCsfEdit);
begin
  FData.AdjustFormulas(E);
end;

procedure TCsheet.JForeign(ASheet: TCsheet; AKey: Int64; const AOld, ANew: string);
begin
  FData.RecordForeign(ASheet.FData, AKey, AOld, ANew);
end;

procedure TCsheet.ApplyForeign(const AEnt: TCsForeignEnt; AUndo: Boolean);
begin
  FData.ApplyForeign(AEnt, AUndo);
end;

function TCsheet.TransCell(const X: TCsCell; ADC, ADR: Integer): TCsCell;
begin
  Result := FData.TransCell(X, ADC, ADR);
end;

{ データ層が、記録を積んだ（FData.OnRecorded） }
procedure TCsheet.DataRecorded(AData: TCsSheetData);
begin
  JFinish;
end;

{ データ層が、1 回の操作で変わったセルの範囲を知らせた：部品・Book へ回す（Book.OnRangeChanged） }
procedure TCsheet.DataChangedRange(AData: TCsSheetData);
begin
  Notify(nkRange);
end;

function TCsheet.GetLastChanged: TCsRange;
begin
  Result := FData.ChgR;
end;

{ データ層の、記録に載らない変更（他のシートの操作で、このシートの式が直った。FData.OnModify） }
procedure TCsheet.DataModify(AData: TCsSheetData);
begin
  SetModified(True);
end;

function TCsheet.GetEngine: TCsfEngine;
var
  D: TCsFormulaDomain;
begin
  Result := nil;
  D := GetDomain(True);
  if D <> nil then Result := D.Engine;
end;

function TCsheet.GetCalcMode: TCsfCalcMode;
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E = nil then Result := cmAuto else Result := E.CalcMode;
end;

procedure TCsheet.SetCalcMode(AValue: TCsfCalcMode);
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E <> nil then E.CalcMode := AValue;
end;

function TCsheet.SpillRange(ACol, ARow: Integer; out ARange: TCsRange): Boolean;
var
  D: TCsFormulaDomain;
  R: TCsfRect;
begin
  Result := False;
  D := GetDomain(False);
  if D = nil then Exit;
  Result := D.Engine.SpillRange(FData.SheetId, ACol, ARow, R);
  if Result then ARange := CsRange(R.C1, R.R1, R.C2, R.R2);
end;

function TCsheet.SpillInfo(ACol, ARow: Integer; out ARows, ACols: Integer; out AFixed: Boolean): Boolean;
begin
  Result := FData.SpillInfo(ACol, ARow, ARows, ACols, AFixed);
end;

function TCsheet.SpillAnchor(ACol, ARow: Integer; out AAnchorCol, AAnchorRow: Integer): Boolean;
var
  D: TCsFormulaDomain;
begin
  Result := False;
  D := GetDomain(False);
  if D = nil then Exit;
  Result := D.Engine.SpillAnchorOf(FData.SheetId, ACol, ARow, AAnchorCol, AAnchorRow);
end;

function TCsheet.GetDynamicArrays: Boolean;
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E = nil then Result := True else Result := E.DynamicArrays;
end;

procedure TCsheet.SetDynamicArrays(AValue: Boolean);
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E <> nil then E.DynamicArrays := AValue;
end;

procedure TCsheet.Calculate;
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E <> nil then E.Calculate;
end;

procedure TCsheet.CalculateFull;
var
  E: TCsfEngine;
begin
  E := GetEngine;
  if E <> nil then E.CalculateFull;
end;

function TCsheet.VerifyFormulas: Integer;
var
  D: TCsFormulaDomain;
  W: Int64;
begin
  Result := 0;
  D := GetDomain(False);
  if D = nil then Exit;
  W := D.Writes;
  D.Engine.CalculateFull;
  Result := Integer(D.Writes - W);
end;

function TCsheet.CellFormulaOk(ACol, ARow: Integer): Boolean;
var
  D: TCsFormulaDomain;
begin
  Result := False;
  if not FData.FormulasEnabled or (CellKind(ACol, ARow) <> ckFormula) then Exit;
  D := GetDomain(False);
  Result := (D <> nil) and D.Engine.HasFormula(FData.SheetId, ACol, ARow);
end;

procedure TCsheet.SetFormulasEnabled(AValue: Boolean);
var
  Bad, Un: Integer;
  Pp: TCsCellMap.PDictionaryPair;
  X: TCsCell;
  Keys: array of Int64;
  I, N: Integer;
begin
  if FData.FormulasEnabled = AValue then Exit;
  if not AValue then
  begin
    { 子は、ふつうの値として、残す }
    N := 0;
    SetLength(Keys, 16);
    for Pp in FData.Cells.Pairs do
      if Pp^.Value.SpillOf then
      begin
        if N >= Length(Keys) then SetLength(Keys, N * 2);
        Keys[N] := Pp^.Key;
        Inc(N);
      end;
    for I := 0 to N - 1 do
    begin
      X := FData.Cells[Keys[I]];
      X.SpillOf := False;
      FData.Cells.AddOrSetValue(Keys[I], X);
    end;
    if FData.Book <> nil then FData.Book.Engine.ClearSheet(FData.SheetId);
    if FData.Bad <> nil then FData.Bad.Clear;
    FData.FormulasEnabled := False;
    Exit;
  end;
  FData.FormulasEnabled := True;
  { 結果のない式も、結果のある式も、計算し直す }
  FormulaResync(False, Bad, Un);
  if GetDomain(False) <> nil then GetDomain(False).Engine.CalculateFull;
end;

{ ---------- TCsheetBook：数式エンジンの入れ物 ---------- }

function TCsheetBook.EnsureDomain: TCsFormulaDomain;
var
  I: Integer;
begin
  if FDom = nil then
  begin
    FDom := TCsFormulaDomain.Create;
    for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).JoinDomain(FDom);
    FDom.Engine.Calculate;
  end;
  Result := FDom;
end;

{ 全シートの式を、エンジンに登録し直して、計算する（読み込みのあと）。AReport があれば、未対応の式の個数を書く }
{ シート名の変更・削除で、全シートの式の参照を直す }
{ ブックの全シートの、浮かぶ物（グラフ）の範囲の参照を直す（シート名の変更・シートの削除。数式エンジンの有無によらない） }
procedure TCsheetBook.AdjustObjsNoDomain(const E: TCsfEdit);
var
  I, J: Integer;
  Sh: TCsheet;
  Ch: Boolean;
begin
  for I := 0 to FSheets.Count - 1 do
  begin
    Sh := TCsheet(FSheets[I]);
    Ch := False;
    for J := 0 to High(Sh.FData.Objs) do
      if Sh.FData.Objs[J].AdjustRefs(E, Sh.SheetName) then Ch := True;
    if Ch then
    begin
      Sh.FData.MarkModified;
      Sh.Invalidate;
    end;
  end;
end;

procedure TCsheetBook.ApplyEdit(const E: TCsfEdit);
var
  I: Integer;
begin
  if FNoRewrite > 0 then Exit;
  AdjustObjsNoDomain(E);              // グラフの範囲は、数式エンジンの有無によらず、ここで直す
  if FDom = nil then Exit;
  FDom.Engine.BeginUpdate;
  try
    FDom.Engine.AdjustNames(E);
    for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).AdjustOwn(E, nil);
  finally
    FDom.Engine.EndUpdate;
  end;
end;

procedure TCsheetBook.RenameRewrite(AIndex: Integer; const ANewName: string);
var
  E: TCsfEdit;
  Old: string;
begin
  Old := TCsheet(FSheets[AIndex]).SheetName;
  TCsheet(FSheets[AIndex]).SheetName := ANewName;
  if FNoRewrite > 0 then Exit;
  if SameText(Old, ANewName) and (Old = ANewName) then Exit;
  E := Default(TCsfEdit);
  E.Kind := ekRenameSheet;
  E.Sheet := Old;
  E.NewName := ANewName;
  ApplyEdit(E);
  if FDom <> nil then FDom.Engine.Calculate;
end;

procedure TCsheetBook.ResyncFormulas(AReport: TCsXlsxReport);
var
  I, Bad, Un: Integer;
  Pp: TCsCellMap.PDictionaryPair;
  Any: Boolean;
begin
  { エンジンがまだないとき：先に作る。作るとき（EnsureDomain → JoinDomain）は、式を登録しない
    （すぐ下で、全シートを登録し直す。2 回、解析・登録しない。高速化） }
  if FDom = nil then
  begin
    Any := False;
    for I := 0 to FSheets.Count - 1 do
    begin
      for Pp in TCsheet(FSheets[I]).FData.Cells.Pairs do
        if Pp^.Value.Kind = ckFormula then
        begin
          Any := True;
          Break;
        end;
      if Any then Break;
    end;
    if Any then
    begin
      Inc(FNoRewrite);
      try
        EnsureDomain;
      finally
        Dec(FNoRewrite);
      end;
    end;
  end;
  for I := 0 to FSheets.Count - 1 do
  begin
    TCsheet(FSheets[I]).FormulaResync(False, Bad, Un);
    if AReport <> nil then
    begin
      if Bad > 0 then AReport.Add(TCsheet(FSheets[I]).SheetName, rsFormulasUnsupportedReferencesOr, Bad);
      if Un > 0 then AReport.Add(TCsheet(FSheets[I]).SheetName, rsFormulasUnsupportedFunctions, Un);
    end;
  end;
  if FDom <> nil then FDom.Engine.Calculate;
end;

function TCsheetBook.GetEngine: TCsfEngine;
begin
  Result := EnsureDomain.Engine;
end;

function TCsheetBook.GetDynamicArrays: Boolean;
begin
  Result := GetEngine.DynamicArrays;
end;

procedure TCsheetBook.SetDynamicArrays(AValue: Boolean);
begin
  GetEngine.DynamicArrays := AValue;
end;

function TCsheetBook.GetCalcMode: TCsfCalcMode;
begin
  Result := GetEngine.CalcMode;
end;

procedure TCsheetBook.SetCalcMode(AValue: TCsfCalcMode);
begin
  GetEngine.CalcMode := AValue;
end;

procedure TCsheetBook.Calculate;
begin
  GetEngine.Calculate;
end;

procedure TCsheetBook.CalculateFull;
begin
  GetEngine.CalculateFull;
end;

function TCsheet.SheetGroup(ACreate: Boolean): TCsheetBook;
var
  O: TComponent;
begin
  if (FGroup = nil) and ACreate and not (csDesigning in ComponentState) and not (Owner is TCsheetBook) then
  begin
    O := Owner;
    if O = nil then O := Self;
    FGroup := TCsheetBook.Create(O);
    FGroup.UseBuiltIn := False;
    FGroup.AttachHost(Self);
  end;
  Result := FGroup;
end;

function TCsheet.GetStyleCount: Integer;
begin
  Result := FData.StyleCount;
end;

function TCsheet.GetDefW: Integer;
begin
  Result := FData.DefW;
end;

function TCsheet.GetDefH: Integer;
begin
  Result := FData.DefH;
end;

function TCsheet.GetFrozenRows: Integer;
begin
  Result := FData.FrozenRows;
end;

function TCsheet.GetFrozenCols: Integer;
begin
  Result := FData.FrozenCols;
end;

{ データ層の変化の知らせ（段階 D4）。描き直しは、次に描くまで 1 回だけ頼む
  （Invalidate は、呼ぶたびに OS に描き直しの範囲を渡すので、セルごとに呼ぶと重い） }
procedure TCsheet.DataChanged(AData: TCsSheetData; AKinds: TCsDataChanges; const ARange: TCsRange);
begin
  InvalidateOnce;
end;

procedure TCsheet.InvalidateOnce;
begin
  if FInvalPending or not HandleAllocated then Exit;
  FInvalPending := True;
  Invalidate;
end;

destructor TCsheet.Destroy;
begin
  FSizing := True;
  FreeAndNil(FObjPrev);
  FData.ReleaseBook;
  inherited Destroy;
  FData.Free;
  FreeAndNil(FMiniForm);
  FMeasure.Free;
  ImgCacheClear;
end;

procedure TCsheet.Loaded;
begin
  inherited Loaded;
  ApplySizes;
end;

function TCsheet.Today: TDateTime;
begin
  Result := SysUtils.Date;
end;

function TCsheet.Key(ACol, ARow: Integer): Int64;
begin
  Result := Int64(ARow) * CsMaxCols + ACol;
end;

procedure TCsheet.CheckCell(ACol, ARow: Integer);
begin
  if (ACol < 0) or (ARow < 0) or (ACol >= SheetColCount) or (ARow >= SheetRowCount) then
    raise ECsRef.CreateFmt(rsCellColumnDRowDIs, [ACol, ARow]);
end;

procedure TCsheet.CheckRange(const ARange: TCsRange);
begin
  CheckCell(ARange.Col1, ARange.Row1);
  CheckCell(ARange.Col2, ARange.Row2);
end;

function TCsheet.CellCount: Integer;
begin
  Result := FData.Cells.Count;
end;

{ セルを置く。空で、書式が行・列・シートから決まるものと同じなら、辞書から消す（設計書 3.1） }
procedure TCsheet.PutCell(ACol, ARow: Integer; const ACell: TCsCell);
begin
  FData.PutCell(ACol, ARow, ACell);
end;

{ 結合セルの番号（なければ -1） }
function TCsheet.FindMerge(ACol, ARow: Integer): Integer;
begin
  Result := FData.FindMerge(ACol, ARow);
end;

{ 範囲に触れる結合を、全部含む大きさまで広げる }
function TCsheet.ExpandMerges(const ARange: TCsRange): TCsRange;
begin
  Result := FData.ExpandMerges(ARange);
end;

function TCsheet.MergeAt(ACol, ARow: Integer): TCsRange;
var
  I: Integer;
begin
  CheckCell(ACol, ARow);
  I := FindMerge(ACol, ARow);
  if I >= 0 then Result := FData.Merges[I] else Result := CsRange(ACol, ARow, ACol, ARow);
end;

function TCsheet.IsMerged(ACol, ARow: Integer): Boolean;
begin
  Result := FindMerge(ACol, ARow) >= 0;
end;

function TCsheet.MergedCount: Integer;
begin
  Result := FData.MergeCount;
end;

function TCsheet.MergedArea(AIndex: Integer): TCsRange;
begin
  if (AIndex < 0) or (AIndex >= FData.MergeCount) then raise ECsRef.Create(rsMergeIndexIsOutOfRange);
  Result := FData.Merges[AIndex];
end;

{ 結合の全体の、画面の長方形（見えている部分から、見えていない部分の幅・高さを足して求める） }
function TCsheet.MergedRectOf(ACol, ARow: Integer): TRect;
var
  M: TCsRange;
  C1, C2, R1, R2, I: Integer;
  A, B: TRect;
  V: TRect;
begin
  M := MergeAt(ACol, ARow);
  Result := CellRect(ACol + 1, ARow + 1);
  if (M.Col1 = M.Col2) and (M.Row1 = M.Row2) then Exit;
  V := GCache.VisibleGrid;
  C1 := Max(M.Col1 + 1, Min(V.Left, M.Col2 + 1));
  C2 := Min(M.Col2 + 1, Max(V.Right, M.Col1 + 1));
  R1 := Max(M.Row1 + 1, Min(V.Top, M.Row2 + 1));
  R2 := Min(M.Row2 + 1, Max(V.Bottom, M.Row1 + 1));
  if M.Col1 + 1 < FixedCols then C1 := M.Col1 + 1;
  if M.Row1 + 1 < FixedRows then R1 := M.Row1 + 1;
  A := CellRect(C1, R1);
  B := CellRect(C2, R2);
  Result := Rect(A.Left, A.Top, B.Right, B.Bottom);
  for I := C1 - 1 downto M.Col1 + 1 do Dec(Result.Left, inherited ColWidths[I]);
  for I := C2 + 1 to M.Col2 + 1 do Inc(Result.Right, inherited ColWidths[I]);
  for I := R1 - 1 downto M.Row1 + 1 do Dec(Result.Top, inherited RowHeights[I]);
  for I := R2 + 1 to M.Row2 + 1 do Inc(Result.Bottom, inherited RowHeights[I]);
end;

{ 範囲を結合する。範囲に触れる結合は、解いて、1 つにまとめる。左上のセルの内容と書式だけを残す（中身は、データ層。段階 D7） }
procedure TCsheet.MergeCells(const ARange: TCsRange);
var
  R: TCsRange;
begin
  CheckRange(ARange);
  if FMode <> smReady then CommitEdit;
  if not FData.MergeRange(ARange, R) then Exit;
  FitRowsOf(R);
  SetModified(True);
  Select_(R.Col1, R.Row1, R.Col2, R.Row2, False, False);
  InputPlace;
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, R);
end;

{ 範囲に触れる結合を、解く }
procedure TCsheet.UnmergeCells(const ARange: TCsRange);
var
  Hit: TCsRange;
begin
  CheckRange(ARange);
  if FMode <> smReady then CommitEdit;
  if not FData.UnmergeRange(ARange, Hit) then Exit;
  SetModified(True);
  InputPlace;
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, Hit);
end;

{ ---------- 名前の定義（E15。TCsFormula_TestSpec.md 168 章） ---------- }

function TCsheet.SheetIdOf: Integer;
begin
  if GetDomain(True) = nil then Exit(-1);
  Result := FData.SheetId;
end;

function TCsheet.DefineName(const AName, ADef: string; AScope: Integer): Boolean;
var
  D: TCsFormulaDomain;
begin
  D := GetDomain(True);
  Result := (D <> nil) and D.Engine.DefineName(AName, ADef, AScope);
  if Result then SetModified(True);
end;

function TCsheet.DeleteName(const AName: string; AScope: Integer): Boolean;
var
  D: TCsFormulaDomain;
begin
  D := GetDomain(True);
  Result := (D <> nil) and D.Engine.DeleteName(AName, AScope);
  if Result then
  begin
    SetModified(True);
    FData.Changed(dcNames, CsAllRange);
  end;
end;

function TCsheet.RenameName(const AOld, ANew: string; AScope: Integer): Boolean;
var
  D: TCsFormulaDomain;
  I: Integer;
  S: TCsheet;
begin
  D := GetDomain(True);
  Result := (D <> nil) and D.Engine.RenameName(AOld, ANew, AScope);
  if not Result then Exit;
  { エンジンが直した式の文字を、各シートのセルの文字に写す }
  for I := 0 to D.SheetCount - 1 do
  begin
    S := CsOwnerSheet(D.SheetAt(I));
    if S <> nil then S.RenameOwn
    else if D.SheetAt(I) <> nil then D.SheetAt(I).RenameOwn;       // 画面なしのシート
  end;
  SetModified(True);
end;

{ 名前の変更で、エンジンの式の文字が変わったセルの文字を、そろえる（元に戻すの記録には、載せない） }
procedure TCsheet.RenameOwn;
begin
  if not FData.RenameOwn then Exit;
  SetModified(True);
  Notify(nkChanged);
end;

function TCsheet.NameText(const AName: string; AScope: Integer): string;
var
  D: TCsFormulaDomain;
begin
  D := GetDomain(False);
  if D = nil then Exit('');
  Result := D.Engine.NameText(AName, AScope);
end;

function TCsheet.NameRange(const AName: string; out ARange: TCsRange; out ASheet: TCsheet): Boolean;
var
  D: TCsFormulaDomain;
  Rc: TCsfRect;
begin
  Result := False;
  ASheet := nil;
  ARange := CsRange(0, 0, 0, 0);
  D := GetDomain(False);
  if (D = nil) or not D.Engine.NameRange(AName, FData.SheetId, Rc) then Exit;
  ASheet := CsOwnerSheet(D.SheetAt(Rc.Sheet));
  if ASheet = nil then Exit;
  ARange := CsRange(Rc.C1, Rc.R1, Min(Rc.C2, ASheet.SheetColCount - 1), Min(Rc.R2, ASheet.SheetRowCount - 1));
  Result := (ARange.Col1 <= ARange.Col2) and (ARange.Row1 <= ARange.Row2);
end;

{ ブックの名前の範囲（Sheets[] の番号）→ エンジンの範囲。正しくなければ -2 }
function CsBookScopeId(B: TCsheetBook; AScopeIndex: Integer): Integer;
begin
  if AScopeIndex = -1 then Result := -1
  else if (AScopeIndex >= 0) and (AScopeIndex < B.SheetCount) then Result := B.Sheets[AScopeIndex].SheetIdOf
  else Result := -2;
end;

function TCsheetBook.DefineName(const AName, ADef: string; AScopeIndex: Integer): Boolean;
begin
  EnsureDomain;
  Result := (SheetCount > 0) and Sheets[0].DefineName(AName, ADef, CsBookScopeId(Self, AScopeIndex));
end;

function TCsheetBook.DeleteName(const AName: string; AScopeIndex: Integer): Boolean;
begin
  EnsureDomain;
  Result := (SheetCount > 0) and Sheets[0].DeleteName(AName, CsBookScopeId(Self, AScopeIndex));
end;

function TCsheetBook.RenameName(const AOld, ANew: string; AScopeIndex: Integer): Boolean;
begin
  EnsureDomain;
  Result := (SheetCount > 0) and Sheets[0].RenameName(AOld, ANew, CsBookScopeId(Self, AScopeIndex));
end;

function TCsheetBook.NameText(const AName: string; AScopeIndex: Integer): string;
begin
  Result := GetEngine.NameText(AName, CsBookScopeId(Self, AScopeIndex));
end;

function TCsheetBook.NameCount: Integer;
begin
  Result := GetEngine.NameCount;
end;

procedure TCsheetBook.NameAt(AIndex: Integer; out AName: string; out AScopeIndex: Integer; out ADef: string);
var
  Sc, I: Integer;
  Hd: Boolean;
begin
  GetEngine.NameAt(AIndex, AName, Sc, ADef, Hd);
  AScopeIndex := -1;
  if Sc < 0 then Exit;
  AScopeIndex := -2;
  for I := 0 to SheetCount - 1 do
    if Sheets[I].SheetIdOf = Sc then
    begin
      AScopeIndex := I;
      Exit;
    end;
end;

function TCsheetBook.NameHiddenAt(AIndex: Integer): Boolean;
var
  Nm, Df: string;
  Sc: Integer;
begin
  GetEngine.NameAt(AIndex, Nm, Sc, Df, Result);
end;
