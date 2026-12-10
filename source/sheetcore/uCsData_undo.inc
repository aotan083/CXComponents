{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData の一部（{$I} で取り込む）：元に戻す・やり直す（段階 D5。TCsheet 設計書 13 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ ---------- 元に戻す（段階 D5。TCsheet 設計書 13 章） ---------- }

procedure TCsSheetData.FreeUndoList(AList: Classes.TList);
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do TCsUndoRec(AList[I]).Free;
  AList.Clear;
  if AList = UndoList then UndoWeight := 0;
end;

procedure TCsSheetData.RecordMerge;
var
  I: Integer;
begin
  if (CurRec = nil) or CurRec.HasMerge then Exit;
  CurRec.HasMerge := True;
  SetLength(CurRec.MB, MergeCount);
  for I := 0 to MergeCount - 1 do CurRec.MB[I] := Merges[I];
end;

procedure TCsSheetData.RecordCell(AKey: Int64);
var
  I, N: Integer;
  P: PCsCell;
begin
  NoteChange(AKey mod CsMaxCols, AKey div CsMaxCols, AKey mod CsMaxCols, AKey div CsMaxCols);
  if CurRec = nil then Exit;
  N := CurRec.NC;
  { 段階 P3：少ない間は、端から探す（1 つのセルを書く操作で、索引を作らない） }
  if N < CsRecLinear then
  begin
    for I := 0 to N - 1 do
      if CurRec.Cells[I].Key = AKey then Exit;
  end
  else if CellIdx.ContainsKey(AKey) then Exit;
  if N >= Length(CurRec.Cells) then SetLength(CurRec.Cells, Max(4, N * 2));
  { 新しい所は、SetLength で空（HasA = False・A は空）。前の状態だけを書く }
  CurRec.Cells[N].Key := AKey;
  P := Cells.Find(AKey);
  if (P <> nil) and not P^.SpillOf then                  // 子は、記録に載せない（元に戻すと、空）
  begin
    CurRec.Cells[N].HadB := True;
    CurRec.Cells[N].B := P^;
  end;
  Inc(N);
  CurRec.NC := N;
  if N = CsRecLinear then
    for I := 0 to N - 1 do CellIdx.Add(CurRec.Cells[I].Key, I)
  else if N > CsRecLinear then
    CellIdx.Add(AKey, N - 1);
end;

function TCsSheetData.IntRead(AKind, AKey: Integer; out AValue: Integer): Boolean;
begin
  AValue := 0;
  case AKind of
    0: Result := RowStyle.TryGetValue(AKey, AValue);
    1: Result := ColStyle.TryGetValue(AKey, AValue);
    2: Result := ColW.TryGetValue(AKey, AValue);
    3: Result := RowH.TryGetValue(AKey, AValue);
    4: Result := HidCols.TryGetValue(AKey, AValue);
    5: Result := HidRows.TryGetValue(AKey, AValue);
    6: begin AValue := SheetStyle; Result := True; end;
    7: begin AValue := FrozenRows; Result := True; end;
  else
    begin AValue := FrozenCols; Result := True; end;
  end;
end;

procedure TCsSheetData.IntWrite(AKind, AKey: Integer; AHas: Boolean; AValue: Integer);

  procedure Put(AMap: TCsIntMap);
  begin
    if AHas then AMap.AddOrSetValue(AKey, AValue) else AMap.Remove(AKey);
  end;

begin
  case AKind of
    0: Put(RowStyle);
    1: Put(ColStyle);
    2: Put(ColW);
    3: Put(RowH);
    4: Put(HidCols);
    5: Put(HidRows);
    6: SheetStyle := AValue;
    7: FrozenRows := AValue;
  else
    FrozenCols := AValue;
  end;
end;

procedure TCsSheetData.RecordInt(AKind, AKey: Integer);
var
  E: TCsIntEnt;
  K: Int64;
  I: Integer;
begin
  case AKind of
    0: NoteChange(0, AKey, ColCount - 1, AKey);            // 行の書式
    1: NoteChange(AKey, 0, AKey, RowCount - 1);            // 列の書式
    6: NoteChange(0, 0, ColCount - 1, RowCount - 1);       // シート全体の書式
  end;
  if CurRec = nil then Exit;
  K := Int64(AKind) * 4294967296 + AKey;
  if CurRec.NI < CsRecLinear then
  begin
    for I := 0 to CurRec.NI - 1 do
      if (CurRec.Ints[I].Kind = AKind) and (CurRec.Ints[I].Key = AKey) then Exit;
  end
  else if IntIdx.ContainsKey(K) then Exit;
  E.Kind := AKind;
  E.Key := AKey;
  E.HadB := IntRead(AKind, AKey, E.B);
  E.HasA := False;
  E.A := 0;
  if CurRec.NI >= Length(CurRec.Ints) then SetLength(CurRec.Ints, Max(4, CurRec.NI * 2));
  CurRec.Ints[CurRec.NI] := E;
  Inc(CurRec.NI);
  if CurRec.NI = CsRecLinear then
    for I := 0 to CurRec.NI - 1 do IntIdx.Add(Int64(CurRec.Ints[I].Kind) * 4294967296 + CurRec.Ints[I].Key, I)
  else if CurRec.NI > CsRecLinear then
    IntIdx.Add(K, CurRec.NI - 1);
end;

procedure TCsSheetData.BeginRecord;
begin
  Inc(JDepth);
  if (JDepth = 1) and (ImportDepth = 0) then ChgOn := False;
  if (JDepth = 1) and (ImportDepth = 0) and (UndoLimit > 0) and (CurRec = nil) then
  begin
    CurRec := TCsUndoRec.Create;
    if CellIdx.Count > 0 then CellIdx.Clear;
    if IntIdx.Count > 0 then IntIdx.Clear;
  end;
end;

function TCsSheetData.EndRecord: Boolean;
begin
  Result := False;
  if JDepth > 0 then Dec(JDepth);
  if (JDepth = 0) and (CurRec <> nil) then Result := FinishRecord;
end;

{ 記録を終える：後の状態を読み、変わっていなければ捨て、変わっていれば積む（積んだら True） }
function TCsSheetData.FinishRecord: Boolean;
var
  R: TCsUndoRec;
  I, N: Integer;
  V: Integer;
  P: PCsCell;
begin
  Result := False;
  R := CurRec;
  CurRec := nil;
  N := 0;
  for I := 0 to R.NC - 1 do
  begin
    P := Cells.Find(R.Cells[I].Key);
    R.Cells[I].HasA := (P <> nil) and not P^.SpillOf;
    if R.Cells[I].HasA then R.Cells[I].A := P^ else R.Cells[I].A := Default(TCsCell);
    if (R.Cells[I].HadB = R.Cells[I].HasA) and
       (not R.Cells[I].HadB or CsSameCell(R.Cells[I].B, R.Cells[I].A)) then Continue;
    if N <> I then R.Cells[N] := R.Cells[I];
    Inc(N);
  end;
  R.NC := N;
  SetLength(R.Cells, N);
  N := 0;
  for I := 0 to R.NI - 1 do
  begin
    R.Ints[I].HasA := IntRead(R.Ints[I].Kind, R.Ints[I].Key, V);
    R.Ints[I].A := V;
    if (R.Ints[I].HadB = R.Ints[I].HasA) and (not R.Ints[I].HadB or (R.Ints[I].B = R.Ints[I].A)) then Continue;
    if N <> I then R.Ints[N] := R.Ints[I];
    Inc(N);
  end;
  R.NI := N;
  SetLength(R.Ints, N);
  if R.HasMerge then
  begin
    SetLength(R.MA, MergeCount);
    for I := 0 to MergeCount - 1 do R.MA[I] := Merges[I];
    N := Length(R.MB);
    if N = Length(R.MA) then
    begin
      R.HasMerge := False;
      for I := 0 to N - 1 do
        if not CompareMem(@R.MB[I], @R.MA[I], SizeOf(TCsRange)) then R.HasMerge := True;
    end;
    if not R.HasMerge then begin R.MB := nil; R.MA := nil; end;
  end;
  if R.HasCond then FinishCond(R);
  if R.HasImg then FinishImages(R);
  if Length(R.ObjEnts) > 0 then FinishObjs(R);       // 拡張 S1
  if R.HasPage then FinishPage(R);                   // 拡張 S1
  if (R.NC = 0) and (R.NI = 0) and not R.HasMerge and not R.HasCond and not R.HasImg and (R.NF = 0) and
     (Length(R.ObjEnts) = 0) and not R.HasPage then
  begin
    R.Free;
    Exit;
  end;
  R.Weight := R.NC + R.NI + R.NF + Length(R.MB) + Length(R.MA) + Length(R.CB) + Length(R.CA) + Length(R.IB) + Length(R.IA) +
    Length(R.ObjEnts) + Ord(R.HasPage);
  Inc(Ver);
  R.Id := Ver;
  FreeUndoList(RedoList);
  UndoList.Add(R);
  Inc(UndoWeight, R.Weight);
  CurVer := R.Id;
  TrimUndo;
  Result := True;
end;

{ 古い記録を捨てる。重さの合計は、UndoWeight に持つ（段階 P3。積むたびに、全部を足し直さない） }
procedure TCsSheetData.TrimUndo;
begin
  while (UndoList.Count > UndoLimit) or ((UndoList.Count > 1) and (UndoWeight > CsUndoMaxWeight)) do
  begin
    Dec(UndoWeight, TCsUndoRec(UndoList[0]).Weight);
    TCsUndoRec(UndoList[0]).Free;
    UndoList.Delete(0);
    BaseVer := -1;
  end;
  if UndoList.Count = 0 then UndoWeight := 0;
end;

procedure TCsSheetData.SetUndoLimit(AValue: Integer);
begin
  UndoLimit := Max(0, AValue);
  TrimUndo;
  if UndoLimit = 0 then FreeUndoList(RedoList);
end;

function TCsSheetData.CanUndo: Boolean;
begin
  Result := UndoList.Count > 0;
end;

function TCsSheetData.CanRedo: Boolean;
begin
  Result := RedoList.Count > 0;
end;

procedure TCsSheetData.ClearUndo(AModified: Boolean);
begin
  FreeUndoList(UndoList);
  FreeUndoList(RedoList);
  if JDepth = 0 then FreeAndNil(CurRec);
  if AModified then SavedVer := -2 else SavedVer := 0;
  CurVer := 0;
  BaseVer := 0;
end;

procedure TCsSheetData.BeginImport;
begin
  if (ImportDepth = 0) and (JDepth = 0) then ChgOn := False;
  Inc(ImportDepth);
end;

procedure TCsSheetData.EndImport;
begin
  if ImportDepth > 0 then Dec(ImportDepth);
  if (ImportDepth = 0) and (JDepth = 0) then FireChange;   // 取り込みの全部を、1 回で知らせる
end;

function TCsSheetData.PopUndo: TCsUndoRec;
begin
  if UndoList.Count = 0 then Exit(nil);
  Result := TCsUndoRec(UndoList[UndoList.Count - 1]);
  UndoList.Delete(UndoList.Count - 1);
  Dec(UndoWeight, Result.Weight);
end;

procedure TCsSheetData.PushRedo(ARec: TCsUndoRec);
begin
  RedoList.Add(ARec);
  if UndoList.Count > 0 then CurVer := TCsUndoRec(UndoList[UndoList.Count - 1]).Id else CurVer := BaseVer;
end;

function TCsSheetData.PopRedo: TCsUndoRec;
begin
  if RedoList.Count = 0 then Exit(nil);
  Result := TCsUndoRec(RedoList[RedoList.Count - 1]);
  RedoList.Delete(RedoList.Count - 1);
end;

procedure TCsSheetData.PushUndo(ARec: TCsUndoRec);
begin
  UndoList.Add(ARec);
  Inc(UndoWeight, ARec.Weight);
  CurVer := ARec.Id;
end;

procedure TCsSheetData.ApplyCells(ARec: TCsUndoRec; AUndo: Boolean);
var
  I: Integer;
begin
  for I := 0 to ARec.NC - 1 do
    if AUndo then
    begin
      if ARec.Cells[I].HadB then Cells.AddOrSetValue(ARec.Cells[I].Key, ARec.Cells[I].B) else Cells.Remove(ARec.Cells[I].Key);
    end
    else
    begin
      if ARec.Cells[I].HasA then Cells.AddOrSetValue(ARec.Cells[I].Key, ARec.Cells[I].A) else Cells.Remove(ARec.Cells[I].Key);
    end;
  UsedValid := False;
end;

procedure TCsSheetData.ApplyInts(ARec: TCsUndoRec; AUndo: Boolean);
var
  I: Integer;
begin
  for I := 0 to ARec.NI - 1 do
    if AUndo then IntWrite(ARec.Ints[I].Kind, ARec.Ints[I].Key, ARec.Ints[I].HadB, ARec.Ints[I].B)
    else IntWrite(ARec.Ints[I].Kind, ARec.Ints[I].Key, ARec.Ints[I].HasA, ARec.Ints[I].A);
end;

procedure TCsSheetData.ApplyMerges(ARec: TCsUndoRec; AUndo: Boolean);
var
  I: Integer;
begin
  if not ARec.HasMerge then Exit;
  if AUndo then MergeCount := Length(ARec.MB) else MergeCount := Length(ARec.MA);
  SetLength(Merges, MergeCount);
  UsedValid := False;
  for I := 0 to MergeCount - 1 do
    if AUndo then Merges[I] := ARec.MB[I] else Merges[I] := ARec.MA[I];
end;
