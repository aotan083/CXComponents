{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData の一部（{$I} で取り込む）：1 つの操作と、構造の操作（挿入・削除・結合など。段階 D7。TCsheet 設計書 6.4・9.5・3.2・5.3・13 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ ---------- 1 つの操作・構造の操作（段階 D7。TCsheet 設計書 6.4・9.5・3.2・5.3・13 章） ---------- }

{ 1 つの操作の始まり・終わり。入れ子にできる（いちばん外が、1 つの記録になる）。
  データの変化の知らせ・エンジンの計算も、いちばん外の終わりで 1 回にまとめる }
procedure TCsSheetData.BeginOp;
begin
  BeginUpdate;
  if (JDepth = 0) and (Book <> nil) and FormulasEnabled then
  begin
    Book.Engine.BeginUpdate;
    UpdOn := True;
  end;
  BeginRecord;
end;

procedure TCsSheetData.EndOp;
begin
  Inc(FCondGen);                       // 段階 F5：条件付き書式の統計を、次に使うとき数え直す
  try
    { 後の状態を読む前に、エンジンの計算を終える（式の結果も、記録に載る） }
    if (JDepth <= 1) and UpdOn then
    begin
      UpdOn := False;
      if Book <> nil then Book.Engine.EndUpdate;
    end;
    if EndRecord and Assigned(OnRecorded) then OnRecorded(Self);
  finally
    EndUpdate;
  end;
  if (JDepth = 0) and (ImportDepth = 0) then FireChange;
end;

procedure TCsSheetData.NoteChange(ACol1, ARow1, ACol2, ARow2: Integer);
begin
  if not ChgOn then
  begin
    ChgR := CsRange(ACol1, ARow1, ACol2, ARow2);
    ChgOn := True;
    Exit;
  end;
  if ACol1 < ChgR.Col1 then ChgR.Col1 := ACol1;
  if ARow1 < ChgR.Row1 then ChgR.Row1 := ARow1;
  if ACol2 > ChgR.Col2 then ChgR.Col2 := ACol2;
  if ARow2 > ChgR.Row2 then ChgR.Row2 := ARow2;
end;

procedure TCsSheetData.NoteRecChange(R: TCsUndoRec);
var
  I: Integer;
  K: Int64;
begin
  if R = nil then Exit;
  for I := 0 to R.NC - 1 do
  begin
    K := R.Cells[I].Key;
    NoteChange(K mod CsMaxCols, K div CsMaxCols, K mod CsMaxCols, K div CsMaxCols);
  end;
  for I := 0 to R.NI - 1 do
    case R.Ints[I].Kind of
      0: NoteChange(0, R.Ints[I].Key, ColCount - 1, R.Ints[I].Key);
      1: NoteChange(R.Ints[I].Key, 0, R.Ints[I].Key, RowCount - 1);
      6: NoteChange(0, 0, ColCount - 1, RowCount - 1);
    end;
end;

procedure TCsSheetData.FireChange;
begin
  if not ChgOn then Exit;
  { シートの外（行・列を消して縮んだとき）を、シートの中に収める }
  if ChgR.Col2 >= ColCount then ChgR.Col2 := ColCount - 1;
  if ChgR.Row2 >= RowCount then ChgR.Row2 := RowCount - 1;
  if (ChgR.Col1 <= ChgR.Col2) and (ChgR.Row1 <= ChgR.Row2) and Assigned(OnChangedRange) then OnChangedRange(Self);
  ChgOn := False;
end;

procedure TCsSheetData.MarkModified;
begin
  if Assigned(OnModify) then OnModify(Self);
end;

procedure TCsSheetData.CheckRange(const ARange: TCsRange);

  procedure One(ACol, ARow: Integer);
  begin
    if (ACol < 0) or (ARow < 0) or (ACol >= ColCount) or (ARow >= RowCount) then
      raise ECsRef.CreateFmt(rsCellColumnDRowDIs, [ACol, ARow]);
  end;

begin
  One(ARange.Col1, ARange.Row1);
  One(ARange.Col2, ARange.Row2);
end;

{ コピー・フィル・並べ替え・貼り付けで、式のセルを (ADC, ADR) だけずれた位置に置くときの、セル }
function TCsSheetData.TransCell(const X: TCsCell; ADC, ADR: Integer): TCsCell;
var
  Ch: Boolean;
  R: string;
begin
  Result := X;
  if not FormulasEnabled or (X.Kind <> ckFormula) or ((ADC = 0) and (ADR = 0)) then Exit;
  R := CsfTranslateFormula(X.Raw, ADC, ADR, Ch);
  if Ch then Result.Raw := R;
end;

function TCsSheetData.TransCellAt(ACol, ARow: Integer; const X: TCsCell; ADC, ADR: Integer): TCsCell;
var
  D: TCsWorkbook;
  R: string;
begin
  if FormulasEnabled and (X.Kind = ckFormula) and ((ADC <> 0) or (ADR <> 0)) then
  begin
    D := GetBook(False);
    if (D <> nil) and D.Engine.TranslatedSource(SheetId, ACol, ARow, ACol + ADC, ARow + ADR, X.Raw, R) then
    begin
      Result := X;
      Result.Raw := R;
      Exit;
    end;
  end;
  Result := TransCell(X, ADC, ADR);
end;

{ 構造の変更で、このシートの式の参照を直す（変わった式の文字を書き換え、エンジンに伝える）。
  AJournal が自分なら、元に戻す記録に載せる。他のシートなら、AJournal の記録に、前・後の文字を持たせる。nil なら、記録しない }
procedure TCsSheetData.AdjustOwn(const E: TCsfEdit; AJournal: TCsSheetData);
var
  Pp: TCsCellMap.PDictionaryPair;
  Keys: array of Int64;
  News: array of string;
  N, I: Integer;
  X: TCsCell;
  R: string;
  Ch: Boolean;
begin
  if not FormulasEnabled then Exit;
  N := 0;
  for Pp in Cells.Pairs do
    if Pp^.Value.Kind = ckFormula then
    begin
      if (Bad <> nil) and Bad.ContainsKey(Pp^.Key) then Continue;
      R := CsfAdjustFormula(Pp^.Value.Raw, Name, E, Ch);
      if Ch then
      begin
        if N >= Length(Keys) then
        begin
          SetLength(Keys, Length(Keys) * 2 + 16);
          SetLength(News, Length(Keys));
        end;
        Keys[N] := Pp^.Key;
        News[N] := R;
        Inc(N);
      end;
    end;
  if N = 0 then Exit;
  for I := 0 to N - 1 do
  begin
    if not Cells.TryGetValue(Keys[I], X) then Continue;
    if AJournal = Self then RecordCell(Keys[I])
    else if AJournal <> nil then AJournal.RecordForeign(Self, Keys[I], X.Raw, News[I]);
    X.Raw := News[I];
    Cells.AddOrSetValue(Keys[I], X);
  end;
  for I := 0 to N - 1 do FormulaSyncKey(Keys[I]);
  if AJournal <> Self then MarkModified;
end;

{ 構造の変更（このシート）で、ブックの全シートの式と、名前の定義の参照を直す }
procedure TCsSheetData.AdjustFormulas(const E: TCsfEdit);
var
  D: TCsWorkbook;
  I: Integer;
  S: TCsSheetData;
begin
  D := GetBook(False);
  if D = nil then Exit;
  AdjustNameDefs(D, E);
  for I := 0 to D.SheetCount - 1 do
  begin
    S := D.SheetAt(I);
    if S <> nil then S.AdjustOwn(E, Self);
  end;
end;

procedure TCsSheetData.ShiftFormulas(const E: TCsfEdit);
var
  D: TCsWorkbook;
  Chs: TCsfShiftChanges;
  I: Integer;
  S: TCsSheetData;
  K: Int64;
  P: PCsCell;
begin
  D := GetBook(False);
  if D = nil then Exit;
  AdjustNameDefs(D, E);
  Chs := D.Engine.ApplyEdit(E, True);       // セルは、結果と一緒に、もう動かした（A2：値が変わらない式は、計算し直さない）
  for I := 0 to High(Chs) do
  begin
    S := D.SheetAt(Chs[I].Sheet);
    if S = nil then Continue;
    K := S.CellKey(Chs[I].Col, Chs[I].Row);
    P := S.Cells.Find(K);
    if (P = nil) or (P^.Kind <> ckFormula) then Continue;
    if S = Self then RecordCell(K) else RecordForeign(S, K, P^.Raw, Chs[I].Source);
    P^.Raw := Chs[I].Source;
    if S <> Self then S.MarkModified;
  end;
end;

{ 名前の定義の参照を直す（E15）。元に戻せるように、前と後を、記録に載せる }
procedure TCsSheetData.AdjustNameDefs(D: TCsWorkbook; const E: TCsfEdit);
var
  I, N, Sc: Integer;
  Olds: array of string;
  Nm, Tx: string;
  Hd: Boolean;
begin
  N := D.Engine.NameCount;
  SetLength(Olds, N);
  for I := 0 to N - 1 do D.Engine.NameAt(I, Nm, Sc, Olds[I], Hd);
  D.Engine.AdjustNames(E);
  if (CurRec <> nil) and (D.Engine.NameCount = N) then
    for I := 0 to N - 1 do
    begin
      D.Engine.NameAt(I, Nm, Sc, Tx, Hd);
      if Tx = Olds[I] then Continue;
      SetLength(CurRec.NameEnts, Length(CurRec.NameEnts) + 1);
      CurRec.NameEnts[High(CurRec.NameEnts)].Name := Nm;
      CurRec.NameEnts[High(CurRec.NameEnts)].Scope := Sc;
      CurRec.NameEnts[High(CurRec.NameEnts)].OldText := Olds[I];
      CurRec.NameEnts[High(CurRec.NameEnts)].NewText := Tx;
    end;
  AdjustObjRefs(D, E);                 // 拡張 S1：浮かぶ物（グラフ）の参照も直す
end;

procedure TCsSheetData.RecordForeign(ASheet: TCsSheetData; AKey: Int64; const AOld, ANew: string);
begin
  if CurRec = nil then Exit;
  if CurRec.NF >= Length(CurRec.Foreign) then SetLength(CurRec.Foreign, Max(8, CurRec.NF * 2));
  CurRec.Foreign[CurRec.NF].Sheet := ASheet;
  CurRec.Foreign[CurRec.NF].Key := AKey;
  CurRec.Foreign[CurRec.NF].OldRaw := AOld;
  CurRec.Foreign[CurRec.NF].NewRaw := ANew;
  Inc(CurRec.NF);
end;

{ 元に戻す・やり直す：他のシートの式。いまの文字が、直したあと（元に戻すとき）・直す前（やり直すとき）のままなら、戻す }
procedure TCsSheetData.ApplyForeign(const AEnt: TCsForeignEnt; AUndo: Boolean);
var
  S: TCsSheetData;
  X: TCsCell;
  FromRaw, ToRaw: string;
begin
  if (Book = nil) or not Book.HasSheet(AEnt.Sheet) then Exit;
  S := TCsSheetData(AEnt.Sheet);
  if AUndo then begin FromRaw := AEnt.NewRaw; ToRaw := AEnt.OldRaw; end
  else begin FromRaw := AEnt.OldRaw; ToRaw := AEnt.NewRaw; end;
  if not S.Cells.TryGetValue(AEnt.Key, X) then Exit;
  if (X.Kind <> ckFormula) or (X.Raw <> FromRaw) then Exit;
  X.Raw := ToRaw;
  S.Cells.AddOrSetValue(AEnt.Key, X);
  S.FormulaSyncKey(AEnt.Key);
  S.MarkModified;
end;

{ 名前の変更で、エンジンの式の文字が変わったセルの文字を、そろえる（元に戻すの記録には、載せない）。変えたら True }
function TCsSheetData.RenameOwn: Boolean;
var
  Pp: TCsCellMap.PDictionaryPair;
  Keys: array of Int64;
  News: array of string;
  N, I: Integer;
  X: TCsCell;
  Src: string;
begin
  Result := False;
  if Book = nil then Exit;
  N := 0;
  for Pp in Cells.Pairs do
    if Pp^.Value.Kind = ckFormula then
    begin
      Src := Book.Engine.FormulaSource(SheetId, Integer(Pp^.Key mod CsMaxCols), Integer(Pp^.Key div CsMaxCols));
      if (Src = '') or (Src = Pp^.Value.Raw) then Continue;
      if N >= Length(Keys) then
      begin
        SetLength(Keys, Length(Keys) * 2 + 16);
        SetLength(News, Length(Keys));
      end;
      Keys[N] := Pp^.Key;
      News[N] := Src;
      Inc(N);
    end;
  if N = 0 then Exit;
  for I := 0 to N - 1 do
    if Cells.TryGetValue(Keys[I], X) then
    begin
      X.Raw := News[I];
      Cells.AddOrSetValue(Keys[I], X);
    end;
  Changed(dcNames, CsAllRange);
  Result := True;
end;

{ 記録を、前の状態（AUndo）か、後の状態に当てる（データ・数式。画面の列幅などは、画面が受け持つ）。
  順番：セル → 数式（他のシートの式・名前の定義も）→ 行と列 → 結合 }
procedure TCsSheetData.ApplyRec(ARec: TCsUndoRec; AUndo: Boolean);
var
  I: Integer;
  B: TCsWorkbook;
  Hid: Boolean;
begin
  ApplyCells(ARec, AUndo);
  if FormulasEnabled and ((Book <> nil) or (ARec.NC > 0)) then
  begin
    { 戻した（やり直した）セルを、エンジンに伝える。結果は、依存先から計算し直す }
    B := Book;
    if B <> nil then B.Engine.BeginUpdate;
    try
      for I := 0 to ARec.NC - 1 do FormulaSyncKey(ARec.Cells[I].Key, False);
      for I := 0 to ARec.NF - 1 do ApplyForeign(ARec.Foreign[I], AUndo);
      { 行列の挿入・削除で直した、名前の定義（E15） }
      if Book <> nil then
        for I := 0 to High(ARec.NameEnts) do
          if AUndo then Book.Engine.SetNameText(ARec.NameEnts[I].Name, ARec.NameEnts[I].Scope, ARec.NameEnts[I].OldText)
          else Book.Engine.SetNameText(ARec.NameEnts[I].Name, ARec.NameEnts[I].Scope, ARec.NameEnts[I].NewText);
    finally
      if B <> nil then B.Engine.EndUpdate;
    end;
  end;
  ApplyInts(ARec, AUndo);
  Hid := False;
  for I := 0 to ARec.NI - 1 do
    if ARec.Ints[I].Kind = 5 then Hid := True;
  if Hid then HiddenChanged;
  ApplyMerges(ARec, AUndo);
  ApplyConds(ARec, AUndo);
  ApplyImages(ARec, AUndo);
  ApplyObjs(ARec, AUndo);              // 拡張 S1
  ApplyPage(ARec, AUndo);              // 拡張 S1
  Inc(FCondGen);
end;

function TCsSheetData.Undo: Boolean;
var
  R: TCsUndoRec;
begin
  R := PopUndo;
  if R = nil then Exit(False);
  BeginUpdate;
  try
    ChgOn := False;
    ApplyRec(R, True);
    NoteRecChange(R);
    Changed(dcStructure, CsAllRange);
  finally
    EndUpdate;
  end;
  FireChange;
  PushRedo(R);
  Result := True;
end;

function TCsSheetData.Redo: Boolean;
var
  R: TCsUndoRec;
begin
  R := PopRedo;
  if R = nil then Exit(False);
  BeginUpdate;
  try
    ChgOn := False;
    ApplyRec(R, False);
    NoteRecChange(R);
    Changed(dcStructure, CsAllRange);
  finally
    EndUpdate;
  end;
  FireChange;
  PushUndo(R);
  Result := True;
end;

{ 行（列）の番号を持つ表を、ずらす。変わるキーは、先に元に戻す記録へ入れる }
procedure TCsSheetData.ShiftMap(AKind: Integer; AMap: TCsIntMap; AAt, ACount, ALimit: Integer; AInsert: Boolean);
var
  Keys, NewK, Vals: array of Integer;
  I, K, N: Integer;
begin
  Keys := AMap.Keys.ToArray;
  N := Length(Keys);
  SetLength(NewK, N);
  SetLength(Vals, N);
  for I := 0 to N - 1 do
  begin
    K := Keys[I];
    Vals[I] := AMap[K];
    NewK[I] := K;
    if K >= AAt then
      if AInsert then
      begin
        NewK[I] := K + ACount;
        if NewK[I] >= ALimit then NewK[I] := -1;
      end
      else if K < AAt + ACount then NewK[I] := -1
      else NewK[I] := K - ACount;
  end;
  for I := 0 to N - 1 do
    if NewK[I] <> Keys[I] then
    begin
      RecordInt(AKind, Keys[I]);
      if NewK[I] >= 0 then RecordInt(AKind, NewK[I]);
    end;
  for I := 0 to N - 1 do
    if NewK[I] <> Keys[I] then AMap.Remove(Keys[I]);
  for I := 0 to N - 1 do
    if (NewK[I] <> Keys[I]) and (NewK[I] >= 0) then AMap.AddOrSetValue(NewK[I], Vals[I]);
end;

type
  TCsMove = record
    OldKey, NewKey: Int64;
    Del: Boolean;
    Cell: TCsCell;
  end;

function TCsSheetData.InsertCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
begin
  Result := ShiftCells(ARange, AShift, True);
end;

function TCsSheetData.DeleteCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
begin
  Result := ShiftCells(ARange, AShift, False);
end;

{ セル・行・列の挿入と削除（TCsheet 設計書 6.4・18.6）。押し出されるセルに内容がある・結合を分けるときは、何も変えずに False }
function TCsSheetData.ShiftCells(const ARange: TCsRange; AShift: TCsShift; AInsert: Boolean): Boolean;
var
  SyncKeys: array of Int64;
  NS: Integer;
  Vert, Whole: Boolean;
  L, N, Cnt, BA, BB: Integer;      // L：始まりの行（列）、N：数、Cnt：行（列）の数、BA〜BB：ずらす帯（列・行の範囲）
  Moves: array of TCsMove;
  NM, I, C, R, Line, Cross, NL: Integer;
  K: Int64;
  X: TCsCell;
  NewM: array of TCsRange;
  NMc: Integer;
  M: TCsRange;
  A1, A2, B1, B2, H, Removed, NA1, NA2: Integer;
  Ed: TCsfEdit;
  Fast, HasSpill: Boolean;
  Pp: PCsCellPair;
  OldEnd: Integer;

  procedure GetM(const AM: TCsRange; out AA1, AA2, AB1, AB2: Integer);
  begin
    if Vert then begin AA1 := AM.Row1; AA2 := AM.Row2; AB1 := AM.Col1; AB2 := AM.Col2; end
    else begin AA1 := AM.Col1; AA2 := AM.Col2; AB1 := AM.Row1; AB2 := AM.Row2; end;
  end;

  procedure SetM(var AM: TCsRange; AA1, AA2: Integer);
  begin
    if Vert then begin AM.Row1 := AA1; AM.Row2 := AA2; end
    else begin AM.Col1 := AA1; AM.Col2 := AA2; end;
  end;

begin
  Result := False;
  CheckRange(ARange);
  Vert := AShift in [shDown, shEntireRow];
  Whole := AShift in [shEntireRow, shEntireCol];
  if Vert then
  begin
    L := ARange.Row1; N := ARange.Row2 - ARange.Row1 + 1; Cnt := RowCount;
    if Whole then begin BA := 0; BB := ColCount - 1; end else begin BA := ARange.Col1; BB := ARange.Col2; end;
  end
  else
  begin
    L := ARange.Col1; N := ARange.Col2 - ARange.Col1 + 1; Cnt := ColCount;
    if Whole then begin BA := 0; BB := RowCount - 1; end else begin BA := ARange.Row1; BB := ARange.Row2; end;
  end;
  { 速い道（2026-12-06）：行（列）全体の挿入・削除で、元に戻す記録を取らないとき（UndoLimit = 0 など）は、
    セルの置き場の行（列）を、まとめてずらす。エンジンには、式のセルだけを 1 つずつ伝え、ほかのセルは、
    動いた長方形として 1 回で伝える。こぼれ出しの子があるときは、前の道（1 つずつ）にする }
  Fast := Whole and (CurRec = nil) and ((JDepth > 0) or (ImportDepth > 0) or (UndoLimit = 0));
  HasSpill := False;
  { 動かすセルを集める（速い道では、式のセルだけ）。押し出されて消えるセルに内容があれば、中止 }
  Moves := nil;
  SetLength(Moves, 16);
  NM := 0;
  for Pp in Cells.Pairs do
  begin
    K := Pp^.Key;
    C := Integer(K mod CsMaxCols);
    R := Integer(K div CsMaxCols);
    if Vert then begin Line := R; Cross := C; end else begin Line := C; Cross := R; end;
    if (Cross < BA) or (Cross > BB) or (Line < L) then Continue;
    if Pp^.Value.SpillOf then begin HasSpill := True; Continue; end;   // 子は、動かさない（アンカーが、作り直す）
    NL := -1;
    if AInsert then
    begin
      NL := Line + N;
      if (NL >= Cnt) and (Pp^.Value.Kind <> ckEmpty) then Exit;   // 内容が押し出される：何も変えない
    end;
    if Fast and (Pp^.Value.Kind <> ckFormula) then Continue;
    if NM >= Length(Moves) then SetLength(Moves, NM * 2);
    Moves[NM].OldKey := K;
    Moves[NM].NewKey := K;
    if not Fast then Moves[NM].Cell := Pp^.Value;
    Moves[NM].Del := False;
    if AInsert then
    begin
      if NL >= Cnt then Moves[NM].Del := True;
    end
    else if Line < L + N then
      Moves[NM].Del := True
    else
      NL := Line - N;
    if not Moves[NM].Del then
      if Vert then Moves[NM].NewKey := Int64(NL) * CsMaxCols + C else Moves[NM].NewKey := Int64(R) * CsMaxCols + NL;
    Inc(NM);
  end;
  if Fast and HasSpill then
  begin
    { こぼれ出しの子がある：前の道で、全部のセルを集め直す }
    Fast := False;
    NM := 0;
    for Pp in Cells.Pairs do
    begin
      K := Pp^.Key;
      C := Integer(K mod CsMaxCols);
      R := Integer(K div CsMaxCols);
      if Vert then begin Line := R; Cross := C; end else begin Line := C; Cross := R; end;
      if (Cross < BA) or (Cross > BB) or (Line < L) or Pp^.Value.SpillOf then Continue;
      if NM >= Length(Moves) then SetLength(Moves, NM * 2);
      Moves[NM].OldKey := K;
      Moves[NM].NewKey := K;
      Moves[NM].Cell := Pp^.Value;
      Moves[NM].Del := False;
      NL := -1;
      if AInsert then
      begin
        NL := Line + N;
        if NL >= Cnt then Moves[NM].Del := True;
      end
      else if Line < L + N then
        Moves[NM].Del := True
      else
        NL := Line - N;
      if not Moves[NM].Del then
        if Vert then Moves[NM].NewKey := Int64(NL) * CsMaxCols + C else Moves[NM].NewKey := Int64(R) * CsMaxCols + NL;
      Inc(NM);
    end;
  end;
  { 結合：分けてしまうときは、中止。それ以外は、ずらす・広げる・縮める }
  NewM := nil;
  SetLength(NewM, MergeCount);
  NMc := 0;
  for I := 0 to MergeCount - 1 do
  begin
    M := Merges[I];
    GetM(M, A1, A2, B1, B2);
    if (B2 < BA) or (B1 > BB) or (A2 < L) then begin NewM[NMc] := M; Inc(NMc); Continue; end;
    if (B1 < BA) or (B2 > BB) then Exit;              // 帯の途中で、結合を分ける
    if AInsert then
    begin
      if A1 >= L then begin NA1 := A1 + N; NA2 := A2 + N; end
      else begin NA1 := A1; NA2 := A2 + N; end;
      if NA1 >= Cnt then Continue;
      if NA2 >= Cnt then NA2 := Cnt - 1;
    end
    else
    begin
      if A1 >= L + N then begin NA1 := A1 - N; NA2 := A2 - N; end
      else
      begin
        Removed := Max(0, Min(A2, L + N - 1) - Max(A1, L) + 1);
        H := A2 - A1 + 1 - Removed;
        if H <= 0 then Continue;
        if A1 < L then NA1 := A1 else NA1 := L;
        NA2 := NA1 + H - 1;
      end;
    end;
    SetM(M, NA1, NA2);
    if (M.Col1 = M.Col2) and (M.Row1 = M.Row2) then Continue;
    NewM[NMc] := M;
    Inc(NMc);
  end;
  { ここから変える }
  BeginOp;
  try
    if Fast and (CurRec <> nil) then
      raise Exception.Create('ShiftCells: 速い道で、記録が始まった');   // 起きないはず（上の条件で、記録しないことを確かめた）
    OldEnd := Cells.RowEnd;
    if Fast then
    begin
      if Vert then Cells.ShiftRowsBulk(L, N, Cnt, AInsert) else Cells.ShiftColsBulk(L, N, Cnt, AInsert);
      if Vert then NoteChange(0, L, ColCount - 1, Max(L, Min(Cnt, OldEnd + N) - 1))
      else NoteChange(L, 0, ColCount - 1, Max(0, OldEnd - 1));
    end
    else
    begin
      for I := 0 to NM - 1 do
      begin
        RecordCell(Moves[I].OldKey);
        if not Moves[I].Del then RecordCell(Moves[I].NewKey);
      end;
      for I := 0 to NM - 1 do Cells.Remove(Moves[I].OldKey);
      for I := 0 to NM - 1 do
        if not Moves[I].Del then Cells.AddOrSetValue(Moves[I].NewKey, Moves[I].Cell);
    end;
    { 式の参照を直す（このシートを指す、全シートの式） }
    Ed := Default(TCsfEdit);
    Ed.Sheet := Name;
    if Whole then
    begin
      if Vert then begin if AInsert then Ed.Kind := ekInsertRows else Ed.Kind := ekDeleteRows; end
      else begin if AInsert then Ed.Kind := ekInsertCols else Ed.Kind := ekDeleteCols; end;
      Ed.At := L;
      Ed.Count := N;
    end
    else
    begin
      if Vert then begin if AInsert then Ed.Kind := ekShiftDown else Ed.Kind := ekShiftUp; end
      else begin if AInsert then Ed.Kind := ekShiftRight else Ed.Kind := ekShiftLeft; end;
      Ed.Col1 := ARange.Col1; Ed.Col2 := ARange.Col2; Ed.Row1 := ARange.Row1; Ed.Row2 := ARange.Row2;
      if Vert then Ed.Row1 := L else Ed.Col1 := L;
      Ed.Count := N;
    end;
    ShiftFormulas(Ed);
    try
      { 動いたセルの、前と後の位置を知らせる。同じ位置（前の位置が、別のセルの後の位置）は、1 回だけ（A3） }
      SetLength(SyncKeys, NM * 2);
      NS := 0;
      for I := 0 to NM - 1 do
      begin
        SyncKeys[NS] := Moves[I].OldKey;
        Inc(NS);
        if not Moves[I].Del then
        begin
          SyncKeys[NS] := Moves[I].NewKey;
          Inc(NS);
        end;
      end;
      SetLength(SyncKeys, NS);
      if NS > 1 then specialize TArrayHelper<Int64>.Sort(SyncKeys);
      for I := 0 to NS - 1 do
        if (I = 0) or (SyncKeys[I] <> SyncKeys[I - 1]) then FormulaSyncKey(SyncKeys[I]);
      { 速い道：式でないセルは、動いた長方形として、まとめて伝える }
      if Fast and FormulasEnabled and (Book <> nil) then
      begin
        if Vert then Book.Engine.NotifyRectChanged(SheetId, 0, L, CsMaxCols - 1, Max(L, Min(Cnt, OldEnd + N) - 1))
        else Book.Engine.NotifyRectChanged(SheetId, L, 0, CsMaxCols - 1, Max(0, OldEnd - 1));
      end;
    finally
      if FormulasEnabled and (Book <> nil) then Book.Engine.EndKeep;     // A2：値の変わらない式の窓を閉じる
    end;
    if Whole then
    begin
      if Vert then
      begin
        ShiftMap(0, RowStyle, L, N, Cnt, AInsert);
        ShiftMap(3, RowH, L, N, Cnt, AInsert);
        ShiftMap(5, HidRows, L, N, Cnt, AInsert);
      end
      else
      begin
        ShiftMap(1, ColStyle, L, N, Cnt, AInsert);
        ShiftMap(2, ColW, L, N, Cnt, AInsert);
        ShiftMap(4, HidCols, L, N, Cnt, AInsert);
      end;
    end;
    RecordMerge;
    SetLength(Merges, NMc);
    for I := 0 to NMc - 1 do Merges[I] := NewM[I];
    MergeCount := NMc;
    if CondCount > 0 then ShiftConds(Vert, AInsert, L, N, Cnt, BA, BB, Ed);      // 段階 F5
    if Whole then ShiftImages(Vert, AInsert, L, N, Cnt);                       // 段階 F9
    if Whole then ShiftObjs(Vert, AInsert, L, N, Cnt);                         // 拡張 S1
    if Whole then ShiftBreaks(Vert, AInsert, L, N);                            // 拡張 S1
  finally
    EndOp;
  end;
  HiddenChanged;
  UsedValid := False;
  AutoH.Clear;                       // 行の高さは、画面が決め直す
  FitRows.Clear;
  Changed(dcStructure, CsAllRange);
  Result := True;
end;

{ 範囲の端（下へなら上の行・右へなら左の列…）のセルを、残りに写す（式は、ずれた分だけ参照をずらす）。写したら True }
function TCsSheetData.Fill(const ARange: TCsRange; ADir: TCsFillDir): Boolean;
var
  C, R, SC, SR: Integer;
  X: TCsCell;
begin
  Result := False;
  CheckRange(ARange);
  if (ADir in [fdDown, fdUp]) and (ARange.Row2 = ARange.Row1) then Exit;
  if (ADir in [fdRight, fdLeft]) and (ARange.Col2 = ARange.Col1) then Exit;
  BeginOp;
  try
    case ADir of
      fdDown, fdUp:
        begin
          if ADir = fdDown then SR := ARange.Row1 else SR := ARange.Row2;
          for C := ARange.Col1 to ARange.Col2 do
          begin
            if not Cells.TryGetValue(CellKey(C, SR), X) then
            begin
              X := Default(TCsCell);
              X.Style := BaseStyleId(C, SR);
            end;
            for R := ARange.Row1 to ARange.Row2 do
            begin
              if R = SR then Continue;
              RecordCell(CellKey(C, R));
              PutCell(C, R, TransCellAt(C, SR, X, 0, R - SR));
            end;
          end;
        end;
    else
      begin
        if ADir = fdRight then SC := ARange.Col1 else SC := ARange.Col2;
        for R := ARange.Row1 to ARange.Row2 do
        begin
          if not Cells.TryGetValue(CellKey(SC, R), X) then
          begin
            X := Default(TCsCell);
            X.Style := BaseStyleId(SC, R);
          end;
          for C := ARange.Col1 to ARange.Col2 do
          begin
            if C = SC then Continue;
            RecordCell(CellKey(C, R));
            PutCell(C, R, TransCellAt(SC, R, X, C - SC, 0));
          end;
        end;
      end;
    end;
  finally
    EndOp;
  end;
  Changed(dcCells, CsAllRange);
  Result := True;
end;

{ 結合セルの番号（なければ -1） }
function TCsSheetData.FindMerge(ACol, ARow: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to MergeCount - 1 do
    with Merges[I] do
      if (ACol >= Col1) and (ACol <= Col2) and (ARow >= Row1) and (ARow <= Row2) then
      begin
        Result := I;
        Exit;
      end;
  Result := -1;
end;

{ 範囲に触れる結合を、全部含む大きさまで広げる }
function TCsSheetData.ExpandMerges(const ARange: TCsRange): TCsRange;
var
  I: Integer;
  Again: Boolean;
begin
  Result := ARange;
  if MergeCount = 0 then Exit;
  repeat
    Again := False;
    for I := 0 to MergeCount - 1 do
      with Merges[I] do
        if (Col1 <= Result.Col2) and (Col2 >= Result.Col1) and (Row1 <= Result.Row2) and (Row2 >= Result.Row1) then
          if (Col1 < Result.Col1) or (Col2 > Result.Col2) or (Row1 < Result.Row1) or (Row2 > Result.Row2) then
          begin
            Result.Col1 := Min(Result.Col1, Col1); Result.Col2 := Max(Result.Col2, Col2);
            Result.Row1 := Min(Result.Row1, Row1); Result.Row2 := Max(Result.Row2, Row2);
            Again := True;
          end;
  until not Again;
end;

{ 範囲を結合する。範囲に触れる結合は、解いて、1 つにまとめる。左上のセルの内容と書式だけを残す。結合したら True（AMerged は、結合した範囲） }
function TCsSheetData.MergeRange(const ARange: TCsRange; out AMerged: TCsRange): Boolean;
var
  R: TCsRange;
  I, C, Rw, N: Integer;
  X, Anc: TCsCell;
  St: TCsStyle;
  Keep: array of TCsRange;
begin
  Result := False;
  CheckRange(ARange);
  R := ExpandMerges(ARange);
  AMerged := R;
  if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then Exit;
  if StyleCount = 0 then StyleIdOf(CsDefaultStyle);
  BeginOp;
  try
    RecordMerge;
    { 触れる結合を外す }
    SetLength(Keep, MergeCount);
    N := 0;
    for I := 0 to MergeCount - 1 do
      if not ((Merges[I].Col1 <= R.Col2) and (Merges[I].Col2 >= R.Col1) and (Merges[I].Row1 <= R.Row2) and (Merges[I].Row2 >= R.Row1)) then
      begin
        Keep[N] := Merges[I];
        Inc(N);
      end;
    SetLength(Merges, N + 1);
    for I := 0 to N - 1 do Merges[I] := Keep[I];
    Merges[N] := R;
    MergeCount := N + 1;
    UsedValid := False;
    { 左上以外は、内容を消し、書式を左上に合わせる（罫線は、それぞれのセルのまま） }
    if not Cells.TryGetValue(CellKey(R.Col1, R.Row1), Anc) then
    begin
      Anc := Default(TCsCell);
      Anc.Style := BaseStyleId(R.Col1, R.Row1);
    end;
    for Rw := R.Row1 to R.Row2 do
      for C := R.Col1 to R.Col2 do
      begin
        if (C = R.Col1) and (Rw = R.Row1) then Continue;
        if not Cells.TryGetValue(CellKey(C, Rw), X) then X := Default(TCsCell);
        X.Raw := ''; X.Kind := ckEmpty; X.Num := 0; X.CKind := ckEmpty; X.CText := '';
        St := Styles[Anc.Style];
        St.Borders := Styles[StyleIdAt(C, Rw)].Borders;
        St.Diagonal := Styles[StyleIdAt(C, Rw)].Diagonal;
        X.Style := StyleIdOf(St);
        PutCell(C, Rw, X);
      end;
  finally
    EndOp;
  end;
  Changed(dcMerge, CsAllRange);
  Result := True;
end;

{ 範囲に触れる結合を、解く。解いたら True（AHit は、はじめに見つけた結合） }
function TCsSheetData.UnmergeRange(const ARange: TCsRange; out AHit: TCsRange): Boolean;
var
  I, N: Integer;
  Keep: array of TCsRange;
begin
  Result := False;
  AHit := ARange;
  CheckRange(ARange);
  for I := 0 to MergeCount - 1 do
    if (Merges[I].Col1 <= ARange.Col2) and (Merges[I].Col2 >= ARange.Col1) and
       (Merges[I].Row1 <= ARange.Row2) and (Merges[I].Row2 >= ARange.Row1) then
    begin
      if not Result then AHit := Merges[I];
      Result := True;
    end;
  if not Result then Exit;
  BeginOp;
  try
    RecordMerge;
    SetLength(Keep, MergeCount);
    N := 0;
    for I := 0 to MergeCount - 1 do
      if not ((Merges[I].Col1 <= ARange.Col2) and (Merges[I].Col2 >= ARange.Col1) and
              (Merges[I].Row1 <= ARange.Row2) and (Merges[I].Row2 >= ARange.Row1)) then
      begin
        Keep[N] := Merges[I];
        Inc(N);
      end;
    SetLength(Merges, N);
    for I := 0 to N - 1 do Merges[I] := Keep[I];
    MergeCount := N;
    UsedValid := False;
  finally
    EndOp;
  end;
  Changed(dcMerge, CsAllRange);
end;

procedure TCsSheetData.PatchCell(ACol, ARow: Integer; const APatch: TCsStylePatch);
var
  C: TCsCell;
  Id: Integer;
begin
  if not Cells.TryGetValue(CellKey(ACol, ARow), C) then
  begin
    C := Default(TCsCell);
    C.Style := BaseStyleId(ACol, ARow);
  end;
  Id := PatchId(C.Style, APatch);
  if Id = C.Style then Exit;
  C.Style := Id;
  PutCell(ACol, ARow, C);
end;

{ 範囲に書式を重ねる。行・列・シート全体のときは、行・列・シートの書式も変える（TCsheet 設計書 3.2）。
  記録の始まり・終わり（BeginOp・EndOp）は、呼ぶ側 }
procedure TCsSheetData.ApplyStyleCore(const ARange: TCsRange; const APatch: TCsStylePatch);
var
  AllC, AllR: Boolean;
  Keys: specialize TArray<Int64>;
  Ints: specialize TArray<Integer>;
  K: Int64;
  C, R, I, Id: Integer;
  Cell_: TCsCell;

  procedure PatchKeep(ACol, ARow, ABase: Integer);       // 交差のセルを置いて、重ねる
  var
    X: TCsCell;
  begin
    if not Cells.TryGetValue(CellKey(ACol, ARow), X) then
    begin
      X := Default(TCsCell);
      X.Style := ABase;
    end;
    X.Style := PatchId(X.Style, APatch);
    RecordCell(CellKey(ACol, ARow));
    Cells.AddOrSetValue(CellKey(ACol, ARow), X);
    UsedCol := Max(UsedCol, ACol);
    UsedRow := Max(UsedRow, ARow);
  end;

begin
  CheckRange(ARange);
  if APatch.Fields = [] then Exit;
  if StyleCount = 0 then StyleIdOf(CsDefaultStyle);
  AllC := (ARange.Col1 = 0) and (ARange.Col2 = ColCount - 1);
  AllR := (ARange.Row1 = 0) and (ARange.Row2 = RowCount - 1);
  if AllC and AllR then
  begin
    RecordInt(6, 0);
    SheetStyle := PatchId(SheetStyle, APatch);
    Ints := RowStyle.Keys.ToArray;
    for I in Ints do begin RecordInt(0, I); RowStyle.AddOrSetValue(I, PatchId(RowStyle[I], APatch)); end;
    Ints := ColStyle.Keys.ToArray;
    for I in Ints do begin RecordInt(1, I); ColStyle.AddOrSetValue(I, PatchId(ColStyle[I], APatch)); end;
  end
  else if AllR then
  begin
    { 列全体：行の書式がある行との交差は、行の書式から作って重ねる }
    for C := ARange.Col1 to ARange.Col2 do
    begin
      for R in RowStyle.Keys.ToArray do
        if not Cells.ContainsKey(CellKey(C, R)) then
        begin
          Cell_ := Default(TCsCell);
          Cell_.Style := RowStyle[R];
          RecordCell(CellKey(C, R));
          Cells.Add(CellKey(C, R), Cell_);
        end;
      if not ColStyle.TryGetValue(C, Id) then Id := SheetStyle;
      RecordInt(1, C);
      ColStyle.AddOrSetValue(C, PatchId(Id, APatch));
    end;
  end
  else if AllC then
  begin
    { 行全体：はじめての行の書式なら、列の書式がある列との交差に、列の書式から作ったセルを置く }
    for R := ARange.Row1 to ARange.Row2 do
    begin
      if not RowStyle.TryGetValue(R, Id) then
      begin
        Id := SheetStyle;
        for C in ColStyle.Keys.ToArray do
          if not Cells.ContainsKey(CellKey(C, R)) then PatchKeep(C, R, ColStyle[C])
          else PatchCell(C, R, APatch);
        { 重ね終えた交差のセルを、下でもう一度重ねても同じ結果になる（同じ項目を同じ値にするため） }
      end;
      RecordInt(0, R);
      RowStyle.AddOrSetValue(R, PatchId(Id, APatch));
    end;
  end
  else
  begin
    for R := ARange.Row1 to ARange.Row2 do
      for C := ARange.Col1 to ARange.Col2 do PatchCell(C, R, APatch);
    Changed(dcStyle, CsAllRange);
    Exit;
  end;
  { すでにあるセル }
  Keys := Cells.Keys;
  for K in Keys do
  begin
    C := K mod CsMaxCols;
    R := K div CsMaxCols;
    if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) or (R > ARange.Row2) then Continue;
    Cell_ := Cells[K];
    Cell_.Style := PatchId(Cell_.Style, APatch);
    PutCell(C, R, Cell_);
  end;
  UsedValid := False;
  Changed(dcStyle, CsAllRange);
end;

procedure TCsSheetData.ApplyStyle(const ARange: TCsRange; const APatch: TCsStylePatch);
begin
  if APatch.Fields = [] then Exit;
  BeginOp;
  try
    ApplyStyleCore(ARange, APatch);
  finally
    EndOp;
  end;
end;

{ 罫線（TCsheet 設計書 5.3）：となりのセルの、向かい合う辺にも同じ設定を書く }
procedure TCsSheetData.SideOf(ACol, ARow, ASide: Integer; AStyle: TCsLineStyle; AColor: TCsColor);
var
  P: TCsStylePatch;
begin
  if (ACol < 0) or (ARow < 0) or (ACol >= ColCount) or (ARow >= RowCount) then Exit;
  P := CsPatch([TCsStyleField(Ord(spBorderLeft) + ASide)]);
  P.Style.Borders[ASide].Style := AStyle;
  P.Style.Borders[ASide].Color := AColor;
  PatchCell(ACol, ARow, P);
end;

procedure TCsSheetData.BorderCore(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TCsColor);
var
  R: TCsRange;
  U: TCsRange;
  C, Rw: Integer;
  St: TCsLineStyle;
begin
  CheckRange(ARange);
  if StyleCount = 0 then StyleIdOf(CsDefaultStyle);
  R := ARange;
  { 行・列全体は、使っている範囲まで }
  U := UsedRange;
  if (R.Row1 = 0) and (R.Row2 = RowCount - 1) then R.Row2 := Min(R.Row2, U.Row2);
  if (R.Col1 = 0) and (R.Col2 = ColCount - 1) then R.Col2 := Min(R.Col2, U.Col2);
  if (R.Row2 < R.Row1) or (R.Col2 < R.Col1) then Exit;
  St := AStyle;
  if APreset = bpNone then St := lsNone;
  for Rw := R.Row1 to R.Row2 do
    for C := R.Col1 to R.Col2 do
    begin
      case APreset of
        bpNone, bpAll:
          begin
            SideOf(C, Rw, 0, St, AColor); SideOf(C, Rw, 1, St, AColor);
            SideOf(C, Rw, 2, St, AColor); SideOf(C, Rw, 3, St, AColor);
          end;
        bpOutline:
          begin
            if C = R.Col1 then SideOf(C, Rw, 0, St, AColor);
            if Rw = R.Row1 then SideOf(C, Rw, 1, St, AColor);
            if C = R.Col2 then SideOf(C, Rw, 2, St, AColor);
            if Rw = R.Row2 then SideOf(C, Rw, 3, St, AColor);
          end;
        bpTop: if Rw = R.Row1 then SideOf(C, Rw, 1, St, AColor);
        bpBottom: if Rw = R.Row2 then SideOf(C, Rw, 3, St, AColor);
        bpLeft: if C = R.Col1 then SideOf(C, Rw, 0, St, AColor);
        bpRight: if C = R.Col2 then SideOf(C, Rw, 2, St, AColor);
      end;
      { 外側のとなり }
      if (C = R.Col1) and (APreset in [bpNone, bpAll, bpOutline, bpLeft]) then SideOf(C - 1, Rw, 2, St, AColor);
      if (C = R.Col2) and (APreset in [bpNone, bpAll, bpOutline, bpRight]) then SideOf(C + 1, Rw, 0, St, AColor);
      if (Rw = R.Row1) and (APreset in [bpNone, bpAll, bpOutline, bpTop]) then SideOf(C, Rw - 1, 3, St, AColor);
      if (Rw = R.Row2) and (APreset in [bpNone, bpAll, bpOutline, bpBottom]) then SideOf(C, Rw + 1, 1, St, AColor);
    end;
end;

procedure TCsSheetData.ApplyBorder(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TCsColor);
begin
  BeginOp;
  try
    BorderCore(ARange, APreset, AStyle, AColor);
  finally
    EndOp;
  end;
  Changed(dcStyle, CsAllRange);
end;

procedure TCsSheetData.ClearContents(const ARange: TCsRange);
var
  K: Int64;
  C, R: Integer;
  X: TCsCell;
begin
  CheckRange(ARange);
  BeginOp;
  try
    for K in Cells.Keys do
    begin
      C := K mod CsMaxCols;
      R := K div CsMaxCols;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) or (R > ARange.Row2) then Continue;
      if not Cells.TryGetValue(K, X) then Continue;     // アンカーを消すと、子は、先に消える
      if (X.Kind = ckEmpty) or X.SpillOf then Continue;   // 子は、導かれた値：Delete では、消えない
      X.Raw := '';
      X.Kind := ckEmpty;
      X.Num := 0;
      PutCell(C, R, X);
    end;
  finally
    EndOp;
  end;
  Changed(dcCells, CsAllRange);
end;

procedure TCsSheetData.ClearFormats(const ARange: TCsRange);
var
  P: TCsStylePatch;
  Hit: TCsRange;
begin
  P := CsPatch([Low(TCsStyleField)..High(TCsStyleField)]);
  BeginOp;
  try
    UnmergeRange(ARange, Hit);
    CondRemoveWhere(ARange, True);                         // 段階 F5：すっかり入っている規則
    ApplyStyleCore(ARange, P);
    BorderCore(ARange, bpNone, lsNone, CsClBlack);       // 範囲のまわりの、となりの辺も消す
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.ClearAll(const ARange: TCsRange);
begin
  BeginOp;
  try
    ClearContents(ARange);
    ClearFormats(ARange);
    ClearComments(ARange);
    ClearHyperlinks(ARange);
  finally
    EndOp;
  end;
end;
