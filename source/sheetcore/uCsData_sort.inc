{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData.pas の一部（実装部を分けたもの。uCsData.pas の終わりで $I で取り込む。単独ではコンパイルしない）。
  並べ替え（TCsheet 設計書 9.5。段階 F9 で、複数のキー・大文字と小文字の区別・列の並べ替え（左から右）を足した）。 }

type
  TCsSortVal = record
    Cls: Integer;           // 0 数・1 文字・2 真偽・3 エラー・4 空
    Num: Double;
    Txt: string;            // 小文字にした文字（比べる）
    Org: string;            // 元の文字（大文字と小文字を区別するとき）
  end;

function CsSortOptions(const AKeys: array of TCsSortSpec; AHasHeader: Boolean; AMatchCase: Boolean; AByCols: Boolean): TCsSortOptions;
var
  I: Integer;
begin
  Result := Default(TCsSortOptions);
  SetLength(Result.Keys, Length(AKeys));
  for I := 0 to High(AKeys) do Result.Keys[I] := AKeys[I];
  Result.HasHeader := AHasHeader;
  Result.MatchCase := AMatchCase;
  Result.ByCols := AByCols;
end;

function CsSortSpec(AIndex: Integer; AAscending: Boolean): TCsSortSpec;
begin
  Result.Index := AIndex;
  Result.Ascending := AAscending;
end;

{ 範囲の行を、AKeyCol の値で並べ替える（1 つのキー） }
function TCsSheetData.SortRange(const ARange: TCsRange; AKeyCol: Integer; AAscending, AHasHeader: Boolean): Boolean;
begin
  Result := SortRangeEx(ARange, CsSortOptions([CsSortSpec(AKeyCol, AAscending)], AHasHeader, False, False));
end;

{ 範囲の行（ByCols なら列）を、キーの順に並べ替える。キーは、行の並べ替えなら列の番号、列の並べ替えなら行の番号（シートの番号）。
  安定。空は、どのキーでも、いつも最後。種類の順は 数 → 文字 → 真偽 → エラー（降順は逆）。並びが変わったら True }
function TCsSheetData.SortRangeEx(const ARange: TCsRange; const AOptions: TCsSortOptions): Boolean;
var
  NK, P1, N, I, J, K, W, Lo, Mid, Hi, A, B, O, Wd, T, C, R: Integer;
  Vals: array of TCsSortVal;      // [I * NK + K]
  Idx, Tmp: array of Integer;
  Src: array of TCsCell;
  Has: array of Boolean;
  X: TCsCell;
  XP: PCsCell;
  Kd: TCsKind;
  ByCols: Boolean;

  function Cmp(AI, BI: Integer): Integer;      // 並べた順で、AI が先なら負
  var
    KA, KB: ^TCsSortVal;
    Q, Cm: Integer;
  begin
    for Q := 0 to NK - 1 do
    begin
      KA := @Vals[AI * NK + Q];
      KB := @Vals[BI * NK + Q];
      if (KA^.Cls = 4) and (KB^.Cls = 4) then Continue;
      if KA^.Cls = 4 then Exit(1);              // 空は、いつも最後
      if KB^.Cls = 4 then Exit(-1);
      if KA^.Cls <> KB^.Cls then Cm := KA^.Cls - KB^.Cls
      else
        case KA^.Cls of
          0, 2: if KA^.Num = KB^.Num then Cm := 0 else if KA^.Num < KB^.Num then Cm := -1 else Cm := 1;
        else
          begin
            Cm := CompareStr(KA^.Txt, KB^.Txt);
            { 区別するときは、同じ文字の小文字を先に（Excel と同じ） }
            if (Cm = 0) and AOptions.MatchCase then Cm := -CompareStr(KA^.Org, KB^.Org);
          end;
        end;
      if Cm <> 0 then
      begin
        if not AOptions.Keys[Q].Ascending then Cm := -Cm;
        Exit(Cm);
      end;
    end;
    Result := 0;
  end;

  { 並べる線（行・列）の I 番目の、キー K のセル（写さない。なければ nil） }
  function KeyCell(ALine, AKey: Integer): PCsCell;
  begin
    if ByCols then Result := Cells.Find(CellKey(P1 + ALine, AOptions.Keys[AKey].Index))
    else Result := Cells.Find(CellKey(AOptions.Keys[AKey].Index, P1 + ALine));
  end;

begin
  Result := False;
  CheckRange(ARange);
  ByCols := AOptions.ByCols;
  NK := Length(AOptions.Keys);
  if NK = 0 then raise ECsRef.Create(rsNoSortKey);
  for K := 0 to NK - 1 do
    if ByCols then
    begin
      if (AOptions.Keys[K].Index < ARange.Row1) or (AOptions.Keys[K].Index > ARange.Row2) then
        raise ECsRef.Create(rsTheKeyRowIsOutsideThe);
    end
    else if (AOptions.Keys[K].Index < ARange.Col1) or (AOptions.Keys[K].Index > ARange.Col2) then
      raise ECsRef.Create(rsTheKeyColumnIsOutsideThe);
  for I := 0 to MergeCount - 1 do
    if (Merges[I].Col1 <= ARange.Col2) and (Merges[I].Col2 >= ARange.Col1) and
       (Merges[I].Row1 <= ARange.Row2) and (Merges[I].Row2 >= ARange.Row1) then
      raise ECsSort.Create(rsARangeContainingMergedCellsCannot);
  { P1：並べる初めの線。Wd：線の長さ（行の並べ替えなら列の数） }
  if ByCols then
  begin
    P1 := ARange.Col1;
    if AOptions.HasHeader then Inc(P1);
    N := ARange.Col2 - P1 + 1;
    Wd := ARange.Row2 - ARange.Row1 + 1;
  end
  else
  begin
    P1 := ARange.Row1;
    if AOptions.HasHeader then Inc(P1);
    N := ARange.Row2 - P1 + 1;
    Wd := ARange.Col2 - ARange.Col1 + 1;
  end;
  if N < 2 then Exit;
  SetLength(Vals, N * NK);
  for I := 0 to N - 1 do
    for K := 0 to NK - 1 do
      with Vals[I * NK + K] do
      begin
        Cls := 4;
        Num := 0;
        XP := KeyCell(I, K);
        if (XP <> nil) and not XP^.SpillOf then
        begin
          Kd := XP^.Kind;
          if (Kd = ckFormula) and (XP^.CKind <> ckEmpty) then Kd := XP^.CKind;      // 表示のもとになる種類
          case Kd of
            ckNumber: begin Cls := 0; Num := XP^.Num; end;
            ckBool: begin Cls := 2; Num := XP^.Num; end;
            ckError: begin Cls := 3; Txt := XP^.Raw; end;
            ckText, ckFormula:
              begin
                Cls := 1;
                if (XP^.Kind = ckFormula) and (XP^.CKind = ckText) then Org := XP^.CText
                else Org := CsCellText(XP^, Styles[XP^.Style]);
                Txt := UTF8LowerCase(Org);
              end;
          end;
        end;
      end;
  { 安定な並べ替え（下からの併合） }
  SetLength(Idx, N);
  SetLength(Tmp, N);
  for I := 0 to N - 1 do Idx[I] := I;
  W := 1;
  while W < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Min(Lo + W, N);
      Hi := Min(Lo + 2 * W, N);
      A := Lo; B := Mid; O := Lo;
      while (A < Mid) and (B < Hi) do
      begin
        if Cmp(Idx[B], Idx[A]) < 0 then begin Tmp[O] := Idx[B]; Inc(B); end
        else begin Tmp[O] := Idx[A]; Inc(A); end;
        Inc(O);
      end;
      while A < Mid do begin Tmp[O] := Idx[A]; Inc(A); Inc(O); end;
      while B < Hi do begin Tmp[O] := Idx[B]; Inc(B); Inc(O); end;
      Lo := Hi;
    end;
    for I := 0 to N - 1 do Idx[I] := Tmp[I];
    W := W * 2;
  end;
  { 並びが変わらなければ、何もしない }
  T := 0;
  for I := 0 to N - 1 do
    if Idx[I] <> I then begin T := 1; Break; end;
  if T = 0 then Exit;
  { 範囲のセルを、値と書式ごと、並べ直す（式は、動いた分だけ参照をずらす） }
  SetLength(Src, N * Wd);
  SetLength(Has, N * Wd);
  for I := 0 to N - 1 do
    for J := 0 to Wd - 1 do
    begin
      if ByCols then begin C := P1 + I; R := ARange.Row1 + J; end
      else begin C := ARange.Col1 + J; R := P1 + I; end;
      Has[I * Wd + J] := Cells.TryGetValue(CellKey(C, R), Src[I * Wd + J]) and not Src[I * Wd + J].SpillOf;   // 子は、空として並べる
      if not Has[I * Wd + J] then Src[I * Wd + J] := Default(TCsCell);
    end;
  BeginOp;
  try
    for I := 0 to N - 1 do
      for J := 0 to Wd - 1 do
      begin
        if ByCols then begin C := P1 + I; R := ARange.Row1 + J; end
        else begin C := ARange.Col1 + J; R := P1 + I; end;
        RecordCell(CellKey(C, R));
        if Has[Idx[I] * Wd + J] then
        begin
          if ByCols then PutCell(C, R, TransCellAt(P1 + Idx[I], R, Src[Idx[I] * Wd + J], I - Idx[I], 0))
          else PutCell(C, R, TransCellAt(C, P1 + Idx[I], Src[Idx[I] * Wd + J], 0, I - Idx[I]));
        end
        else
        begin
          X := Default(TCsCell);
          X.Style := BaseStyleId(C, R);
          PutCell(C, R, X);
        end;
      end;
  finally
    EndOp;
  end;
  Changed(dcCells, CsAllRange);
  Result := True;
end;
