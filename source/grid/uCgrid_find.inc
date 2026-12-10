{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgrid の一部（{$I} で取り込む）：検索行・検索と置換・CSV・列の幅の自動調整（設計書 11 章・12 章・9.5・9.6）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  検索行（設計書 11.1）  ===================== }

procedure TCgrid.ShowFilterEdit(ACol: Integer);
var
  R: TRect;
  DC: Integer;
begin
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  EnsureFilterArrays(DC + 1);
  if FFilterEdit = nil then
  begin
    FFilterEdit := TCedit.Create(Self);
    FFilterEdit.Parent := Self;
    FFilterEdit.BorderStyle := bsNone;
    FFilterEdit.Visible := False;
    FFilterEdit.OnKeyDown := @FilterEditKeyDown;
    FFilterEdit.OnExit := @FilterEditExit;
    FFilterEdit.OnChange := @FilterEditChange;
  end;
  R := CellRect(ACol, 1);
  FFilterEditCol := DC;
  FFilterEdit.OnChange := nil;
  FFilterEdit.SetBounds(R.Left + 1, R.Top + 1, R.Right - R.Left - 1, R.Bottom - R.Top - 1);
  FFilterEdit.Text := FFilterTexts[DC];
  FFilterEdit.OnChange := @FilterEditChange;
  FFilterEdit.Visible := True;
  FFilterEdit.SetFocus;
  FFilterEdit.SelectAll;
end;

procedure TCgrid.HideFilterEdit(ACommit: Boolean);
var
  DC: Integer;
  T: string;
begin
  if (FFilterEdit = nil) or not FFilterEdit.Visible or FEditHiding then Exit;
  FEditHiding := True;
  try
    DC := FFilterEditCol;
    T := FFilterEdit.Text;
    FFilterEdit.Visible := False;
    FFilterEditCol := -1;
    if ACommit and (DC >= 0) then
    begin
      EnsureFilterArrays(DC + 1);
      if FFilterTexts[DC] <> T then
      begin
        FFilterTexts[DC] := T;
        DataChanged(-1);
      end;
    end;
  finally
    FEditHiding := False;
  end;
  if Visible and CanFocus and not (csDestroying in ComponentState) then
    try SetFocus; except end;
end;

procedure TCgrid.FilterEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  NextCol: Integer;
begin
  case Key of
    VK_RETURN:
      begin
        HideFilterEdit(True);
        Key := 0;
      end;
    VK_ESCAPE:
      begin
        HideFilterEdit(False);
        Key := 0;
      end;
    VK_TAB:
      begin
        NextCol := GridColOf(FFilterEditCol) + 1;
        if ssShift in Shift then NextCol := GridColOf(FFilterEditCol) - 1;
        HideFilterEdit(True);
        if (NextCol >= FixedCols) and (NextCol < ColCount) then ShowFilterEdit(NextCol);
        Key := 0;
      end;
  end;
end;

procedure TCgrid.FilterEditExit(Sender: TObject);
begin
  HideFilterEdit(True);
end;

procedure TCgrid.FilterEditChange(Sender: TObject);
begin
  if FFilterDelay <= 0 then Exit;
  if FFilterTimer = nil then
  begin
    FFilterTimer := TTimer.Create(Self);
    FFilterTimer.Enabled := False;
    FFilterTimer.OnTimer := @FilterTimerTick;
  end;
  FFilterTimer.Enabled := False;
  FFilterTimer.Interval := FFilterDelay;
  FFilterTimer.Enabled := True;
end;

procedure TCgrid.FilterTimerTick(Sender: TObject);
var
  DC: Integer;
begin
  FFilterTimer.Enabled := False;
  DC := FFilterEditCol;
  if (FFilterEdit = nil) or not FFilterEdit.Visible or (DC < 0) then Exit;
  EnsureFilterArrays(DC + 1);
  if FFilterTexts[DC] <> FFilterEdit.Text then
  begin
    FFilterTexts[DC] := FFilterEdit.Text;
    DataChanged(-1);
  end;
end;

{ =====================  検索・置換（設計書 11.4・11.5）  ===================== }

function TCgrid.SearchableCol(ADataCol: Integer): Boolean;
var
  Cl: TCgridColumn;
begin
  Cl := ColumnOf(ADataCol);
  Result := (Cl = nil) or (Cl.Searchable and Cl.Visible);     // 表示していない列は、探さない・置換しない
end;

{ 1 つのセルの文字が、探すものに合うか（設計書 11.4）。
  ANeedle は、大文字小文字を区別しないときは、小文字にそろえてあること }
function CgMatchText(const T, ANeedle: string; AOptions: TCgFindOptions; ARe: TObject): Boolean;
begin
  if ARe <> nil then
  begin
    Result := CgRegexHit(TRegExpr(ARe), T);          // 正規表現：空のセルは、合わない（正規表現の部品が、空の文字列を調べられない）
    Exit;
  end;
  Result := False;
  if T = '' then Exit;
  if foMatchCase in AOptions then
  begin
    if foWholeCell in AOptions then Result := T = ANeedle
    else Result := Pos(ANeedle, T) > 0;
  end
  else
  begin
    if foWholeCell in AOptions then Result := CgEqualFold(ANeedle, T)      // 小文字にした文字列を作らない
    else Result := CgContainsFold(ANeedle, T);
  end;
end;

{ このデータ列の値が変わると、並べ方・絞り込みの結果が変わるか }
function TCgrid.ColAffectsView(ADataCol: Integer): Boolean;
var
  I: Integer;
begin
  Result := Assigned(FOnFilter);
  if Result then Exit;
  for I := 0 to High(FSorts) do
    if FSorts[I].Col = ADataCol then begin Result := True; Exit; end;
  if (ADataCol < Length(FFilterTexts)) and (Trim(FFilterTexts[ADataCol]) <> '') then Result := True;
end;

function TCgrid.FindFrom(const AText: string; AOptions: TCgFindOptions;
  AStartCol, AStartRow: Integer; AForward: Boolean): Boolean;
var
  Needle: string;
  NR, I, GC, SI, SGC, Step, DR, DC, TargetRow: Integer;
  AllRows, InDisplay, CurCol: Boolean;
  Re: TRegExpr;
  GMap: array of Integer;     // 画面の列 → 探すデータ列（探さない列は -1）。最初に 1 回だけ作る
  Rw: TStringArray;
  T: string;
begin
  Result := False;
  if AText = '' then Exit;
  Needle := AText;
  if not (foMatchCase in AOptions) then Needle := CgFold(Needle);
  Re := nil;
  if foRegExp in AOptions then
    Re := CgMakeRegex(AText, foMatchCase in AOptions, foWholeCell in AOptions);   // 書き方が正しくなければ ERegExpr
  try
  AllRows := foAllRows in AOptions;
  InDisplay := foInDisplay in AOptions;
  CurCol := foCurrentColumn in AOptions;
  if AllRows then NR := FRowCount else NR := FViewCount;
  if NR = 0 then Exit;
  SetLength(GMap, ColCount);
  for GC := 0 to ColCount - 1 do
  begin
    DC := DataColOf(GC);
    if (DC >= 0) and SearchableCol(DC) then GMap[GC] := DC else GMap[GC] := -1;
  end;
  { 今の位置（並びの中の位置・画面の列） }
  if AStartRow < FixedRows then
  begin
    if AForward then begin SI := 0; SGC := FixedCols - 1; end
    else begin SI := NR - 1; SGC := ColCount; end;
  end
  else
  begin
    if AllRows then SI := DataRowOf(AStartRow) else SI := AStartRow - FixedRows;
    SGC := AStartCol;
  end;
  if (SI < 0) or (SI >= NR) then Exit;
  if AForward then Step := 1 else Step := -1;
  I := SI;
  GC := SGC + Step;
  while (I >= 0) and (I < NR) do
  begin
    while (GC >= FixedCols) and (GC < ColCount) do
    begin
      DC := GMap[GC];
      if (DC >= 0) and ((not CurCol) or (GC = AStartCol)) then
      begin
        if AllRows then DR := I else DR := FView[I];
        if InDisplay then T := CgDisplayText(DR, DC)
        else
        begin
          Rw := FRows[DR];
          if DC < Length(Rw) then T := Rw[DC] else T := '';
        end;
        if CgMatchText(T, Needle, AOptions, Re) then
        begin
          TargetRow := GridRowOf(DR);
          if TargetRow >= FixedRows then
          begin
            Col := GC;
            Row := TargetRow;
          end;
          if Assigned(FOnFound) then FOnFound(Self, DR, GC);
          Result := True;
          Exit;
        end;
      end;
      Inc(GC, Step);
    end;
    if AForward then GC := FixedCols else GC := ColCount - 1;
    Inc(I, Step);
  end;
  finally
    Re.Free;
  end;
end;

function TCgrid.Find(const AText: string; AOptions: TCgFindOptions;
  AStartCol, AStartRow: Integer): Boolean;
begin
  FFindText := AText;
  FFindOpts := AOptions;
  FFindValid := AText <> '';
  Result := FindFrom(AText, AOptions, AStartCol, AStartRow, True);
end;

function TCgrid.FindNext: Boolean;
begin
  Result := FFindValid and FindFrom(FFindText, FFindOpts, Col, Row, True);
end;

function TCgrid.FindPrev: Boolean;
begin
  Result := FFindValid and FindFrom(FFindText, FFindOpts, Col, Row, False);
end;

function TCgrid.CountMatches(const AText: string; AOptions: TCgFindOptions): Int64;
var
  Needle, T: string;
  NR, I, DC, DR, CurDC, NC: Integer;
  Re: TRegExpr;
  Rw: TStringArray;
  SDC: array of Boolean;      // 探すデータ列。最初に 1 回だけ作る
  AllRows, InDisplay: Boolean;
begin
  Result := 0;
  if AText = '' then Exit;
  Needle := AText;
  if not (foMatchCase in AOptions) then Needle := CgFold(Needle);
  Re := nil;
  if foRegExp in AOptions then
    Re := CgMakeRegex(AText, foMatchCase in AOptions, foWholeCell in AOptions);
  try
    AllRows := foAllRows in AOptions;
    InDisplay := foInDisplay in AOptions;
    if AllRows then NR := FRowCount else NR := FViewCount;
    CurDC := DataColOf(Col);
    NC := DataColCount;
    SetLength(SDC, NC);
    for DC := 0 to NC - 1 do
      SDC[DC] := SearchableCol(DC) and ((not (foCurrentColumn in AOptions)) or (DC = CurDC));
    for I := 0 to NR - 1 do
    begin
      if AllRows then DR := I else DR := FView[I];
      Rw := FRows[DR];
      for DC := 0 to NC - 1 do
      begin
        if not SDC[DC] then Continue;
        if InDisplay then T := CgDisplayText(DR, DC)
        else if DC < Length(Rw) then T := Rw[DC]
        else T := '';
        if CgMatchText(T, Needle, AOptions, Re) then Inc(Result);
      end;
    end;
  finally
    Re.Free;
  end;
end;

function TCgrid.ReplaceAll(const AFind, ARepl: string; AOptions: TCgFindOptions): Int64;
var
  FoldFind, V, NewV: string;
  NR, I, DC, DR, CurDC: Integer;
  Hit: Boolean;
  Cl: TCgridColumn;
  Flags: TReplaceFlags;
  ColDT: TCeDataType;
  Re: TRegExpr;
  SDC: array of Boolean;      // 置換するデータ列。最初に 1 回だけ作る
  NeedRB: Boolean;            // 置換した列が、並べ方・絞り込みに関係するか
begin
  Result := 0;
  if AFind = '' then Exit;
  NeedRB := False;
  FoldFind := CgFold(AFind);
  Re := nil;
  if foRegExp in AOptions then
    Re := CgMakeRegex(AFind, foMatchCase in AOptions, foWholeCell in AOptions);   // 書き方が正しくなければ ERegExpr
  if foAllRows in AOptions then NR := FRowCount else NR := FViewCount;
  CurDC := DataColOf(Self.Col);
  Flags := [rfReplaceAll];
  if not (foMatchCase in AOptions) then Include(Flags, rfIgnoreCase);
  SetLength(SDC, DataColCount);
  for DC := 0 to DataColCount - 1 do
    SDC[DC] := SearchableCol(DC) and ((not (foCurrentColumn in AOptions)) or (DC = CurDC));
  BeginUpdate;
  try
    for I := 0 to NR - 1 do
    begin
      if foAllRows in AOptions then DR := I else DR := FView[I];
      for DC := 0 to Min(DataColCount, Length(FRows[DR])) - 1 do
      begin
        if not SDC[DC] then Continue;
        V := FRows[DR][DC];
        if V = '' then Continue;
        if Re <> nil then
        begin
          { 正規表現：置換文字列では、$1・$2 … が、かっこの中身になる（$& は合った全体） }
          Hit := CgRegexHit(Re, V);
          if Hit then NewV := UTF16ToUTF8(Re.Replace(UTF8ToUTF16(V), UTF8ToUTF16(ARepl), True));
        end
        else if foWholeCell in AOptions then
        begin
          if foMatchCase in AOptions then Hit := V = AFind else Hit := CgEqualFold(FoldFind, V);
          NewV := ARepl;
        end
        else
        begin
          if foMatchCase in AOptions then Hit := Pos(AFind, V) > 0
          else Hit := CgContainsFold(FoldFind, V);       // 小文字にした文字列を作らない
          if Hit then NewV := StringReplace(V, AFind, ARepl, Flags);
        end;
        if not Hit or (NewV = V) then Continue;
        Cl := ColumnOf(DC);
        ColDT := dtText;
        if Cl <> nil then ColDT := Cl.DataType;
        if (ColDT <> dtText) and not CeIsValid(ColDT, NewV) then Continue;   // 正しくない値には置換しない
        FRows[DR][DC] := NewV;
        if FChangeProcs <> nil then NotifyChange(gcRowChanged, FIds[DR]);
        Inc(Result);
        if not NeedRB then NeedRB := ColAffectsView(DC);
      end;
    end;
    { 並べ方・絞り込みに関係する列が変わったときだけ、表示の並びを作り直す。
      行の高さを内容に合わせているとき（AutoRowHeight）も、従来どおり作り直す }
    if (Result > 0) and (NeedRB or FAutoRowHeight) then FDirty := True;
  finally
    Re.Free;
    EndUpdate;
  end;
  if Assigned(FOnReplaced) then FOnReplaced(Self, Result);
end;

{ =====================  CSV（設計書 12章）  ===================== }

type
  { 書き出し用の、まとめて書く入れ物 }
  TCgOutBuf = class
  private
    FStream: TStream;
    FBuf: array of Byte;
    FLen: Integer;
  public
    constructor Create(AStream: TStream);
    procedure Add(const S: string);
    procedure Flush;
  end;

constructor TCgOutBuf.Create(AStream: TStream);
begin
  inherited Create;
  FStream := AStream;
  SetLength(FBuf, 1 shl 16);
end;

procedure TCgOutBuf.Add(const S: string);
var
  L: Integer;
begin
  L := Length(S);
  if L = 0 then Exit;
  if FLen + L > Length(FBuf) then
  begin
    Flush;
    if L > Length(FBuf) then
    begin
      FStream.WriteBuffer(S[1], L);
      Exit;
    end;
  end;
  Move(S[1], FBuf[FLen], L);
  Inc(FLen, L);
end;

procedure TCgOutBuf.Flush;
begin
  if FLen > 0 then FStream.WriteBuffer(FBuf[0], FLen);
  FLen := 0;
end;

function TCgrid.CsvQuote(const S: string): string;
var
  I: Integer;
  Need: Boolean;
begin
  Need := False;
  for I := 1 to Length(S) do
    if S[I] in [',', '"', #13, #10] then begin Need := True; Break; end;
  if Need then Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else Result := S;
end;

procedure TCgrid.SaveToCsv(const AFileName: string; AHeader: Boolean; ADisplay: Boolean;
  AViewOnly: Boolean);
var
  FS: TFileStream;
  Out: TCgOutBuf;
  N, I, J, DR, NR: Integer;
  V: string;
  E: TCgEff;
begin
  N := DataColCount;
  FS := TFileStream.Create(AFileName, fmCreate);
  try
    Out := TCgOutBuf.Create(FS);
    try
      Out.Add(#$EF#$BB#$BF);
      if AHeader then
      begin
        for J := 0 to N - 1 do
        begin
          if J > 0 then Out.Add(',');
          Out.Add(CsvQuote(HeaderCaption(J)));
        end;
        Out.Add(#13#10);
      end;
      if AViewOnly then NR := FViewCount else NR := FRowCount;
      for I := 0 to NR - 1 do
      begin
        if AViewOnly then DR := FView[I] else DR := I;
        for J := 0 to N - 1 do
        begin
          if J > 0 then Out.Add(',');
          V := CgValueAt(DR, J);
          if ADisplay and (V <> '') then
          begin
            E := CgEffective(DR, J);
            V := TextOf(DR, J, E);
          end;
          Out.Add(CsvQuote(V));
        end;
        Out.Add(#13#10);
      end;
      Out.Flush;
    finally
      Out.Free;
    end;
  finally
    FS.Free;
  end;
end;

{ 読み込んだ項目を、列のデータ型・入力の種類で、値の形にする（設計書 12.3） }
function TCgrid.ConvertCsvField(ADataCol: Integer; const S: string): string;
var
  Cl: TCgridColumn;
  RT: TCeDataType;
  P: Integer;
  A, B, Code: string;
  Clr: TColor;

  function Conv(ADT: TCeDataType; const T: string): string;
  var
    PV: string;
  begin
    Result := T;
    if (T = '') or (ADT = dtText) then Exit;
    if CeIsValid(ADT, T) then Exit;
    if CeParse(ADT, T, PV, Cl.Format) then Result := PV;
  end;

begin
  Result := S;
  if S = '' then Exit;
  Cl := ColumnOf(ADataCol);
  if Cl = nil then Exit;
  if Cl.InputKind = ikComboBox then
  begin
    if CgItemsHasCode(Cl.Items, S) then Exit;
    if CgItemsCodeOfDisplay(Cl.Items, S, Code) then Result := Code;
  end
  else if CgRangeType(Cl.InputKind, RT) then
  begin
    P := Pos('~', S);
    if P = 0 then Result := Conv(RT, S)
    else
    begin
      A := Copy(S, 1, P - 1);
      B := Copy(S, P + 1, MaxInt);
      Result := Conv(RT, A) + '~' + Conv(RT, B);
    end;
  end
  else if Cl.InputKind = ikColor then
  begin
    if CgTryStrToColor(S, Clr) then Result := CgColorToStr(Clr);
  end
  else if Cl.DataType <> dtText then
    Result := Conv(Cl.DataType, S);
end;

procedure TCgrid.LoadFromCsv(const AFileName: string; AHeader: Boolean);
var
  FS: TFileStream;
  S: string;
  P, E, St: PChar;
  Flds: TStringArray;
  NF, MaxN, N, I, J, Cnt: Integer;
  RowA, HeaderRow: TStringArray;
  NewRows: array of TStringArray;
  Fld: string;
  HaveHeader: Boolean;
  NeedConv: array of Boolean;

  procedure AddField(const AValue: string);
  begin
    if NF >= Length(Flds) then SetLength(Flds, Max(16, Length(Flds) * 2));
    Flds[NF] := AValue;
    Inc(NF);
  end;

begin
  { 先にファイルを全部読む。開けないときは、例外をそのまま出して、グリッドは変えない }
  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(S, FS.Size);
    if Length(S) > 0 then FS.ReadBuffer(S[1], Length(S));
  finally
    FS.Free;
  end;
  if (Length(S) >= 3) and (S[1] = #$EF) and (S[2] = #$BB) and (S[3] = #$BF) then
    Delete(S, 1, 3);
  if (Length(S) > 0) and (FindInvalidUTF8Codepoint(PChar(S), Length(S)) >= 0) then
    S := CP932ToUTF8(S);

  NewRows := nil;
  Flds := nil;
  RowA := nil;
  Cnt := 0;
  MaxN := 0;
  HaveHeader := False;
  P := PChar(S);
  E := P + Length(S);
  while P < E do
  begin
    if (P^ = #13) or (P^ = #10) then
    begin
      if (P^ = #13) and (P + 1 < E) and ((P + 1)^ = #10) then Inc(P);
      Inc(P);
      Continue;
    end;
    NF := 0;
    repeat
      if (P < E) and (P^ = '"') then
      begin
        Inc(P);
        Fld := '';
        St := P;
        while True do
        begin
          while (P < E) and (P^ <> '"') do Inc(P);
          if P > St then
          begin
            I := Length(Fld);
            SetLength(Fld, I + (P - St));
            Move(St^, Fld[I + 1], P - St);
          end;
          if P >= E then Break;
          if (P + 1 < E) and ((P + 1)^ = '"') then
          begin
            Fld := Fld + '"';
            Inc(P, 2);
            St := P;
          end
          else
          begin
            Inc(P);
            Break;
          end;
        end;
        while (P < E) and not (P^ in [',', #13, #10]) do Inc(P);
      end
      else
      begin
        St := P;
        while (P < E) and not (P^ in [',', #13, #10]) do Inc(P);
        SetString(Fld, St, P - St);
      end;
      AddField(Fld);
      if (P < E) and (P^ = ',') then
      begin
        Inc(P);
        if P >= E then begin AddField(''); Break; end;
      end
      else
        Break;
    until False;
    if (P < E) and (P^ = #13) then Inc(P);
    if (P < E) and (P^ = #10) then Inc(P);
    SetLength(RowA, NF);
    for I := 0 to NF - 1 do RowA[I] := Flds[I];
    if NF > MaxN then MaxN := NF;
    if AHeader and not HaveHeader then
    begin
      HeaderRow := RowA;
      HaveHeader := True;
    end
    else
    begin
      if Cnt >= Length(NewRows) then SetLength(NewRows, Max(1024, Length(NewRows) * 2));
      NewRows[Cnt] := RowA;
      Inc(Cnt);
    end;
    RowA := nil;
  end;

  BeginUpdate;
  try
    { 列：Columns があれば数は変えない。なければ、いちばん多い項目の数で作る }
    if Columns.Enabled then N := Columns.Count
    else
    begin
      N := MaxN;
      if N > 0 then ColCount := FixedCols + N else N := DataColCount;
      if HaveHeader then
      begin
        EnsureHeaderArrays(N);
        for J := 0 to N - 1 do
          if J < Length(HeaderRow) then FHeaderText[J] := HeaderRow[J] else FHeaderText[J] := '';
      end;
    end;
    SetLength(NeedConv, N);
    for J := 0 to N - 1 do
      NeedConv[J] := (ColumnOf(J) <> nil) and ((ColumnOf(J).DataType <> dtText) or
        (ColumnOf(J).InputKind in [ikComboBox, ikColor, ikDateRange, ikTimeRange, ikDateTimeRange]));
    { 全部の行を入れ替える。部品（TCgDBLink など）には「全部消した」として知らせる（設計書 7.4） }
    if FChangeProcs <> nil then NotifyChange(gcCleared, 0);
    FCellStyles.Clear;
    FStyleMapValid := False;
    FIds := nil;
    SetLength(FIds, Cnt);
    for I := 0 to Cnt - 1 do
    begin
      RowA := NewRows[I];
      if Length(RowA) <> N then SetLength(RowA, N);
      for J := 0 to N - 1 do
        if NeedConv[J] then RowA[J] := ConvertCsvField(J, RowA[J]);
      NewRows[I] := RowA;
      FIds[I] := FNextId;
      Inc(FNextId);
    end;
    SetLength(NewRows, Cnt);
    FRows := NewRows;
    NewRows := nil;
    FRowCount := Cnt;
    FDirty := True;
  finally
    EndUpdate;
  end;
  StyleMapRebuild;
  if FAutoFitOnLoad then AutoFitCols;
end;

{ =====================  列の幅の自動調整・入れ替え・表示／非表示（設計書 9.5・9.6）  ===================== }

{ 文字列の中で、いちばん幅の広い行の幅（改行を含む値のため） }
function CgWidestLine(ACanvas: TCanvas; const S: string): Integer;
var
  P, Q: Integer;
  Line: string;
begin
  if (Pos(#10, S) = 0) and (Pos(#13, S) = 0) then
  begin
    Result := ACanvas.TextWidth(S);
    Exit;
  end;
  Result := 0;
  P := 1;
  while P <= Length(S) + 1 do
  begin
    Q := P;
    while (Q <= Length(S)) and not (S[Q] in [#10, #13]) do Inc(Q);
    Line := Copy(S, P, Q - P);
    Result := Max(Result, ACanvas.TextWidth(Line));
    if (Q <= Length(S)) and (S[Q] = #13) and (Q < Length(S)) and (S[Q + 1] = #10) then Inc(Q);
    P := Q + 1;
  end;
end;

procedure TCgrid.SetAutoFitMaxWidth(AValue: Integer);
begin
  if AValue < 20 then AValue := 20;
  FAutoFitMaxWidth := AValue;
end;

function TCgrid.AutoFitCol(ACol: Integer): Integer;
var
  DC, I, Lim, DR, W, HW: Integer;
  B: TBitmap;
  Cv: TCanvas;
  E: TCgEff;
  T: string;
  CurStyle: TFontStyles;
begin
  Result := -1;
  DC := DataColOf(ACol);
  if (DC < 0) or ColHidden(ACol) then Exit;
  B := TBitmap.Create;
  try
    B.SetSize(8, 8);
    Cv := B.Canvas;
    { 見出し：文字の幅と、並べ替えの印の分 }
    Cv.Font.Assign(TitleFont);
    HW := 0;
    if FShowHeader then
      HW := CgWidestLine(Cv, HeaderCaption(DC)) + ZScale(16);
    { 見える行の値（先頭から AutoFitRows 行まで） }
    Cv.Font.Assign(Font);
    CurStyle := Cv.Font.Style;
    Lim := FViewCount;
    if (FAutoFitRows > 0) and (Lim > FAutoFitRows) then Lim := FAutoFitRows;
    W := 0;
    for I := 0 to Lim - 1 do
    begin
      DR := FView[I];
      E := CgEffective(DR, DC);
      T := TextOf(DR, DC, E);
      if T = '' then Continue;
      if E.Style <> CurStyle then
      begin
        Cv.Font.Style := E.Style;
        CurStyle := E.Style;
      end;
      W := Max(W, CgWidestLine(Cv, T));
    end;
    W := Max(W, HW) + 2 * CgPad + 2;
  finally
    B.Free;
  end;
  Result := Min(Max(W, 20), ZScale(FAutoFitMaxWidth));
  if ColWidths[ACol] <> Result then ColWidths[ACol] := Result;
end;

procedure TCgrid.AutoFitCols;
var
  I: Integer;
  Saved: Boolean;
begin
  Saved := FSettingHeights;
  FSettingHeights := True;               // 列ごとに行の高さを直さず、最後に1回だけ直す
  try
    for I := FixedCols to ColCount - 1 do AutoFitCol(I);
  finally
    FSettingHeights := Saved;
  end;
  if FAutoRowHeight and not FSettingHeights then ApplyRowHeights;
  Invalidate;
end;

function TCgrid.CanChangeColumns: Boolean;
begin
  Result := True;
end;

{ データの列 ADF を、ADT の位置へ移す（Columns の Index を ADF から ADT にしたときと同じ並びにする）。
  データ・見た目の設定・並べ替え・絞り込みの、列の番号を入れ替える }
procedure TCgrid.ApplyColMove(ADF, ADT: Integer);
var
  N, I, J: Integer;
  P, NewOf: array of Integer;
  RowA, Tmp: TStringArray;
  TmpBad: array of Boolean;
begin
  N := DataColCount;
  if (ADF = ADT) or (ADF < 0) or (ADT < 0) or (ADF >= N) or (ADT >= N) then Exit;
  { P[新しい位置] = 前の位置 }
  SetLength(P, N);
  SetLength(NewOf, N);
  J := 0;
  for I := 0 to N - 1 do
    if I <> ADF then
    begin
      P[J] := I;
      Inc(J);
    end;
  for I := N - 1 downto ADT + 1 do P[I] := P[I - 1];
  P[ADT] := ADF;
  for I := 0 to N - 1 do NewOf[P[I]] := I;
  HideFilterEdit(False);
  SetLength(Tmp, N);
  for I := 0 to FRowCount - 1 do
  begin
    RowA := FRows[I];
    if Length(RowA) < N then SetLength(RowA, N);
    for J := 0 to N - 1 do Tmp[J] := RowA[P[J]];
    for J := 0 to N - 1 do RowA[J] := Tmp[J];
    FRows[I] := RowA;
  end;
  for I := 0 to FCellStyles.Count - 1 do
    if FCellStyles[I].FCol < N then FCellStyles[I].FCol := NewOf[FCellStyles[I].FCol];
  FStyleMapValid := False;
  for I := 0 to High(FSorts) do
    if FSorts[I].Col < N then FSorts[I].Col := NewOf[FSorts[I].Col];
  EnsureFilterArrays(N);
  SetLength(TmpBad, N);
  for J := 0 to N - 1 do
  begin
    Tmp[J] := FFilterTexts[P[J]];
    TmpBad[J] := FFilterBad[P[J]];
  end;
  for J := 0 to N - 1 do
  begin
    FFilterTexts[J] := Tmp[J];
    FFilterBad[J] := TmpBad[J];
  end;
  FFindValid := False;
  Invalidate;
end;

{ LCL は、列の部品の並びを変える「前」に、これを呼ぶ。今の Columns の並びで、動かす列と行き先を読める }
procedure TCgrid.ColRowMoved(IsColumn: Boolean; FromIndex, ToIndex: Integer);
begin
  if IsColumn and Columns.Enabled and not FInsertingCol then
    ApplyColMove(DataColOf(FromIndex), DataColOf(ToIndex));
  inherited ColRowMoved(IsColumn, FromIndex, ToIndex);
end;

procedure TCgrid.HeaderClick(IsColumn: Boolean; index: Integer);
begin
  inherited HeaderClick(IsColumn, index);
  { 列の入れ替えを許すときは、ドラッグしなかったクリックを、並べ替えとして扱う }
  if IsColumn and FAllowColMove and FShowHeader and (index >= FixedCols) then
    SortCycle(index, GetKeyState(VK_SHIFT) < 0);
end;

procedure TCgrid.SetAllowColMove(AValue: Boolean);
begin
  if FAllowColMove = AValue then Exit;
  FAllowColMove := AValue;
  if csDesigning in ComponentState then Exit;
  if AValue then Options := Options + [goColMoving]
  else Options := Options - [goColMoving];
end;

function TCgrid.MoveCol(AFromCol, AToCol: Integer): Boolean;
var
  DF, DT: Integer;
begin
  Result := False;
  if not Columns.Enabled then Exit;
  if not CanChangeColumns then Exit;
  DF := DataColOf(AFromCol);
  DT := DataColOf(AToCol);
  if (DF < 0) or (DT < 0) then Exit;
  if DF = DT then
  begin
    Result := True;
    Exit;
  end;
  Columns[DF].Index := DT;          // LCL が ColRowMoved を呼び、データの列も入れ替わる
  Result := True;
end;

procedure TCgrid.ShowAllCols;
var
  I: Integer;
begin
  if not Columns.Enabled then Exit;
  for I := 0 to Columns.Count - 1 do Columns[I].Visible := True;
end;

procedure TCgrid.DblClick;
var
  P: TPoint;
  C: TGridCoord;
  R: TRect;
begin
  if FAllowAutoFit and not (csDesigning in ComponentState) then
  begin
    P := ScreenToClient(Mouse.CursorPos);
    C := MouseCoord(P.X, P.Y);
    if (C.X >= 0) and (C.Y >= 0) and (C.Y < FixedRows) then
    begin
      R := CellRect(C.X, C.Y);
      if Abs(P.X - R.Right) <= 4 then
      begin
        AutoFitCol(C.X);                  // 列の右の境目をダブルクリック
        Exit;
      end
      else if (Abs(P.X - R.Left) <= 4) and (C.X > FixedCols) then
      begin
        AutoFitCol(C.X - 1);
        Exit;
      end;
    end;
  end;
  inherited DblClick;
end;

{ 見出しを右クリックしたときの、列のメニュー }
procedure TCgrid.ShowColumnMenu(AGridCol: Integer);
var
  I, VisCnt: Integer;
  M, Sub: TMenuItem;
  Cap: string;
begin
  FColMenuCol := AGridCol;
  if FColMenu = nil then FColMenu := TPopupMenu.Create(Self);
  FColMenu.Items.Clear;
  M := TMenuItem.Create(FColMenu);
  M.Caption := '列の幅を合わせる';
  M.Tag := -1;
  M.Enabled := DataColOf(AGridCol) >= 0;
  M.OnClick := @ColMenuClick;
  FColMenu.Items.Add(M);
  M := TMenuItem.Create(FColMenu);
  M.Caption := 'すべての列の幅を合わせる';
  M.Tag := -2;
  M.OnClick := @ColMenuClick;
  FColMenu.Items.Add(M);
  if Columns.Enabled then
  begin
    M := TMenuItem.Create(FColMenu);
    M.Caption := '-';
    FColMenu.Items.Add(M);
    { 列の表示／非表示は、サブメニューにまとめる（列が多くても、メニューが縦に長くならない） }
    Sub := TMenuItem.Create(FColMenu);
    Sub.Caption := '列の表示／非表示';
    FColMenu.Items.Add(Sub);
    VisCnt := 0;
    for I := 0 to Columns.Count - 1 do
      if Columns[I].Visible then Inc(VisCnt);
    for I := 0 to Columns.Count - 1 do
    begin
      Cap := HeaderCaption(I);
      if Cap = '' then Cap := '(' + IntToStr(I + 1) + ')';
      M := TMenuItem.Create(FColMenu);
      M.Caption := Cap;
      M.Tag := I;
      M.Checked := Columns[I].Visible;
      M.Enabled := not (Columns[I].Visible and (VisCnt <= 1));     // 最後の1列は、隠せない
      M.OnClick := @ColMenuClick;
      Sub.Add(M);
    end;
    M := TMenuItem.Create(FColMenu);
    M.Caption := '-';
    Sub.Add(M);
    M := TMenuItem.Create(FColMenu);
    M.Caption := 'すべての列を表示する';
    M.Tag := -3;
    M.OnClick := @ColMenuClick;
    Sub.Add(M);
  end;
  FColMenu.PopUp(Mouse.CursorPos.X, Mouse.CursorPos.Y);
end;

procedure TCgrid.ColMenuClick(Sender: TObject);
var
  Code: Integer;
begin
  Code := (Sender as TMenuItem).Tag;
  case Code of
    -1: if FColMenuCol >= FixedCols then AutoFitCol(FColMenuCol);
    -2: AutoFitCols;
    -3: ShowAllCols;
  else
    if (Code >= 0) and (Code < Columns.Count) then
      Columns[Code].Visible := not Columns[Code].Visible;
  end;
end;
