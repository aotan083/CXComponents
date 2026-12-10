{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ ---------- 条件付き書式（段階 F5。TCsheet_TestSpec.md 31 章） ---------- }

function CsCondRule(AKind: TCsCondKind; const ARange: TCsRange): TCsCondRule;
begin
  Result := Default(TCsCondRule);
  Result.Kind := AKind;
  Result.Range := ARange;
  Result.Rank := 10;
  if AKind = cfText then Result.Op := coContains;
  if AKind = cfColorScale then
  begin
    Result.ScaleN := 2;
    Result.Scale[0].Kind := skMin;
    Result.Scale[0].Color := TCsColor($FFFCFC);
    Result.Scale[1].Kind := skMax;
    Result.Scale[1].Color := TCsColor($7BBE63);
  end;
  { データバー：最小から最大まで。棒は青（Excel 2007 と同じ長さ 10〜90 ％） }
  if AKind = cfDataBar then
  begin
    Result.ScaleN := 2;
    Result.Scale[0].Kind := skMin;
    Result.Scale[1].Kind := skMax;
    Result.BarColor := TCsColor($C68E63);
    Result.BarMinLen := 10;
    Result.BarMaxLen := 90;
  end;
  { アイコンセット：信号 3 つ。境は 0・33・67 ％ }
  if AKind = cfIconSet then CsSetIcons(Result, is3TrafficLights1);
end;

{ アイコンセットの種類を決め、境を等分の ％ にする }
procedure CsSetIcons(var R: TCsCondRule; ASet: TCsIconSet);
var
  I, N: Integer;
begin
  R.Icons := ASet;
  N := CsIconCounts[ASet];
  R.ScaleN := N;
  for I := 0 to N - 1 do
  begin
    R.Scale[I].Kind := skPercent;
    R.Scale[I].Value := Round(100 * I / N);
    R.Scale[I].Gt := False;
  end;
end;

function CsRangeText(const R: TCsRange): string;
begin
  Result := CsfColName(R.Col1) + IntToStr(R.Row1 + 1);
  if (R.Col2 <> R.Col1) or (R.Row2 <> R.Row1) then Result := Result + ':' + CsfColName(R.Col2) + IntToStr(R.Row2 + 1);
end;

function CsRangeFromText(const AText: string; out R: TCsRange): Boolean;
var
  P: Integer;
begin
  R := CsRange(0, 0, 0, 0);
  P := Pos(':', AText);
  if P = 0 then
  begin
    Result := CsA1(Trim(AText), R.Col1, R.Row1);
    R.Col2 := R.Col1;
    R.Row2 := R.Row1;
  end
  else
    Result := CsA1(Trim(System.Copy(AText, 1, P - 1)), R.Col1, R.Row1) and CsA1(Trim(System.Copy(AText, P + 1, MaxInt)), R.Col2, R.Row2);
  if not Result then Exit;
  if R.Col2 < R.Col1 then begin P := R.Col1; R.Col1 := R.Col2; R.Col2 := P; end;
  if R.Row2 < R.Row1 then begin P := R.Row1; R.Row1 := R.Row2; R.Row2 := P; end;
end;

function CsCondRuleText(const R: TCsCondRule): string;
var
  I: Integer;
  F: TCsStyleFields;
begin
  Result := CsRangeText(R.Range) + '|' + CsCondKindNames[R.Kind] + '|' + CsCondOpNames[R.Op] + '|' + R.F1 + '|' + R.F2 + '|' +
    R.Text + '|' + IntToStr(R.Rank) + '|' + IntToStr(Ord(R.Bottom)) + IntToStr(Ord(R.Percent)) + IntToStr(Ord(R.Below)) +
    IntToStr(Ord(R.EqualAvg)) + IntToStr(Ord(R.StopIfTrue));
  F := R.Format.Fields;
  if spFontColor in F then Result := Result + '|fc' + IntToHex(R.Format.Style.FontColor, 8);
  if spFill in F then Result := Result + '|fill' + IntToHex(R.Format.Style.FillColor, 8);
  if spBold in F then Result := Result + '|b' + IntToStr(Ord(R.Format.Style.Bold));
  if spItalic in F then Result := Result + '|i' + IntToStr(Ord(R.Format.Style.Italic));
  if spUnderline in F then Result := Result + '|u' + IntToStr(Ord(R.Format.Style.Underline));
  if spStrike in F then Result := Result + '|s' + IntToStr(Ord(R.Format.Style.Strike));
  if R.Kind = cfColorScale then
    for I := 0 to R.ScaleN - 1 do
      Result := Result + '|' + CsScaleKindNames[R.Scale[I].Kind] + FloatToStr(R.Scale[I].Value, CsFS) + '#' +
        IntToHex(R.Scale[I].Color, 6);
  if R.Kind in [cfDataBar, cfIconSet] then
  begin
    for I := 0 to Min(R.ScaleN, 5) - 1 do
    begin
      Result := Result + '|' + CsScaleKindNames[R.Scale[I].Kind] + FloatToStr(R.Scale[I].Value, CsFS);
      if R.Scale[I].Gt then Result := Result + '>';
    end;
    if R.Kind = cfDataBar then
      Result := Result + '|bar#' + IntToHex(R.BarColor, 6) + ' ' + IntToStr(R.BarMinLen) + '-' + IntToStr(R.BarMaxLen)
    else
      Result := Result + '|' + CsIconSetNames[R.Icons] + BoolToStr(R.Reverse, ' rev', '');
    if R.HideValue then Result := Result + '|hide';
  end;
end;

{ 比べる：数 < 文字 < 真偽（Excel と同じ）。文字は、大文字・小文字を区別しない }
function CondCmp(const A, B: TCsfValue): Integer;

  function Cls(const V: TCsfValue): Integer;
  begin
    case V.Kind of
      vkText: Result := 1;
      vkBool: Result := 2;
    else
      Result := 0;
    end;
  end;

begin
  Result := Cls(A) - Cls(B);
  if Result <> 0 then Exit;
  case A.Kind of
    vkText: Result := CompareStr(UTF8UpperCase(A.Text), UTF8UpperCase(B.Text));
    vkBool: Result := Ord(A.Bool) - Ord(B.Bool);
  else
    Result := CompareValue(A.Num, B.Num);
  end;
end;

{ 重複・一意の鍵（空は ''） }
function CondKey(const V: TCsfValue): string;
begin
  case V.Kind of
    vkNumber: Result := 'n' + FloatToStr(V.Num, CsFS);
    vkText: if V.Text = '' then Result := '' else Result := 't' + UTF8UpperCase(V.Text);
    vkBool: Result := 'b' + IntToStr(Ord(V.Bool));
    vkError: Result := 'e' + IntToStr(Ord(V.Err));
  else
    Result := '';
  end;
end;

{ 文字の規則で見る、値の文字 }
function CondText(const V: TCsfValue): string;
begin
  case V.Kind of
    vkNumber: Result := CsfNumToStr(V.Num);
    vkText: Result := V.Text;
    vkBool: if V.Bool then Result := 'TRUE' else Result := 'FALSE';
  else
    Result := '';
  end;
end;

{ 式を計算しないときの、式の値（数・"文字"・TRUE・FALSE だけ） }
function CondLiteral(const AText: string): TCsfValue;
var
  S: string;
  D: Double;
begin
  S := Trim(AText);
  Result := CsfErrorValue(ecValue);
  if S = '' then Exit;
  if (Length(S) >= 2) and (S[1] = '"') and (S[Length(S)] = '"') then
    Result := CsfTextValue(StringReplace(System.Copy(S, 2, Length(S) - 2), '""', '"', [rfReplaceAll]))
  else if TryStrToFloat(S, D, CsFS) then
    Result := CsfNumberValue(D)
  else if UpperCase(S) = 'TRUE' then
    Result := CsfBoolValue(True)
  else if UpperCase(S) = 'FALSE' then
    Result := CsfBoolValue(False);
end;

{ 下の境（AKey 以上の最初の位置） }
function CondLower(const AKeys: array of string; const AKey: string): Integer;
var
  Lo, Hi, M: Integer;
begin
  Lo := 0;
  Hi := Length(AKeys);
  while Lo < Hi do
  begin
    M := (Lo + Hi) div 2;
    if AKeys[M] < AKey then Lo := M + 1 else Hi := M;
  end;
  Result := Lo;
end;

function CondMix(A, B: TCsColor; T: Double): TCsColor;
var
  I, X, Y: Integer;
  R: Cardinal;
begin
  R := 0;
  for I := 0 to 2 do
  begin
    X := (Cardinal(A) shr (8 * I)) and $FF;
    Y := (Cardinal(B) shr (8 * I)) and $FF;
    R := R or (Cardinal(EnsureRange(Trunc(X + (Y - X) * T + 0.5), 0, 255)) shl (8 * I));
  end;
  Result := TCsColor(R);
end;

function CondInRange(const R: TCsRange; ACol, ARow: Integer): Boolean; inline;
begin
  Result := (ACol >= R.Col1) and (ACol <= R.Col2) and (ARow >= R.Row1) and (ARow <= R.Row2);
end;

function CondCross(const A, B: TCsRange): Boolean; inline;
begin
  Result := not ((A.Col2 < B.Col1) or (A.Col1 > B.Col2) or (A.Row2 < B.Row1) or (A.Row1 > B.Row2));
end;

procedure TCsSheetData.CondReset;
var
  I: Integer;
begin
  FCondCache := nil;
  SetLength(FCondCache, CondCount);
  for I := 0 to CondCount - 1 do FCondCache[I].Gen := -1;
end;

{ 規則の式をコンパイルし、範囲の統計を数える（シートが変わっていなければ、覚えたものを使う） }
procedure TCsSheetData.CondPrepare(AIdx: Integer);
var
  Rp: ^TCsCondRule;
  Cp: ^TCsCondCache;
  Eng: TObject;
  Rw, I, N, NK, Cnt: Integer;
  RowP: PCsCellRow;
  V: TCsfValue;
  K, Sum, H: Double;
  S: string;

  function Pct(P: Double): Double;
  var
    Lo: Integer;
  begin
    P := EnsureRange(P, 0, 100) / 100;
    H := (N - 1) * P;
    Lo := Trunc(H);
    if Lo >= N - 1 then Exit(Cp^.Nums[N - 1]);
    Result := Cp^.Nums[Lo] + (H - Lo) * (Cp^.Nums[Lo + 1] - Cp^.Nums[Lo]);
  end;

begin
  if Length(FCondCache) <> CondCount then CondReset;
  Rp := @CondRules[AIdx];
  Cp := @FCondCache[AIdx];
  { 式 }
  if (Book <> nil) and FormulasEnabled then Eng := Book.Engine else Eng := nil;
  if not Cp^.Compiled or (Cp^.Eng <> Eng) then
  begin
    Cp^.Compiled := True;
    Cp^.Eng := Eng;
    Cp^.Comp1 := nil;
    Cp^.Comp2 := nil;
    if (Eng <> nil) and (Rp^.Kind in [cfCellIs, cfExpression]) then
    begin
      if Rp^.F1 <> '' then Cp^.Comp1 := Book.Engine.CompileAt(Rp^.Range.Col1, Rp^.Range.Row1, '=' + Rp^.F1);
      if Rp^.F2 <> '' then Cp^.Comp2 := Book.Engine.CompileAt(Rp^.Range.Col1, Rp^.Range.Row1, '=' + Rp^.F2);
    end;
  end;
  { 統計 }
  if not (Rp^.Kind in [cfTop10, cfAverage, cfDuplicate, cfUnique, cfColorScale, cfDataBar, cfIconSet]) then Exit;
  if Cp^.Gen = FCondGen then Exit;
  Cp^.Gen := FCondGen;
  Cp^.Nums := nil;
  Cp^.Keys := nil;
  N := 0;
  NK := 0;
  Sum := 0;
  for Rw := Rp^.Range.Row1 to Min(Rp^.Range.Row2, Cells.RowEnd - 1) do
  begin
    RowP := Cells.RowAt(Rw);
    if RowP = nil then Continue;
    I := Cells.LowerCol(RowP, Rp^.Range.Col1);
    while (I < RowP^.N) and (RowP^.Items[I].Key mod CsMaxCols <= Rp^.Range.Col2) do
    begin
      V := CsCellValue(RowP^.Items[I].Value);
      Inc(I);
      if Rp^.Kind in [cfDuplicate, cfUnique] then
      begin
        S := CondKey(V);
        if S = '' then Continue;
        if NK >= Length(Cp^.Keys) then SetLength(Cp^.Keys, NK * 2 + 16);
        Cp^.Keys[NK] := S;
        Inc(NK);
      end
      else if V.Kind = vkNumber then
      begin
        if N >= Length(Cp^.Nums) then SetLength(Cp^.Nums, N * 2 + 16);
        Cp^.Nums[N] := V.Num;
        Sum := Sum + V.Num;
        Inc(N);
      end;
    end;
  end;
  SetLength(Cp^.Keys, NK);
  SetLength(Cp^.Nums, N);
  if NK > 1 then specialize TArrayHelper<string>.Sort(Cp^.Keys);
  if N > 1 then specialize TArrayHelper<Double>.Sort(Cp^.Nums);
  if N = 0 then Exit;
  Cp^.Avg := Sum / N;
  if Rp^.Kind = cfTop10 then
  begin
    if Rp^.Percent then Cnt := Trunc(N * Rp^.Rank / 100) else Cnt := Rp^.Rank;
    Cnt := EnsureRange(Cnt, 1, N);
    if Rp^.Bottom then Cp^.Cut := Cp^.Nums[Cnt - 1] else Cp^.Cut := Cp^.Nums[N - Cnt];
  end;
  if Rp^.Kind in [cfColorScale, cfDataBar, cfIconSet] then
    for I := 0 to Min(Rp^.ScaleN, 5) - 1 do
    begin
      case Rp^.Scale[I].Kind of
        skMin: K := Cp^.Nums[0];
        skMax: K := Cp^.Nums[N - 1];
        skPercent: K := Cp^.Nums[0] + (Cp^.Nums[N - 1] - Cp^.Nums[0]) * Rp^.Scale[I].Value / 100;
        skPercentile: K := Pct(Rp^.Scale[I].Value);
      else
        K := Rp^.Scale[I].Value;
      end;
      Cp^.Pt[I] := K;
    end;
end;

{ 規則の式（AWhich = 1・2）を、セルの位置で計算する }
function TCsSheetData.CondFormulaValue(AIdx, AWhich, ACol, ARow: Integer): TCsfValue;
var
  Cp: TObject;
  F: string;
begin
  if AWhich = 1 then begin Cp := FCondCache[AIdx].Comp1; F := CondRules[AIdx].F1; end
  else begin Cp := FCondCache[AIdx].Comp2; F := CondRules[AIdx].F2; end;
  if F = '' then Exit(CsfErrorValue(ecValue));
  if FCondCache[AIdx].Eng <> nil then
    Result := Book.Engine.EvalComp(Cp, SheetId, ACol, ARow)
  else
    Result := CondLiteral(F);
  if Result.Kind = vkEmpty then Result := CsfNumberValue(0);
end;

function TCsSheetData.CondMatch(AIndex, ACol, ARow: Integer): Boolean;
var
  Rp: ^TCsCondRule;
  Cp: ^TCsCondCache;
  V, A, B, T: TCsfValue;
  P: PCsCell;
  S, U: string;
  I, J: Integer;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= CondCount) then Exit;
  Rp := @CondRules[AIndex];
  if not CondInRange(Rp^.Range, ACol, ARow) then Exit;
  CondPrepare(AIndex);
  Cp := @FCondCache[AIndex];
  P := Cells.Find(CellKey(ACol, ARow));
  if P = nil then V := Default(TCsfValue) else V := CsCellValue(P^);
  case Rp^.Kind of
    cfCellIs:
      begin
        if V.Kind = vkError then Exit;
        if V.Kind = vkEmpty then V := CsfNumberValue(0);
        A := CondFormulaValue(AIndex, 1, ACol, ARow);
        if A.Kind = vkError then Exit;
        case Rp^.Op of
          coBetween, coNotBetween:
            begin
              B := CondFormulaValue(AIndex, 2, ACol, ARow);
              if B.Kind = vkError then Exit;
              if CondCmp(A, B) > 0 then begin T := A; A := B; B := T; end;
              Result := (CondCmp(V, A) >= 0) and (CondCmp(V, B) <= 0);
              if Rp^.Op = coNotBetween then Result := not Result;
            end;
          coEqual: Result := CondCmp(V, A) = 0;
          coNotEqual: Result := CondCmp(V, A) <> 0;
          coGreater: Result := CondCmp(V, A) > 0;
          coLess: Result := CondCmp(V, A) < 0;
          coGreaterEqual: Result := CondCmp(V, A) >= 0;
          coLessEqual: Result := CondCmp(V, A) <= 0;
        end;
      end;
    cfExpression:
      begin
        A := CondFormulaValue(AIndex, 1, ACol, ARow);
        Result := ((A.Kind = vkBool) and A.Bool) or ((A.Kind = vkNumber) and (A.Num <> 0));
      end;
    cfTop10:
      if (V.Kind = vkNumber) and (Length(Cp^.Nums) > 0) then
        if Rp^.Bottom then Result := V.Num <= Cp^.Cut else Result := V.Num >= Cp^.Cut;
    cfAverage:
      if (V.Kind = vkNumber) and (Length(Cp^.Nums) > 0) then
        if Rp^.Below then
        begin
          if Rp^.EqualAvg then Result := V.Num <= Cp^.Avg else Result := V.Num < Cp^.Avg;
        end
        else if Rp^.EqualAvg then Result := V.Num >= Cp^.Avg
        else Result := V.Num > Cp^.Avg;
    cfDuplicate, cfUnique:
      begin
        S := CondKey(V);
        if S = '' then Exit;
        I := CondLower(Cp^.Keys, S);
        J := I;
        while (J < Length(Cp^.Keys)) and (Cp^.Keys[J] = S) do Inc(J);
        if Rp^.Kind = cfDuplicate then Result := J - I > 1 else Result := J - I = 1;
      end;
    cfText:
      begin
        if V.Kind = vkError then Exit(Rp^.Op = coNotContains);
        S := UTF8UpperCase(CondText(V));
        U := UTF8UpperCase(Rp^.Text);
        case Rp^.Op of
          coNotContains: Result := (U = '') or (Pos(U, S) = 0);
          coBeginsWith: Result := (U <> '') and (System.Copy(S, 1, Length(U)) = U);
          coEndsWith: Result := (U <> '') and (Length(S) >= Length(U)) and (System.Copy(S, Length(S) - Length(U) + 1, MaxInt) = U);
        else
          Result := (U <> '') and (Pos(U, S) > 0);
        end;
        if (U = '') and (Rp^.Op = coNotContains) then Result := False;
      end;
    cfBlanks: Result := (V.Kind = vkEmpty) or ((V.Kind = vkText) and (Trim(V.Text) = ''));
    cfNoBlanks: Result := not ((V.Kind = vkEmpty) or ((V.Kind = vkText) and (Trim(V.Text) = '')));
    cfErrors: Result := V.Kind = vkError;
    cfNoErrors: Result := V.Kind <> vkError;
    cfColorScale, cfDataBar, cfIconSet: Result := (V.Kind = vkNumber) and (Length(Cp^.Nums) > 0);
  end;
end;

function TCsSheetData.CondScaleColor(AIdx, ACol, ARow: Integer; out AColor: TCsColor): Boolean;
var
  Rp: ^TCsCondRule;
  Cp: ^TCsCondCache;
  P: PCsCell;
  V: TCsfValue;
  I, N: Integer;
  X: Double;
begin
  Result := False;
  AColor := CsClNone;
  Rp := @CondRules[AIdx];
  N := Min(Rp^.ScaleN, 3);
  if N < 2 then Exit;
  CondPrepare(AIdx);
  Cp := @FCondCache[AIdx];
  if Length(Cp^.Nums) = 0 then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P = nil then Exit;
  V := CsCellValue(P^);
  if V.Kind <> vkNumber then Exit;
  Result := True;
  X := V.Num;
  if X <= Cp^.Pt[0] then begin AColor := Rp^.Scale[0].Color; Exit; end;
  AColor := Rp^.Scale[N - 1].Color;
  if X >= Cp^.Pt[N - 1] then Exit;
  for I := 0 to N - 2 do
    if X <= Cp^.Pt[I + 1] then
    begin
      if Cp^.Pt[I + 1] > Cp^.Pt[I] then
        AColor := CondMix(Rp^.Scale[I].Color, Rp^.Scale[I + 1].Color, (X - Cp^.Pt[I]) / (Cp^.Pt[I + 1] - Cp^.Pt[I]))
      else
        AColor := Rp^.Scale[I + 1].Color;
      Exit;
    end;
end;

function TCsSheetData.CondStyleAt(ACol, ARow: Integer): TCsStyle;
var
  I: Integer;
  Done, F: TCsStyleFields;
  C: TCsColor;
  Rp: ^TCsCondRule;
begin
  Result := StyleAt(ACol, ARow);
  Done := [];
  for I := 0 to CondCount - 1 do
  begin
    Rp := @CondRules[I];
    if not CondInRange(Rp^.Range, ACol, ARow) then Continue;
    if Rp^.Kind = cfColorScale then
    begin
      if not (spFill in Done) and CondScaleColor(I, ACol, ARow, C) then
      begin
        Result.FillColor := C;
        Result.FillPattern := fpSolid;
        Include(Done, spFill);
      end;
      Continue;
    end;
    if Rp^.Kind in [cfDataBar, cfIconSet] then Continue;       // 書式は変えない（棒・アイコンは CondVisualAt）
    if not CondMatch(I, ACol, ARow) then Continue;
    F := Rp^.Format.Fields - Done;
    if spFontColor in F then Result.FontColor := Rp^.Format.Style.FontColor;
    if spFill in F then
    begin
      Result.FillColor := Rp^.Format.Style.FillColor;
      Result.FillPattern := fpSolid;
    end;
    if spBold in F then Result.Bold := Rp^.Format.Style.Bold;
    if spItalic in F then Result.Italic := Rp^.Format.Style.Italic;
    if spUnderline in F then Result.Underline := Rp^.Format.Style.Underline;
    if spStrike in F then Result.Strike := Rp^.Format.Style.Strike;
    Done := Done + Rp^.Format.Fields;
    if Rp^.StopIfTrue then Break;
  end;
end;

{ データバー・アイコンセット：セルに描く棒とアイコン。規則の優先の順で、はじめのデータバーと、はじめのアイコンセット }
function TCsSheetData.CondVisualAt(ACol, ARow: Integer; out AVis: TCsCondVisual): Boolean;
var
  I, J, K, N: Integer;
  Rp: ^TCsCondRule;
  Cp: ^TCsCondCache;
  P: PCsCell;
  V: TCsfValue;
  X, Lo, Hi, F: Double;
begin
  AVis := Default(TCsCondVisual);
  Result := False;
  P := nil;
  for I := 0 to CondCount - 1 do
  begin
    Rp := @CondRules[I];
    if not (Rp^.Kind in [cfDataBar, cfIconSet]) or not CondInRange(Rp^.Range, ACol, ARow) then Continue;
    if (Rp^.Kind = cfDataBar) and AVis.HasBar then Continue;
    if (Rp^.Kind = cfIconSet) and AVis.HasIcon then Continue;
    if P = nil then
    begin
      P := Cells.Find(CellKey(ACol, ARow));
      if P = nil then Exit;
      V := CsCellValue(P^);
      if V.Kind <> vkNumber then Exit;
    end;
    CondPrepare(I);
    Cp := @FCondCache[I];
    if Length(Cp^.Nums) = 0 then Continue;
    X := V.Num;
    if Rp^.Kind = cfDataBar then
    begin
      Lo := Cp^.Pt[0];
      Hi := Cp^.Pt[1];
      if Hi > Lo then F := EnsureRange((X - Lo) / (Hi - Lo), 0, 1)
      else if X >= Hi then F := 1
      else F := 0;
      AVis.HasBar := True;
      AVis.BarLen := EnsureRange((Rp^.BarMinLen + F * (Rp^.BarMaxLen - Rp^.BarMinLen)) / 100, 0, 1);
      AVis.BarColor := Rp^.BarColor;
    end
    else
    begin
      N := Min(Min(Rp^.ScaleN, CsIconCounts[Rp^.Icons]), 5);
      K := 0;
      for J := 1 to N - 1 do
        if (Rp^.Scale[J].Gt and (X > Cp^.Pt[J])) or (not Rp^.Scale[J].Gt and (X >= Cp^.Pt[J])) then K := J;
      if Rp^.Reverse then K := CsIconCounts[Rp^.Icons] - 1 - K;
      AVis.HasIcon := True;
      AVis.Icons := Rp^.Icons;
      AVis.IconIndex := K;
    end;
    if Rp^.HideValue then AVis.HideValue := True;
    Result := True;
  end;
end;

function TCsSheetData.CondRuleCount: Integer;
begin
  Result := CondCount;
end;

function TCsSheetData.CondRule(AIndex: Integer): TCsCondRule;
begin
  if (AIndex < 0) or (AIndex >= CondCount) then raise ERangeError.CreateFmt('CondRule: %d', [AIndex]);
  Result := CondRules[AIndex];
end;

function TCsSheetData.HasCondRules(const ARange: TCsRange): Boolean;
var
  I: Integer;
begin
  for I := 0 to CondCount - 1 do
    if CondCross(CondRules[I].Range, ARange) then Exit(True);
  Result := False;
end;

procedure TCsSheetData.RecordCond;
begin
  if (CurRec = nil) or CurRec.HasCond then Exit;
  CurRec.HasCond := True;
  CurRec.CB := System.Copy(CondRules, 0, CondCount);
end;

procedure TCsSheetData.FinishCond(R: TCsUndoRec);
var
  I: Integer;
begin
  R.CA := System.Copy(CondRules, 0, CondCount);
  if Length(R.CB) = Length(R.CA) then
  begin
    R.HasCond := False;
    for I := 0 to High(R.CA) do
      if CsCondRuleText(R.CB[I]) <> CsCondRuleText(R.CA[I]) then R.HasCond := True;
  end;
  if not R.HasCond then begin R.CB := nil; R.CA := nil; end;
end;

procedure TCsSheetData.AddCondRule(const ARule: TCsCondRule);
var
  I: Integer;
  R: TCsCondRule;
begin
  R := ARule;
  CheckRange(R.Range);
  BeginOp;
  try
    RecordCond;
    SetLength(CondRules, CondCount + 1);
    for I := CondCount downto 1 do CondRules[I] := CondRules[I - 1];
    CondRules[0] := R;
    Inc(CondCount);
    CondReset;
    Changed(dcStyle, R.Range);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.DeleteCondRule(AIndex: Integer);
var
  I: Integer;
  R: TCsRange;
begin
  if (AIndex < 0) or (AIndex >= CondCount) then Exit;
  R := CondRules[AIndex].Range;
  BeginOp;
  try
    RecordCond;
    for I := AIndex to CondCount - 2 do CondRules[I] := CondRules[I + 1];
    Dec(CondCount);
    SetLength(CondRules, CondCount);
    CondReset;
    Changed(dcStyle, R);
  finally
    EndOp;
  end;
end;

{ 範囲に重なる（AInside なら、すっかり入っている）規則を消す。BeginOp〜EndOp の中で呼ぶ }
procedure TCsSheetData.CondRemoveWhere(const ARange: TCsRange; AInside: Boolean);
var
  I, N: Integer;
  Hit: Boolean;
  New: TCsCondRules;
  R: TCsRange;
begin
  if CondCount = 0 then Exit;
  New := nil;
  SetLength(New, CondCount);
  N := 0;
  for I := 0 to CondCount - 1 do
  begin
    R := CondRules[I].Range;
    if AInside then
      Hit := (R.Col1 >= ARange.Col1) and (R.Col2 <= ARange.Col2) and (R.Row1 >= ARange.Row1) and (R.Row2 <= ARange.Row2)
    else
      Hit := CondCross(R, ARange);
    if Hit then Continue;
    New[N] := CondRules[I];
    Inc(N);
  end;
  if N = CondCount then Exit;
  RecordCond;
  SetLength(New, N);
  CondRules := New;
  CondCount := N;
  CondReset;
  Changed(dcStyle, CsAllRange);
end;

procedure TCsSheetData.ClearCondRules(const ARange: TCsRange);
begin
  BeginOp;
  try
    CondRemoveWhere(ARange, False);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.SetCondRules(const ARules: TCsCondRules);
begin
  CondRules := System.Copy(ARules);
  CondCount := Length(CondRules);
  CondReset;
  Changed(dcStyle, CsAllRange);
end;

procedure TCsSheetData.ApplyConds(ARec: TCsUndoRec; AUndo: Boolean);
begin
  if not ARec.HasCond then Exit;
  if AUndo then CondRules := System.Copy(ARec.CB) else CondRules := System.Copy(ARec.CA);
  CondCount := Length(CondRules);
  CondReset;
  Changed(dcStyle, CsAllRange);
end;

{ 行・列の挿入・削除（ShiftCells から）：範囲を、結合と同じく、ずらす・広げる・縮める。式は、セルの式と同じく直す }
procedure TCsSheetData.ShiftConds(AVert, AInsert: Boolean; AL, AN, ACnt, ABA, ABB: Integer; const AEd: TCsfEdit);
var
  New: TCsCondRules;
  I, NC, A1, A2, B1, B2, NA1, NA2, H, Removed: Integer;
  M: TCsRange;

  function Adj(const F: string): string;
  var
    Ch: Boolean;
    S: string;
  begin
    Result := F;
    if F = '' then Exit;
    S := CsfAdjustFormula('=' + F, Name, AEd, Ch);
    if not Ch then Exit;
    if (S <> '') and (S[1] = '=') then System.Delete(S, 1, 1);
    Result := S;
  end;

begin
  RecordCond;
  New := nil;
  SetLength(New, CondCount);
  NC := 0;
  for I := 0 to CondCount - 1 do
  begin
    M := CondRules[I].Range;
    if AVert then begin A1 := M.Row1; A2 := M.Row2; B1 := M.Col1; B2 := M.Col2; end
    else begin A1 := M.Col1; A2 := M.Col2; B1 := M.Row1; B2 := M.Row2; end;
    if not ((B2 < ABA) or (B1 > ABB) or (A2 < AL)) and not ((B1 < ABA) or (B2 > ABB)) then
    begin
      if AInsert then
      begin
        if A1 >= AL then begin NA1 := A1 + AN; NA2 := A2 + AN; end
        else begin NA1 := A1; NA2 := A2 + AN; end;
        if NA1 >= ACnt then Continue;
        if NA2 >= ACnt then NA2 := ACnt - 1;
      end
      else
      begin
        if A1 >= AL + AN then begin NA1 := A1 - AN; NA2 := A2 - AN; end
        else
        begin
          Removed := Max(0, Min(A2, AL + AN - 1) - Max(A1, AL) + 1);
          H := A2 - A1 + 1 - Removed;
          if H <= 0 then Continue;
          if A1 < AL then NA1 := A1 else NA1 := AL;
          NA2 := NA1 + H - 1;
        end;
      end;
      if AVert then begin M.Row1 := NA1; M.Row2 := NA2; end
      else begin M.Col1 := NA1; M.Col2 := NA2; end;
    end;
    New[NC] := CondRules[I];
    New[NC].Range := M;
    New[NC].F1 := Adj(New[NC].F1);
    New[NC].F2 := Adj(New[NC].F2);
    Inc(NC);
  end;
  SetLength(New, NC);
  CondRules := New;
  CondCount := NC;
  CondReset;
  Changed(dcStyle, CsAllRange);
end;
