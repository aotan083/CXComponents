{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ ---------- 段階 F6：フィルハンドルと連続データ（試験仕様 TCsheet_TestSpec.md 32 章） ----------
  uCsData.pas の終わりで読み込む（計算の道より前のコードの大きさを変えない。F5 の速さの教え） }

const
  CsFillListSrc: array[0..8] of string = (
    'Sun,Mon,Tue,Wed,Thu,Fri,Sat',
    'Sunday,Monday,Tuesday,Wednesday,Thursday,Friday,Saturday',
    'Jan,Feb,Mar,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec',
    'January,February,March,April,May,June,July,August,September,October,November,December',
    '日,月,火,水,木,金,土',
    '日曜日,月曜日,火曜日,水曜日,木曜日,金曜日,土曜日',
    '1月,2月,3月,4月,5月,6月,7月,8月,9月,10月,11月,12月',
    '子,丑,寅,卯,辰,巳,午,未,申,酉,戌,亥',
    '甲,乙,丙,丁,戊,己,庚,辛,壬,癸');

var
  CsFillLists: array of TStringDynArray;

procedure CsFillListsInit;
var
  I: Integer;
begin
  if Length(CsFillLists) > 0 then Exit;
  SetLength(CsFillLists, Length(CsFillListSrc));
  for I := 0 to High(CsFillListSrc) do CsFillLists[I] := SplitString(CsFillListSrc[I], ',');
end;

{ 決まった並びの項目なら True（並びの番号・項目の番号）。大文字・小文字は区別しない }
function CsFillListFind(const S: string; out AList, AIdx: Integer): Boolean;
var
  I, J: Integer;
  L: string;
begin
  Result := False;
  AList := -1;
  AIdx := -1;
  if S = '' then Exit;
  CsFillListsInit;
  L := LowerCase(S);
  for I := 0 to High(CsFillLists) do
    for J := 0 to High(CsFillLists[I]) do
      if LowerCase(CsFillLists[I][J]) = L then
      begin
        AList := I;
        AIdx := J;
        Result := True;
        Exit;
      end;
end;

{ 並びの項目 AIdx（はみ出したら回す） }
function CsFillListItem(AList, AIdx: Integer): string;
var
  N: Integer;
begin
  N := Length(CsFillLists[AList]);
  AIdx := AIdx mod N;
  if AIdx < 0 then Inc(AIdx, N);
  Result := CsFillLists[AList][AIdx];
end;

{ 大文字・小文字を、元の項目に合わせる（全部小文字・全部大文字・そのまま） }
function CsFillCase(const ASrc, AItem: string): string;
begin
  if (ASrc = LowerCase(ASrc)) and (ASrc <> UpperCase(ASrc)) then Result := LowerCase(AItem)
  else if (ASrc = UpperCase(ASrc)) and (ASrc <> LowerCase(ASrc)) then Result := UpperCase(AItem)
  else Result := AItem;
end;

{ 数を含む文字なら True（最後の数字の並びの前・後・数・0 で埋める桁数） }
function CsFillTextNum(const S: string; out APre, ASuf: string; out ANum: Int64; out AWidth: Integer): Boolean;
var
  I, E: Integer;
  D: string;
begin
  Result := False;
  APre := '';
  ASuf := '';
  ANum := 0;
  AWidth := 0;
  E := Length(S);
  while (E >= 1) and not (S[E] in ['0'..'9']) do Dec(E);
  if E < 1 then Exit;
  I := E;
  while (I > 1) and (S[I - 1] in ['0'..'9']) do Dec(I);
  D := Copy(S, I, E - I + 1);
  if Length(D) > 15 then Exit;
  APre := Copy(S, 1, I - 1);
  ASuf := Copy(S, E + 1, MaxInt);
  ANum := StrToInt64(D);
  if (Length(D) > 1) and (D[1] = '0') then AWidth := Length(D);
  Result := True;
end;

function CsFillNumText(const APre, ASuf: string; ANum: Int64; AWidth: Integer): string;
var
  D: string;
begin
  D := IntToStr(Abs(ANum));
  while Length(D) < AWidth do D := '0' + D;
  Result := APre + D + ASuf;
end;

{ 15 桁に丸める（0.1 + 0.2 のような、2 進の端数を落とす） }
function CsFillRound(V: Double): Double;
var
  FS: TFormatSettings;
begin
  if (V = 0) or IsNan(V) or IsInfinite(V) then Exit(V);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloat(FloatToStrF(V, ffGeneral, 15, 0, FS), FS);
end;

function CsFillIsDate(const AStyle: TCsStyle): Boolean;
var
  Secs: TCsSecs;
begin
  Result := False;
  if AStyle.NumFormat = '' then Exit;
  Secs := CsSections(AStyle.NumFormat);
  Result := (Length(Secs) > 0) and Secs[0].IsDate;
end;

{ 数のセルの Raw（打つときの文字）：日付は日付の文字、パーセントは % つき（uCsDataFile の XlRawOfNumber と同じ） }
function CsRawOfNumber(ANum: Double; const AStyle: TCsStyle): string;
var
  C: TCsColor;
begin
  Result := CsfNumToStr(ANum);
  if AStyle.NumFormat = '' then Exit;
  if CsFillIsDate(AStyle) and (ANum >= 1) and (ANum < 2958466) then
  begin
    if Frac(ANum) = 0 then Result := CsFormatValue(ANum, 'yyyy/m/d', C)
    else if AStyle.NumCategory = ncTime then Result := CsFormatValue(ANum, 'h:mm:ss', C)
    else Result := CsFormatValue(ANum, 'yyyy/m/d h:mm:ss', C);
  end
  else if CsFillIsDate(AStyle) and (ANum >= 0) and (ANum < 1) then
    Result := CsFormatValue(ANum, 'h:mm:ss', C)
  else if (AStyle.NumCategory = ncPercent) and (Pos('%', AStyle.NumFormat) > 0) then
    Result := CsfNumToStr(ANum * 100) + '%';
end;

{ 元の範囲を、先の範囲へ伸ばす（フィルハンドル。試験仕様 32.1）。変えたら True }
function TCsSheetData.AutoFill(const ASource, ATarget: TCsRange; AMode: TCsAutoFillMode): Boolean;
type
  TFillKind = (fkCycle, fkTrend, fkStep, fkMonths, fkList, fkText);
var
  Vert: Boolean;
  N, Lines, Ln, J, K, Q, P, P1, P2, S1, S2, T1, T2, C, R, SC, SR: Integer;
  Src: array of TCsCell;
  Kind: TFillKind;
  A, B, Step: Double;
  MStep, List, Idx0, LStep, Wd, W2, L2, I2: Integer;
  Pre, Suf, Pre2, Suf2: string;
  V0, VStep, V: Int64;
  X, Y: TCsCell;
  { 混じった並びの組（Excel と同じ：続く数・続く同じ並びの項目・続く同じ形の数を含む文字が 1 つの組。間の空のセルは組を切らない） }
  GOf, GPos: array of Integer;                     // セルの組（-1 は組なし）と、組の中の番号
  GKind: array of TFillKind;                       // fkTrend・fkList・fkText
  GN, GList, GIdx, GLStep, GWd: array of Integer;
  GA, GB: array of Double;
  GPre, GSuf: array of string;
  GV0, GVStep: array of Int64;

  procedure LineCell(APos: Integer; out ACol, ARow: Integer);
  begin
    if Vert then
    begin
      ACol := ASource.Col1 + Ln;
      ARow := APos;
    end
    else
    begin
      ACol := APos;
      ARow := ASource.Row1 + Ln;
    end;
  end;

  procedure Trend;
  var
    I: Integer;
    Km, Ym, Sxx, Sxy: Double;
  begin
    Km := (N - 1) / 2;
    Ym := 0;
    for I := 0 to N - 1 do Ym := Ym + Src[I].Num;
    Ym := Ym / N;
    Sxx := 0;
    Sxy := 0;
    for I := 0 to N - 1 do
    begin
      Sxx := Sxx + Sqr(I - Km);
      Sxy := Sxy + (I - Km) * (Src[I].Num - Ym);
    end;
    B := Sxy / Sxx;
    A := Ym - B * Km;
    Kind := fkTrend;
  end;

  { 日が全部同じで、月の差が同じ（0 でない）なら True }
  function Months: Boolean;
  var
    I, Mi, Prev: Integer;
    Yr, Mo, Dy, D0: Word;
  begin
    Result := False;
    Prev := 0;
    D0 := 0;
    MStep := 0;
    for I := 0 to N - 1 do
    begin
      if (Frac(Src[I].Num) <> 0) or (Src[I].Num < 1) then Exit;
      DecodeDate(Src[I].Num, Yr, Mo, Dy);
      if I = 0 then D0 := Dy
      else if Dy <> D0 then Exit;
      Mi := Yr * 12 + Mo;
      if I = 1 then MStep := Mi - Prev
      else if (I > 1) and (Mi - Prev <> MStep) then Exit;
      Prev := Mi;
    end;
    Result := MStep <> 0;
  end;

  procedure Classify;
  var
    I, L1, I1, W1: Integer;
    AllNum, AllDate, Ok: Boolean;
    Pr1, Sf1: string;
    V1: Int64;
  begin
    Kind := fkCycle;
    AllNum := True;
    AllDate := True;
    for I := 0 to N - 1 do
    begin
      if Src[I].Kind <> ckNumber then begin AllNum := False; Break; end;
      if not CsFillIsDate(Styles[Src[I].Style]) then AllDate := False;
    end;
    if AllNum then
    begin
      if AllDate then
      begin
        if N = 1 then
        begin
          Kind := fkStep;
          if Src[0].Num < 1 then Step := 1 / 24 else Step := 1;    // 時刻だけは 1 時間ずつ
        end
        else if Months then Kind := fkMonths
        else Trend;
      end
      else if N = 1 then
      begin
        if AMode = afSeries then begin Kind := fkStep; Step := 1; end;
      end
      else Trend;
      Exit;
    end;
    for I := 0 to N - 1 do
      if (Src[I].Kind <> ckText) or (Src[I].Raw = '') or (Src[I].Raw[1] = '''') then Exit;
    if CsFillListFind(Src[0].Raw, List, Idx0) then
    begin
      Ok := True;
      LStep := 1;
      for I := 1 to N - 1 do
        if not CsFillListFind(Src[I].Raw, L1, I1) or (L1 <> List) then Ok := False
        else if I = 1 then LStep := I1 - Idx0;
      if Ok then
      begin
        Kind := fkList;
        Exit;
      end;
    end;
    if CsFillTextNum(Src[0].Raw, Pre, Suf, V0, Wd) then
    begin
      Ok := True;
      VStep := 1;
      for I := 1 to N - 1 do
        if not CsFillTextNum(Src[I].Raw, Pr1, Sf1, V1, W1) or (Pr1 <> Pre) or (Sf1 <> Suf) then Ok := False
        else if I = 1 then VStep := V1 - V0;
      if Ok then Kind := fkText;
    end;
  end;

  procedure BuildGroups;
  var
    I, G, L1, I1, W1, M, J2: Integer;
    Pr1, Sf1: string;
    V1: Int64;
    Km, Ym, Sxx, Sxy: Double;
    Kd: TFillKind;
    Cur: Integer;

    function ClassOf(const AX: TCsCell; out AL, AI, AW: Integer; out APr, ASf: string; out AV: Int64): TFillKind;
    begin
      Result := fkCycle;
      AL := 0; AI := 0; AW := 0; APr := ''; ASf := ''; AV := 0;
      if AX.Kind = ckNumber then Exit(fkTrend);
      if (AX.Kind <> ckText) or (AX.Raw = '') or (AX.Raw[1] = '''') then Exit;
      if CsFillListFind(AX.Raw, AL, AI) then Exit(fkList);
      if CsFillTextNum(AX.Raw, APr, ASf, AV, AW) then Exit(fkText);
    end;

  begin
    SetLength(GOf, N);
    SetLength(GPos, N);
    SetLength(GKind, 0); SetLength(GN, 0); SetLength(GList, 0); SetLength(GIdx, 0); SetLength(GLStep, 0); SetLength(GWd, 0);
    SetLength(GA, 0); SetLength(GB, 0); SetLength(GPre, 0); SetLength(GSuf, 0); SetLength(GV0, 0); SetLength(GVStep, 0);
    Cur := -1;
    for I := 0 to N - 1 do
    begin
      GOf[I] := -1;
      GPos[I] := 0;
      if Src[I].Kind = ckEmpty then Continue;          // 空のセルは組を切らない
      Kd := ClassOf(Src[I], L1, I1, W1, Pr1, Sf1, V1);
      if Kd = fkCycle then begin Cur := -1; Continue; end;
      if (Cur >= 0) and (GKind[Cur] = Kd) and
         ((Kd = fkTrend) or ((Kd = fkList) and (GList[Cur] = L1)) or ((Kd = fkText) and (GPre[Cur] = Pr1) and (GSuf[Cur] = Sf1))) then
      begin
        G := Cur;
        if GN[G] = 1 then
          if Kd = fkList then GLStep[G] := I1 - GIdx[G]
          else if Kd = fkText then GVStep[G] := V1 - GV0[G];
      end
      else
      begin
        G := Length(GKind);
        SetLength(GKind, G + 1); SetLength(GN, G + 1); SetLength(GList, G + 1); SetLength(GIdx, G + 1); SetLength(GLStep, G + 1);
        SetLength(GWd, G + 1); SetLength(GA, G + 1); SetLength(GB, G + 1); SetLength(GPre, G + 1); SetLength(GSuf, G + 1);
        SetLength(GV0, G + 1); SetLength(GVStep, G + 1);
        GKind[G] := Kd; GN[G] := 0; GList[G] := L1; GIdx[G] := I1; GLStep[G] := 1; GWd[G] := W1;
        GPre[G] := Pr1; GSuf[G] := Sf1; GV0[G] := V1; GVStep[G] := 1; GA[G] := 0; GB[G] := 1;
        Cur := G;
      end;
      GOf[I] := G;
      GPos[I] := GN[G];
      Inc(GN[G]);
    end;
    { 数の組は、組の中の番号で直線（1 つなら 1 ずつ） }
    for G := 0 to High(GKind) do
      if GKind[G] = fkTrend then
      begin
        M := GN[G];
        Km := (M - 1) / 2;
        Ym := 0;
        for J2 := 0 to N - 1 do if GOf[J2] = G then Ym := Ym + Src[J2].Num;
        Ym := Ym / M;
        if M = 1 then begin GB[G] := 1; GA[G] := Ym; Continue; end;
        Sxx := 0; Sxy := 0;
        for J2 := 0 to N - 1 do
          if GOf[J2] = G then
          begin
            Sxx := Sxx + Sqr(GPos[J2] - Km);
            Sxy := Sxy + (GPos[J2] - Km) * (Src[J2].Num - Ym);
          end;
        GB[G] := Sxy / Sxx;
        GA[G] := Ym - GB[G] * Km;
      end;
  end;

  procedure SetNum(AValue: Double);
  begin
    X.Kind := ckNumber;
    X.Num := AValue;
    X.Raw := CsRawOfNumber(AValue, Styles[X.Style]);
    X.CText := '';
    X.CKind := ckEmpty;
  end;

  procedure SetText(const S: string);
  begin
    X.Kind := ckText;
    X.Raw := S;
    X.Num := 0;
    X.CText := '';
    X.CKind := ckEmpty;
  end;

begin
  Result := False;
  CheckRange(ASource);
  CheckRange(ATarget);
  if (ATarget.Col1 = ASource.Col1) and (ATarget.Col2 = ASource.Col2) and
     ((ATarget.Row1 <> ASource.Row1) or (ATarget.Row2 <> ASource.Row2)) then
  begin
    Vert := True;
    S1 := ASource.Row1; S2 := ASource.Row2; T1 := ATarget.Row1; T2 := ATarget.Row2;
    Lines := ASource.Col2 - ASource.Col1 + 1;
  end
  else if (ATarget.Row1 = ASource.Row1) and (ATarget.Row2 = ASource.Row2) and
     ((ATarget.Col1 <> ASource.Col1) or (ATarget.Col2 <> ASource.Col2)) then
  begin
    Vert := False;
    S1 := ASource.Col1; S2 := ASource.Col2; T1 := ATarget.Col1; T2 := ATarget.Col2;
    Lines := ASource.Row2 - ASource.Row1 + 1;
  end
  else Exit;
  if (T1 = S1) and (T2 < S2) then
  begin
    { 縮める：外れた部分の中身を消す }
    if T2 < T1 then Exit;
    if Vert then ClearContents(CsRange(ASource.Col1, T2 + 1, ASource.Col2, S2))
    else ClearContents(CsRange(T2 + 1, ASource.Row1, S2, ASource.Row2));
    Result := True;
    Exit;
  end;
  if (T1 = S1) and (T2 > S2) then begin P1 := S2 + 1; P2 := T2; end
  else if (T2 = S2) and (T1 < S1) then begin P1 := T1; P2 := S1 - 1; end
  else Exit;
  N := S2 - S1 + 1;
  SetLength(Src, N);
  A := 0; B := 0; Step := 0; MStep := 0; List := 0; Idx0 := 0; LStep := 1;
  Wd := 0; V0 := 0; VStep := 1;
  BeginOp;
  try
    for Ln := 0 to Lines - 1 do
    begin
      for J := 0 to N - 1 do
      begin
        LineCell(S1 + J, C, R);
        if not Cells.TryGetValue(CellKey(C, R), Src[J]) then
        begin
          Src[J] := Default(TCsCell);
          Src[J].Style := BaseStyleId(C, R);
        end;
        Src[J].SpillOf := False;
      end;
      Kind := fkCycle;
      if AMode in [afAuto, afSeries, afNoFormats] then Classify;
      SetLength(GOf, 0);
      if (Kind = fkCycle) and (AMode in [afAuto, afSeries, afNoFormats]) then
        for J := 0 to N - 1 do
          if Src[J].Kind <> ckNumber then
          begin
            BuildGroups;            // 混じった並びだけ（数だけの並びは、Classify の決めのまま）
            Break;
          end;
      for P := P1 to P2 do
      begin
        K := P - S1;
        J := ((K mod N) + N) mod N;
        Q := (K - J) div N;
        LineCell(P, C, R);
        if AMode = afFormats then
        begin
          if not Cells.TryGetValue(CellKey(C, R), X) then X := Default(TCsCell);
          X.Style := Src[J].Style;
          PutCell(C, R, X);
          Continue;
        end;
        X := Src[J];
        case Kind of
          fkTrend: SetNum(CsFillRound(A + B * K));
          fkStep: SetNum(CsFillRound(Src[0].Num + Step * K));
          fkMonths: SetNum(IncMonth(Src[0].Num, MStep * K));
          fkList: SetText(CsFillCase(Src[0].Raw, CsFillListItem(List, Idx0 + LStep * K)));
          fkText: SetText(CsFillNumText(Pre, Suf, V0 + VStep * K, Wd));
        else
          if (Q <> 0) and (Length(GOf) = N) and (GOf[J] >= 0) then
          begin
            { 混じった並びの組：組の中の番号を、回りごとに組の大きさだけ進める }
            I2 := GOf[J];
            L2 := GPos[J] + Q * GN[I2];
            case GKind[I2] of
              fkTrend: SetNum(CsFillRound(GA[I2] + GB[I2] * L2));
              fkList: SetText(CsFillCase(X.Raw, CsFillListItem(GList[I2], GIdx[I2] + GLStep[I2] * L2)));
            else
              SetText(CsFillNumText(GPre[I2], GSuf[I2], GV0[I2] + GVStep[I2] * L2, GWd[I2]));
            end;
          end
          else
          begin
            LineCell(S1 + J, SC, SR);
            X := TransCellAt(SC, SR, X, C - SC, R - SR);
          end;
        end;
        if AMode = afNoFormats then
        begin
          if Cells.TryGetValue(CellKey(C, R), Y) then X.Style := Y.Style
          else X.Style := BaseStyleId(C, R);
        end;
        PutCell(C, R, X);
      end;
    end;
  finally
    EndOp;
  end;
  Changed(dcCells, CsAllRange);
  Result := True;
end;

{ フィルハンドルのダブルクリックで伸ばす先：左の列（なければ右の列）の、すぐ下から続くセルの終わりまで }
function TCsSheetData.AutoFillDownTarget(const ASource: TCsRange; out ATarget: TCsRange): Boolean;

  function Last(ACol: Integer): Integer;
  var
    R: Integer;
  begin
    Result := -1;
    if (ACol < 0) or (ACol >= ColCount) then Exit;
    R := ASource.Row2 + 1;
    while (R < RowCount) and (CellKind(ACol, R) <> ckEmpty) do Inc(R);
    if R > ASource.Row2 + 1 then Result := R - 1;
  end;

var
  L: Integer;
begin
  ATarget := ASource;
  L := Last(ASource.Col1 - 1);
  if L < 0 then L := Last(ASource.Col2 + 1);
  Result := L >= 0;
  if Result then ATarget.Row2 := L;
end;

{ Ctrl を押したときの種類：伸ばす向きに 1 つだけで、全部が数（日付でない）なら afSeries、それ以外は afCopy }
function TCsSheetData.AutoFillCtrlMode(const ASource: TCsRange; AVertical: Boolean): TCsAutoFillMode;
var
  C, R: Integer;
begin
  Result := afCopy;
  if AVertical and (ASource.Row2 <> ASource.Row1) then Exit;
  if not AVertical and (ASource.Col2 <> ASource.Col1) then Exit;
  for R := ASource.Row1 to ASource.Row2 do
    for C := ASource.Col1 to ASource.Col2 do
      if (CellKind(C, R) <> ckNumber) or CsFillIsDate(StyleAt(C, R)) then Exit;
  Result := afSeries;
end;

{ 段階 F6 の残し：連続データの画面の既定（Excel と同じ：横長・正方形は行、縦長は列。始まりが日付なら日付・日。増分 1） }
function TCsSheetData.SeriesDefaults(const ARange: TCsRange): TCsSeriesOptions;
begin
  Result := Default(TCsSeriesOptions);
  Result.ByRows := (ARange.Col2 - ARange.Col1) >= (ARange.Row2 - ARange.Row1);
  Result.SeriesType := stLinear;
  Result.DateUnit := duDay;
  Result.Step := 1;
  if (CellKind(ARange.Col1, ARange.Row1) = ckNumber) and CsFillIsDate(StyleAt(ARange.Col1, ARange.Row1)) then
    Result.SeriesType := stDate;
end;

{ 連続データの作成（Excel の DataSeries と同じ。試験仕様 39.1）。行（列）ごとに、始まりのセルから埋める }
function TCsSheetData.FillSeries(const ARange: TCsRange; const AOpt: TCsSeriesOptions): Boolean;
var
  Rg: TCsRange;
  Lines, Len, Ln, K, N, C, R, St, Last, IStep: Integer;
  X: TCsCell;
  V0, V, Cur, A, B: Double;
  Up, Any, Done: Boolean;
  Px, Py: array of Double;

  procedure At(APos: Integer; out ACol, ARow: Integer);
  begin
    if AOpt.ByRows then
    begin
      ACol := Rg.Col1 + APos;
      ARow := Rg.Row1 + Ln;
    end
    else
    begin
      ACol := Rg.Col1 + Ln;
      ARow := Rg.Row1 + APos;
    end;
  end;

  function CellAt(APos: Integer): TCsCell;
  var
    C1, R1: Integer;
  begin
    At(APos, C1, R1);
    if not Cells.TryGetValue(CellKey(C1, R1), Result) then
    begin
      Result := Default(TCsCell);
      Result.Style := BaseStyleId(C1, R1);
    end;
  end;

  function NumOf(const AX: TCsCell; out AV: Double): Boolean;
  begin
    Result := (AX.Kind = ckNumber) or ((AX.Kind = ckFormula) and (AX.CKind = ckNumber));
    AV := AX.Num;
  end;

  procedure PutNum(APos: Integer; AValue: Double; AStyle: Integer);
  var
    C1, R1: Integer;
    Y: TCsCell;
  begin
    At(APos, C1, R1);
    if not Cells.TryGetValue(CellKey(C1, R1), Y) then Y := Default(TCsCell);
    Y.Style := AStyle;
    Y.Kind := ckNumber;
    Y.Num := AValue;
    Y.Raw := CsRawOfNumber(AValue, Styles[AStyle]);
    Y.CText := '';
    Y.CKind := ckEmpty;
    Y.Rich := '';
    Y.SpillOf := False;
    PutCell(C1, R1, Y);
    Done := True;
  end;

  { 週日（土日を飛ばす）で AN 日進める。時刻は残す }
  function AddWeekdays(AD: Double; AN: Integer): Double;
  var
    D: Double;
    I, Dir: Integer;
  begin
    D := Int(AD);
    if AN >= 0 then Dir := 1 else Dir := -1;
    for I := 1 to Abs(AN) do
    begin
      D := D + Dir;
      while DayOfWeek(D) in [1, 7] do D := D + Dir;
    end;
    Result := D + Frac(AD);
  end;

  function ValAt(AK: Integer): Double;
  begin
    case AOpt.SeriesType of
      stGrowth: Result := V0 * IntPower(AOpt.Step, AK);
      stDate:
        case AOpt.DateUnit of
          duMonth: Result := IncMonth(V0, IStep * AK);
          duYear: Result := IncMonth(V0, 12 * IStep * AK);
          duWeekday: Result := AddWeekdays(V0, IStep * AK);
        else
          Result := V0 + AOpt.Step * AK;
        end;
    else
      Result := V0 + AOpt.Step * AK;
    end;
    Result := CsFillRound(Result);
  end;

  function Passed(AV: Double): Boolean;
  begin
    if not AOpt.HasStop then Exit(False);
    if Up then Result := AV > AOpt.StopValue else Result := AV < AOpt.StopValue;
  end;

  { 傾向の予測：範囲の数から、直線（加算）・指数（乗算）の近似で、行（列）の全部を埋める }
  procedure TrendLine;
  var
    I, M, Sty: Integer;
    Mx, My, Sxx, Sxy, Y: Double;
    Ok: Boolean;
  begin
    SetLength(Px, Len);
    SetLength(Py, Len);
    M := 0;
    Sty := -1;
    for I := 0 to Len - 1 do
      if NumOf(CellAt(I), Y) then
      begin
        if Sty < 0 then Sty := CellAt(I).Style;
        Px[M] := I;
        Py[M] := Y;
        Inc(M);
      end;
    if M = 0 then Exit;
    if M = 1 then
    begin
      { 1 つの値：加算は増分で進め、乗算はその値のまま（Excel と同じ） }
      for I := 0 to Len - 1 do
        if AOpt.SeriesType = stGrowth then PutNum(I, Py[0], Sty)
        else PutNum(I, CsFillRound(Py[0] + AOpt.Step * (I - Px[0])), Sty);
      Exit;
    end;
    Ok := True;
    if AOpt.SeriesType = stGrowth then
      for I := 0 to M - 1 do
        if Py[I] <= 0 then Ok := False else Py[I] := System.Ln(Py[I]);
    if not Ok then Exit;
    Mx := 0; My := 0;
    for I := 0 to M - 1 do begin Mx := Mx + Px[I]; My := My + Py[I]; end;
    Mx := Mx / M; My := My / M;
    Sxx := 0; Sxy := 0;
    for I := 0 to M - 1 do
    begin
      Sxx := Sxx + Sqr(Px[I] - Mx);
      Sxy := Sxy + (Px[I] - Mx) * (Py[I] - My);
    end;
    B := Sxy / Sxx;
    A := My - B * Mx;
    for I := 0 to Len - 1 do
      if AOpt.SeriesType = stGrowth then PutNum(I, CsFillRound(Exp(A + B * I)), Sty)
      else PutNum(I, CsFillRound(A + B * I), Sty);
  end;

begin
  Result := False;
  Rg := ARange;
  CheckRange(Rg);
  if AOpt.ByRows then
  begin
    Lines := Rg.Row2 - Rg.Row1 + 1;
    Len := Rg.Col2 - Rg.Col1 + 1;
  end
  else
  begin
    Lines := Rg.Col2 - Rg.Col1 + 1;
    Len := Rg.Row2 - Rg.Row1 + 1;
  end;
  IStep := Round(AOpt.Step);
  Done := False;
  { 加算・乗算・日付は、どこかの行（列）の始まりが数のときだけ（どれも数でなければ、何もしない） }
  if (AOpt.SeriesType <> stAutoFill) and not AOpt.Trend then
  begin
    Any := False;
    for Ln := 0 to Lines - 1 do
      if NumOf(CellAt(0), V) then Any := True;
    if not Any then Exit;
  end;
  BeginOp;
  try
    for Ln := 0 to Lines - 1 do
    begin
      if AOpt.SeriesType = stAutoFill then
      begin
        { オートフィル：最後の値までを元にして、残りへ伸ばす（フィルハンドルと同じ） }
        if Len < 2 then Continue;
        Last := -1;
        for K := 0 to Len - 1 do
          if CellAt(K).Kind <> ckEmpty then Last := K;
        if (Last < 0) or (Last = Len - 1) then Continue;
        if AOpt.ByRows then
          Done := AutoFill(CsRange(Rg.Col1, Rg.Row1 + Ln, Rg.Col1 + Last, Rg.Row1 + Ln), CsRange(Rg.Col1, Rg.Row1 + Ln, Rg.Col2, Rg.Row1 + Ln)) or Done
        else
          Done := AutoFill(CsRange(Rg.Col1 + Ln, Rg.Row1, Rg.Col1 + Ln, Rg.Row1 + Last), CsRange(Rg.Col1 + Ln, Rg.Row1, Rg.Col1 + Ln, Rg.Row2)) or Done;
        Continue;
      end;
      if AOpt.Trend and (AOpt.SeriesType in [stLinear, stGrowth]) then
      begin
        if Len >= 2 then TrendLine;
        Continue;
      end;
      X := CellAt(0);
      if not NumOf(X, V0) then
      begin
        { 始まりが数でない行（列）は、残りを空にする（Excel と同じ） }
        if Len >= 2 then
        begin
          At(1, C, R);
          if AOpt.ByRows then ClearContents(CsRange(C, R, Rg.Col2, R)) else ClearContents(CsRange(C, R, C, Rg.Row2));
          Done := True;
        end;
        Continue;
      end;
      St := X.Style;
      Up := ValAt(1) >= V0;
      N := Len;
      if Len = 1 then
      begin
        { 1 つのセル：停止値があれば、シートの終わりまでの間で停止値まで伸ばす。進まない（同じ値）なら何もしない }
        if not AOpt.HasStop or (ValAt(1) = V0) then Continue;
        if AOpt.ByRows then N := ColCount - Rg.Col1 else N := RowCount - Rg.Row1;
      end;
      if Passed(V0) then Continue;
      Cur := V0;
      for K := 1 to N - 1 do
      begin
        if (AOpt.SeriesType = stDate) and (AOpt.DateUnit = duWeekday) then
        begin
          Cur := AddWeekdays(Cur, IStep);
          V := Cur;
        end
        else V := ValAt(K);
        if Passed(V) then Break;
        PutNum(K, V, St);
      end;
    end;
  finally
    EndOp;
  end;
  if Done then Changed(dcCells, CsAllRange);
  Result := Done;
end;
