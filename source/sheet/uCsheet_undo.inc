{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  元に戻す・やり直し・クリップボード（設計書 8・13 章） }

{ =====================  元に戻す・やり直し（設計書 13章）  ===================== }
{ 記録そのもの（積む・戻す・上限）は、データ層（TCsSheetData。段階 D5）。ここは、数式・画面・イベントを受け持つ }

procedure TCsheet.FreeUndoList(AList: Classes.TList);
begin
  FData.FreeUndoList(AList);
end;

procedure TCsheet.JMerge;
begin
  FData.RecordMerge;
end;

procedure TCsheet.JCell(AKey: Int64);
begin
  FData.RecordCell(AKey);
end;

function TCsheet.IntRead(AKind, AKey: Integer; out AValue: Integer): Boolean;
begin
  Result := FData.IntRead(AKind, AKey, AValue);
end;

procedure TCsheet.IntWrite(AKind, AKey: Integer; AHas: Boolean; AValue: Integer);
begin
  FData.IntWrite(AKind, AKey, AHas, AValue);
end;

procedure TCsheet.JInt(AKind, AKey: Integer);
begin
  FData.RecordInt(AKind, AKey);
end;

{ 1 つの操作の始まり・終わり。入れ子にできる（いちばん外が、1 つの記録になる）。
  データの変化の知らせも、いちばん外の終わりで 1 回にまとめる（段階 D5） }
procedure TCsheet.JBegin;
begin
  FData.BeginOp;
end;

procedure TCsheet.JEnd;
begin
  FData.EndOp;            // 記録を積んだら、FData.OnRecorded（DataRecorded → JFinish）
end;

{ 記録を積んだあと：変更の印・イベント・部品への通知 }
procedure TCsheet.JFinish;
begin
  SetModified(FData.CurVer <> FData.SavedVer);
  if Assigned(FOnChanged) then FOnChanged(Self);
  Notify(nkChanged);
end;

procedure TCsheet.TrimUndo;
begin
  FData.TrimUndo;
end;

procedure TCsheet.SetUndoLimit(AValue: Integer);
begin
  FData.SetUndoLimit(AValue);
end;

function TCsheet.GetUndoLimit: Integer;
begin
  Result := FData.UndoLimit;
end;

function TCsheet.CanUndo: Boolean;
begin
  Result := FData.CanUndo;
end;

function TCsheet.CanRedo: Boolean;
begin
  Result := FData.CanRedo;
end;

procedure TCsheet.BeginGroup;
begin
  JBegin;
end;

procedure TCsheet.EndGroup;
begin
  JEnd;
end;

procedure TCsheet.ClearUndo;
begin
  FData.ClearUndo(FModified);
end;

procedure TCsheet.BeginImport;
begin
  ClearUndo;
  FData.BeginImport;
end;

procedure TCsheet.EndImport;
begin
  FData.EndImport;
end;

procedure TCsheet.SetModifiedProp(AValue: Boolean);
begin
  if AValue then
  begin
    if FData.CurVer = FData.SavedVer then FData.SavedVer := -2;
    SetModified(True);
  end
  else
  begin
    FData.SavedVer := FData.CurVer;
    SetModified(False);
  end;
end;

{ 記録を、前の状態（AUndo）か、後の状態に当てる。データの書き戻しはデータ層、数式・画面はここ }
procedure TCsheet.JApply(ARec: TCsUndoRec; AUndo: Boolean);
var
  I, R, Rw: Integer;
  Rows: TCsIntMap;
  Box: TCsRange;
  FrozenChanged, Any, HidTouched: Boolean;
begin
  HidTouched := False;
  if FMode <> smReady then CancelEdit;
  FData.BeginUpdate;
  Rows := TCsIntMap.Create;
  try
    Any := False;
    FData.ApplyRec(ARec, AUndo);           // データ・数式（段階 D7）。ここからは、画面
    for I := 0 to ARec.NC - 1 do
    begin
      R := Integer(ARec.Cells[I].Key mod CsMaxCols);
      Rw := Integer(ARec.Cells[I].Key div CsMaxCols);
      if not Any then
      begin
        Box := CsRange(R, Rw, R, Rw);
        Any := True;
      end
      else
      begin
        Box.Col1 := Min(Box.Col1, R); Box.Col2 := Max(Box.Col2, R);
        Box.Row1 := Min(Box.Row1, Rw); Box.Row2 := Max(Box.Row2, Rw);
      end;
      if StyleNeedsFit(ARec.Cells[I].B.Style) or StyleNeedsFit(ARec.Cells[I].A.Style) or FData.AutoH.ContainsKey(Rw) then
        Rows.AddOrSetValue(Rw, 1);
    end;
    FrozenChanged := False;
    for I := 0 to ARec.NI - 1 do
    begin
      case ARec.Ints[I].Kind of
        2, 4:
          if FData.HidCols.ContainsKey(ARec.Ints[I].Key) then inherited ColWidths[ARec.Ints[I].Key + 1] := 0
          else inherited ColWidths[ARec.Ints[I].Key + 1] := Px(GetColW(ARec.Ints[I].Key));
        3, 5:
          begin
            FData.AutoH.Remove(ARec.Ints[I].Key);
            if FData.HidRows.ContainsKey(ARec.Ints[I].Key) then inherited RowHeights[ARec.Ints[I].Key + 1] := 0
            else inherited RowHeights[ARec.Ints[I].Key + 1] := Px(GetRowH(ARec.Ints[I].Key));
            Rows.AddOrSetValue(ARec.Ints[I].Key, 1);
          end;
        7, 8: FrozenChanged := True;
      end;
      if ARec.Ints[I].Kind in [2, 4] then
        for Rw in FData.FitRows.Keys.ToArray do Rows.AddOrSetValue(Rw, 1);     // 列幅が変わると、折り返しの高さが変わる
    end;
    if FrozenChanged then FixFrozen;
    if ARec.HasMerge then
    begin
      if not Any and (FData.MergeCount > 0) then
      begin
        Box := FData.Merges[0];
        Any := True;
      end;
    end;
    { 内容に合わせた行高は、記録せず、戻したあとに決め直す }
    for Rw in Rows.Keys.ToArray do
    begin
      FData.AutoH.Remove(Rw);
      if not FData.RowH.ContainsKey(Rw) and not FData.HidRows.ContainsKey(Rw) then inherited RowHeights[Rw + 1] := Px(FData.DefH);
      FitRow(Rw);
    end;
    FData.Changed(dcStructure, CsAllRange);
  finally
    Rows.Free;
    FData.EndUpdate;
  end;
  if Any then
  begin
    Select_(Box.Col1, Box.Row1, Box.Col2, Box.Row2, False, False);
    EnsureVisible(Box.Col1, Box.Row1);
    if Assigned(FOnRangeChange) then FOnRangeChange(Self, Box);
  end;
  InputPlace;
end;

procedure TCsheet.Undo;
var
  R: TCsUndoRec;
begin
  if FObjEd <> nil then EndObjEdit(True);
  if FMode <> smReady then CancelEdit;
  R := FData.PopUndo;
  if R = nil then Exit;
  FData.ChgOn := False;
  JApply(R, True);
  FData.NoteRecChange(R);
  FData.PushRedo(R);
  SetModified(FData.CurVer <> FData.SavedVer);
  if Assigned(FOnChanged) then FOnChanged(Self);
  Notify(nkChanged);
  FData.FireChange;
end;

procedure TCsheet.Redo;
var
  R: TCsUndoRec;
begin
  if FMode <> smReady then CancelEdit;
  R := FData.PopRedo;
  if R = nil then Exit;
  FData.ChgOn := False;
  JApply(R, False);
  FData.NoteRecChange(R);
  FData.PushUndo(R);
  SetModified(FData.CurVer <> FData.SavedVer);
  if Assigned(FOnChanged) then FOnChanged(Self);
  Notify(nkChanged);
  FData.FireChange;
end;

{ 全セルの内容と書式、列幅・行高・非表示・固定を、文字列にする }
function TCsheet.StateText: string;
var
  L: TStringList;
  K: Int64;
  C: TCsCell;
  I: Integer;

  procedure Maps(const ATag: string; AMap: TCsIntMap);
  var
    X: Integer;
    M: TStringList;
  begin
    M := TStringList.Create;
    try
      for X in AMap.Keys do M.Add(Format('%s%.8d=%d', [ATag, X, AMap[X]]));
      M.Sort;
      L.AddStrings(M);
    finally
      M.Free;
    end;
  end;

begin
  L := TStringList.Create;
  try
    for K in FData.Cells.Keys do
    begin
      C := FData.Cells[K];
      L.Add(Format('c%.12d|%s|%d|%.17g|%s|%d|%s', [K, C.Raw, Ord(C.Kind), C.Num, CsStyleKey(FData.Styles[C.Style]), Ord(C.CKind), C.CText]));
    end;
    L.Sort;
    L.Add('sheet=' + CsStyleKey(FData.Styles[FData.SheetStyle]));
    Maps('colw', FData.ColW);
    Maps('rowh', FData.RowH);
    Maps('hidc', FData.HidCols);
    Maps('hidr', FData.HidRows);
    L.Add(Format('frozen=%d,%d', [FData.FrozenRows, FData.FrozenCols]));
    for I := 0 to FData.MergeCount - 1 do
      L.Add(Format('merge%.8d,%.8d,%.8d,%.8d', [FData.Merges[I].Row1, FData.Merges[I].Col1, FData.Merges[I].Row2, FData.Merges[I].Col2]));
    { 行・列の書式は、番号でなく内容で }
    for I in FData.RowStyle.Keys do L.Add(Format('rows%.8d=%s', [I, CsStyleKey(FData.Styles[FData.RowStyle[I]])]));
    for I in FData.ColStyle.Keys do L.Add(Format('colS%.8d=%s', [I, CsStyleKey(FData.Styles[FData.ColStyle[I]])]));
    Result := L.Text;
  finally
    L.Free;
  end;
end;

{ =====================  クリップボード（設計書 8章）  ===================== }

function CsTsvField(const S: string): string;
begin
  if (Pos(#9, S) > 0) or (Pos(#10, S) > 0) or (Pos(#13, S) > 0) or (Pos('"', S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

{ TSV（タブと改行で区切る。" でかこんだ中の改行・タブ・"" に対応）を、行と列に分ける。終わりの改行で、空の行は作らない }
function CsParseTsv(const S: string): specialize TArray<TStringDynArray>;
var
  Rows: array of TStringDynArray;
  Row: TStringDynArray;
  F: string;
  I, N: Integer;
  Q: Boolean;
  AtLineStart: Boolean;

  procedure EndField;
  begin
    SetLength(Row, Length(Row) + 1);
    Row[High(Row)] := F;
    F := '';
  end;

  procedure EndRow;
  begin
    EndField;
    SetLength(Rows, Length(Rows) + 1);
    Rows[High(Rows)] := Row;
    Row := nil;
  end;

begin
  Rows := nil;
  Row := nil;
  F := '';
  Q := False;
  AtLineStart := True;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    if Q then
    begin
      if S[I] = '"' then
      begin
        if (I < N) and (S[I + 1] = '"') then begin F := F + '"'; Inc(I); end
        else Q := False;
      end
      else
        F := F + S[I];
    end
    else
      case S[I] of
        '"': if F = '' then Q := True else F := F + '"';
        #9: begin EndField; AtLineStart := False; end;
        #13: ;
        #10: begin EndRow; AtLineStart := True; end;
      else
        F := F + S[I];
      end;
    if (S[I] <> #10) and (S[I] <> #13) then AtLineStart := False;
    Inc(I);
  end;
  if not AtLineStart or (Row <> nil) or (F <> '') then EndRow;
  Result := Rows;
end;

function TCsheet.ClipboardIsSheet: Boolean;
begin
  Result := Clipboard.HasFormat(CsClipFormat);
end;

procedure TCsheet.Copy;
var
  R: TCsRange;
begin
  if (FMode = smReady) and (GetSelObj >= 0) then begin CopyObj(False); Exit; end;
  if (FMode = smReady) and (GetSelImage >= 0) then begin CopyImage(False); Exit; end;
  CopyCore(0, R);
end;

procedure TCsheet.CopyCore(ACutId: Integer; out ARange: TCsRange);
var
  R, U: TCsRange;
  C, Rw, I, Ac_, Ar_: Integer;
  X: TCsCell;
  Tsv, Js: string;
  J, Arr, One: TJSONArray;
  O: TJSONObject;
  MS: TMemoryStream;
  Has: Boolean;
begin
  ARange := CsRange(0, 0, -1, -1);
  if FMode <> smReady then Exit;
  R := GetSel;
  U := UsedRange;
  R.Col2 := Min(R.Col2, U.Col2);
  R.Row2 := Min(R.Row2, U.Row2);
  if (R.Col2 < R.Col1) or (R.Row2 < R.Row1) then
  begin
    Clipboard.AsText := '';
    Exit;
  end;
  ARange := R;
  Tsv := '';
  Arr := TJSONArray.Create;
  O := TJSONObject.Create;
  try
    O.Add('w', R.Col2 - R.Col1 + 1);
    O.Add('h', R.Row2 - R.Row1 + 1);
    O.Add('sc', R.Col1);
    O.Add('sr', R.Row1);
    O.Add('cut', ACutId);
    for Rw := R.Row1 to R.Row2 do
    begin
      for C := R.Col1 to R.Col2 do
      begin
        if C > R.Col1 then Tsv := Tsv + #9;
        Has := FData.Cells.TryGetValue(Key(C, Rw), X);
        if Has then
        begin
          Tsv := Tsv + CsTsvField(CellTextOf(C, Rw));
          One := TJSONArray.Create;
          One.Add(C - R.Col1);
          One.Add(Rw - R.Row1);
          One.Add(X.Raw);
          One.Add(Ord(X.Kind));
          One.Add(CsNumToStr(X.Num));
          One.Add(CsStyleToJson(FData.Styles[X.Style]));
          One.Add(Ord(X.CKind));
          One.Add(X.CText);
          { 子は、アンカーも、コピーの範囲にあるときだけ、印を付ける（アンカーと一緒なら、貼り付け先で、アンカーが広げる） }
          if X.SpillOf and SpillAnchor(C, Rw, Ac_, Ar_) and (Ac_ >= R.Col1) and (Ac_ <= R.Col2) and (Ar_ >= R.Row1) and
             (Ar_ <= R.Row2) then
            One.Add(1)
          else
            One.Add(0);
          One.Add(X.Note);                                            // 段階 F3：コメント
          One.Add(X.Link);                                            // 段階 F4：ハイパーリンク
          One.Add(X.Rich);                                            // 段階 F9：リッチテキスト
          Arr.Add(TJSONData(One));
        end;
      end;
      Tsv := Tsv + #13#10;
    end;
    O.Add('cells', Arr);
    Arr := nil;
    { 範囲に全部入っている結合 }
    Arr := TJSONArray.Create;
    for I := 0 to FData.MergeCount - 1 do
      with FData.Merges[I] do
        if (Col1 >= R.Col1) and (Col2 <= R.Col2) and (Row1 >= R.Row1) and (Row2 <= R.Row2) then
        begin
          One := TJSONArray.Create;
          One.Add(Col1 - R.Col1);
          One.Add(Row1 - R.Row1);
          One.Add(Col2 - Col1 + 1);
          One.Add(Row2 - Row1 + 1);
          Arr.Add(TJSONData(One));
        end;
    O.Add('merges', Arr);
    Arr := nil;
    Js := O.AsJSON;
  finally
    O.Free;
    Arr.Free;
  end;
  MS := TMemoryStream.Create;
  try
    if Js <> '' then MS.WriteBuffer(Js[1], Length(Js));
    Clipboard.Open;
    try
      Clipboard.AsText := Tsv;
      Clipboard.AddFormat(CsClipFormat, MS);
    finally
      Clipboard.Close;
    end;
  finally
    MS.Free;
  end;
end;

procedure TCsheet.Cut;
var
  R: TCsRange;
begin
  if FMode <> smReady then Exit;
  if GetSelObj >= 0 then begin CopyObj(True); Exit; end;
  if GetSelImage >= 0 then begin CopyImage(True); Exit; end;
  Inc(CsCutSeq);
  CopyCore(CsCutSeq, R);
  CsCutInfo.Valid := (R.Col2 >= R.Col1) and (R.Row2 >= R.Row1) and FData.FormulasEnabled;
  CsCutInfo.Sheet := Self;
  CsCutInfo.Id := CsCutSeq;
  CsCutInfo.Rect := R;
  if not FReadOnly then
  begin
    JBegin;
    try
      DeleteSelection;
      if (R.Col2 >= R.Col1) and (R.Row2 >= R.Row1) then
      begin
        FData.ClearComments(R);              // コメントも動く（段階 F3）
        FData.ClearHyperlinks(R);            // リンクも動く（段階 F4）
      end;
    finally
      JEnd;
    end;
  end;
end;

procedure TCsheet.Paste(AMode: TCsPasteMode);
var
  Allow, Custom: Boolean;
  MS: TMemoryStream;
  S: string;
  JsData: TJSONData;
  Tsv: specialize TArray<TStringDynArray>;
  SW, SH, I, J, TC, TR, C1, R1, C2, R2, Pasted, Skipped, Fill: Integer;
  SRaw: array of string;
  SCell: array of TCsCell;
  SSty: array of TCsStyle;
  SHas: array of Boolean;
  SMerge: array of TCsRange;           // 貼る元の結合（元の範囲の左上を 0,0 とした位置）
  SrcC, SrcR, CutId, DC_, DR_: Integer;
  MoveMode: Boolean;
  MvEdit: TCsfEdit;
  Sel, Pr: TCsRange;
  Cl: TCsCell;
  NewC, Ex: TCsCell;
  Arr: TJSONArray;
  One: TJSONArray;
  Cat: TCsNumCategory;
  Fmt: string;
begin
  if FReadOnly or (FMode <> smReady) then Exit;
  Allow := True;
  if Assigned(FOnBeforePaste) then FOnBeforePaste(Self, Allow);
  if not Allow then Exit;
  if ClipboardHasObj and not ClipboardIsSheet then
  begin
    PasteObj;
    Exit;
  end;
  if ClipboardHasImage then
  begin
    PasteImage;
    Exit;
  end;
  Custom := False;
  SW := 0;
  SH := 0;
  SrcC := -1;
  SrcR := -1;
  CutId := 0;
  JsData := nil;
  MS := TMemoryStream.Create;
  try
    if Clipboard.HasFormat(CsClipFormat) and Clipboard.GetFormat(CsClipFormat, MS) and (MS.Size > 0) then
    begin
      SetLength(S, MS.Size);
      MS.Position := 0;
      MS.ReadBuffer(S[1], MS.Size);
      try
        JsData := GetJSON(S);
      except
        JsData := nil;
      end;
    end;
  finally
    MS.Free;
  end;
  try
    if (JsData <> nil) and (JsData is TJSONObject) then
    begin
      Custom := True;
      SW := TJSONObject(JsData).Get('w', 0);
      SH := TJSONObject(JsData).Get('h', 0);
      SrcC := TJSONObject(JsData).Get('sc', -1);
      SrcR := TJSONObject(JsData).Get('sr', -1);
      CutId := TJSONObject(JsData).Get('cut', 0);
      SetLength(SCell, SW * SH);
      SetLength(SSty, SW * SH);
      SetLength(SHas, SW * SH);
      Arr := TJSONObject(JsData).Get('cells', TJSONArray(nil));
      if Arr <> nil then
        for I := 0 to Arr.Count - 1 do
        begin
          One := TJSONArray(Arr[I]);
          J := One.Integers[1] * SW + One.Integers[0];
          if (J < 0) or (J >= Length(SCell)) then Continue;
          SCell[J].Raw := One.Strings[2];
          SCell[J].Kind := TCsKind(EnsureRange(One.Integers[3], 0, Ord(High(TCsKind))));
          if not CsStrToNum(One.Strings[4], SCell[J].Num) then SCell[J].Num := 0;
          SSty[J] := CsJsonToStyle(TJSONObject(One[5]));
          if One.Count >= 8 then
          begin
            SCell[J].CKind := TCsKind(EnsureRange(One.Integers[6], 0, Ord(High(TCsKind))));
            SCell[J].CText := One.Strings[7];
          end;
          if One.Count >= 9 then SCell[J].SpillOf := One.Integers[8] <> 0;
          if One.Count >= 10 then SCell[J].Note := One.Strings[9];     // 段階 F3：コメント
          if One.Count >= 11 then SCell[J].Link := One.Strings[10];    // 段階 F4：ハイパーリンク
          if One.Count >= 12 then SCell[J].Rich := One.Strings[11];    // 段階 F9：リッチテキスト
          SHas[J] := True;
        end;
      Arr := TJSONObject(JsData).Get('merges', TJSONArray(nil));
      if Arr <> nil then
      begin
        SetLength(SMerge, Arr.Count);
        for I := 0 to Arr.Count - 1 do
        begin
          One := TJSONArray(Arr[I]);
          SMerge[I] := CsRange(One.Integers[0], One.Integers[1], One.Integers[0] + One.Integers[2] - 1, One.Integers[1] + One.Integers[3] - 1);
        end;
      end;
    end
    else
    begin
      S := '';
      try S := Clipboard.AsText; except end;
      if S = '' then Exit;
      Tsv := CsParseTsv(S);
      SH := Length(Tsv);
      for I := 0 to SH - 1 do SW := Max(SW, Length(Tsv[I]));
      SetLength(SRaw, SW * SH);
      for I := 0 to SH - 1 do
        for J := 0 to High(Tsv[I]) do SRaw[I * SW + J] := Tsv[I][J];
    end;
  finally
    JsData.Free;
  end;
  if (SW = 0) or (SH = 0) then Exit;
  { 貼る範囲：1 つを範囲へ／アクティブなセルを左上に }
  Sel := GetSel;
  if (SW = 1) and (SH = 1) and ((Sel.Col2 > Sel.Col1) or (Sel.Row2 > Sel.Row1)) then
    Pr := Sel
  else
    Pr := CsRange(FActCol, FActRow, FActCol + SW - 1, FActRow + SH - 1);
  C1 := Pr.Col1; R1 := Pr.Row1; C2 := Min(Pr.Col2, SheetColCount - 1); R2 := Min(Pr.Row2, SheetRowCount - 1);
  Pasted := 0;
  Skipped := 0;
  { 切り取りの貼り付け（同じシート・1 回）：式は動かし、動いたセルを指す参照を、移動先に直す }
  MoveMode := Custom and (CutId > 0) and CsCutInfo.Valid and (CsCutInfo.Id = CutId) and (CsCutInfo.Sheet = Self) and
    (AMode = pmAll) and (Pr.Col2 - Pr.Col1 + 1 = SW) and (Pr.Row2 - Pr.Row1 + 1 = SH) and (SrcC >= 0) and (SrcR >= 0);
  JBegin;
  try
    { 貼る範囲に触れる結合は、解く }
    if (FData.MergeCount > 0) and (AMode <> pmValues) then UnmergeCells(CsRange(C1, R1, C2, R2));
    for TR := Pr.Row1 to Pr.Row2 do
      for TC := Pr.Col1 to Pr.Col2 do
      begin
        if (TC > C2) or (TR > R2) then begin Inc(Skipped); Continue; end;
        I := ((TR - R1) mod SH) * SW + ((TC - C1) mod SW);
        Inc(Pasted);
        if Custom then
        begin
          if SHas[I] then begin NewC := SCell[I]; NewC.Style := StyleIdOf(SSty[I]); end
          else begin NewC := Default(TCsCell); NewC.Style := 0; end;
          { 子は、値だけの貼り付けでは、値。そうでなければ、空（貼り付け先で、アンカーが、広げる） }
          if NewC.SpillOf and (AMode <> pmValues) then
          begin
            NewC.Kind := ckEmpty;
            NewC.Raw := '';
            NewC.Num := 0;
          end;
          if not FData.Cells.TryGetValue(Key(TC, TR), Ex) then
          begin
            Ex := Default(TCsCell);
            Ex.Style := BaseStyleId(TC, TR);
          end;
          if Custom and (AMode = pmAll) and (CutId = 0) and (SrcC >= 0) and (SrcR >= 0) and (NewC.Kind = ckFormula) then
            NewC := TransCell(NewC, TC - (SrcC + ((TC - C1) mod SW)), TR - (SrcR + ((TR - R1) mod SH)));
          case AMode of
            pmValues:
              begin
                if FData.FormulasEnabled and (NewC.Kind = ckFormula) and (NewC.CKind <> ckEmpty) then NewC := CsFormulaValueCell(NewC);
                NewC.Style := Ex.Style;
                NewC.Note := Ex.Note;                  // 値だけ：先のコメント・リンクは残る
                NewC.Link := Ex.Link;
                NewC.Rich := '';                       // 段階 F9：値だけは、文字の一部の書式も付けない
                PutCell(TC, TR, NewC);
              end;
            pmFormats: begin Ex.Style := NewC.Style; PutCell(TC, TR, Ex); end;
          else
            PutCell(TC, TR, NewC);
          end;
        end
        else if AMode <> pmFormats then
          WriteCell(TC, TR, SRaw[I]);
      end;
    { 元の結合を作り直す（繰り返して貼るときは、繰り返しごとに） }
    if Custom and (AMode <> pmValues) and (Length(SMerge) > 0) then
    begin
      TR := R1;
      while TR <= R2 do
      begin
        TC := C1;
        while TC <= C2 do
        begin
          for I := 0 to High(SMerge) do
            if (TC + SMerge[I].Col2 <= C2) and (TR + SMerge[I].Row2 <= R2) then
              MergeCells(CsRange(TC + SMerge[I].Col1, TR + SMerge[I].Row1, TC + SMerge[I].Col2, TR + SMerge[I].Row2));
          Inc(TC, SW);
        end;
        Inc(TR, SH);
      end;
    end;
    if MoveMode then
    begin
      MvEdit := Default(TCsfEdit);
      MvEdit.Kind := ekMove;
      MvEdit.Sheet := FData.Name;
      MvEdit.Col1 := CsCutInfo.Rect.Col1; MvEdit.Row1 := CsCutInfo.Rect.Row1;
      MvEdit.Col2 := CsCutInfo.Rect.Col2; MvEdit.Row2 := CsCutInfo.Rect.Row2;
      MvEdit.DCol := C1 - SrcC;
      MvEdit.DRow := R1 - SrcR;
      CsCutInfo.Valid := False;
      AdjustFormulas(MvEdit);
    end;
    FitRowsOf(CsRange(C1, R1, C2, R2));
  finally
    JEnd;
  end;
  if Pasted > 0 then
  begin
    SetModified(True);
    Select_(C1, R1, C2, R2, False, False);
    EnsureVisible(C1, R1);
    if Assigned(FOnRangeChange) then FOnRangeChange(Self, CsRange(C1, R1, C2, R2));
  end;
  FData.Changed(dcCells, CsAllRange);
  if Assigned(FOnPasted) then FOnPasted(Self, Pasted, Skipped);
end;
