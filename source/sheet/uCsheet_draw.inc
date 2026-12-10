{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  描画・入力（設計書 5.2〜5.4・6.2） }

{ =====================  描画（設計書 5.2〜5.4）  ===================== }

procedure TCsheet.DrawAllRows;
begin
  FInvalPending := False;
  PaintSheet(Canvas);
end;

function TCsheet.IsNum(const ACell: TCsCell): Boolean;
begin
  Result := (ResultKind(ACell) = ckNumber);
end;

{ 表示のもとになる種類（数式は、計算結果の種類。結果がなければ、数式のまま） }
function TCsheet.ResultKind(const ACell: TCsCell): TCsKind;
begin
  Result := ACell.Kind;
  if (Result = ckFormula) and (ACell.CKind <> ckEmpty) then Result := ACell.CKind;
end;

function TCsheet.FontHeightOf(const AStyle: TCsStyle): Integer;
var
  H: Integer;
begin
  if AStyle.FontSize > 0 then H := Round(AStyle.FontSize * Font.PixelsPerInch / 72)
  else if Font.Height <> 0 then H := Abs(Font.Height)
  else H := MulDiv(9, Font.PixelsPerInch, 72);
  Result := -Max(1, Round(H * FZoom / 100));
end;

{ キャンバスのフォントを、書式のものにする（色は、部品の Font の色に戻す）。
  今のフォントと同じなら、作り直さない：フォントを作り直してキャンバスに選ぶのは、OS の中で 1 回 30µs ほどかかり、
  セルごとに作り直すと、描く時間の半分ほどを占めていた（取説 12.2） }
procedure TCsheet.SetupFont(ACanvas: TCanvas; const AStyle: TCsStyle);
var
  F: TFontStyles;
  Nm: string;
  H: Integer;
  Cf: TFont;
begin
  F := [];
  if AStyle.Bold then Include(F, fsBold);
  if AStyle.Italic then Include(F, fsItalic);
  if AStyle.Underline <> ulNone then Include(F, fsUnderline);
  if AStyle.Strike then Include(F, fsStrikeOut);
  if AStyle.FontName <> '' then Nm := AStyle.FontName else Nm := Font.Name;
  H := FontHeightOf(AStyle);
  Cf := ACanvas.Font;
  if (Cf.Height = H) and (Cf.Style = F) and (Cf.Orientation = 0) and (Cf.Name = Nm) and (Cf.CharSet = Font.CharSet) and
     (Cf.Quality = Font.Quality) and (Cf.Pitch = Font.Pitch) then
  begin
    Cf.Color := Font.Color;          // 色を変えても、フォントは作り直さない
    Exit;
  end;
  ACanvas.Font := Font;
  ACanvas.Font.Name := Nm;
  ACanvas.Font.Height := H;
  ACanvas.Font.Style := F;
end;

{ 段階 F9：リッチテキストの並びのフォント（上付き・下付きは小さく） }
procedure TCsheet.RichFontOn(ACanvas: TCanvas; const S: TCsStyle; const R: TCsRichRun; ABase: TColor);
var
  RS: TCsStyle;
begin
  RS := CsRichRunStyle(S, R);
  SetupFont(ACanvas, RS);
  if RS.FontScript <> fvNormal then ACanvas.Font.Height := Min(-1, Round(ACanvas.Font.Height * 0.65));
  if R.HasFont and (R.Color <> CsClDefault) then ACanvas.Font.Color := R.Color else ACanvas.Font.Color := ABase;
end;

{ 段階 F9 の残し：リッチテキストを行に並べる。改行（#10）で行を変え、AWrap なら AWidth で折り返す
  （空白の後と、全角などの 1 文字ごとで切れる。1 語が幅より長ければ、文字ごとに切る） }
function TCsheet.RichLayout(ACanvas: TCanvas; const S: TCsStyle; const T: string; const Rr: TCsRichRuns; AWidth: Integer;
  AWrap: Boolean; ABase: TColor): TCsRichLines;
var
  RAsc, RDes: array of Integer;
  Asc0, Des0, I, P, L, N, W: Integer;
  TM: TLCLTextMetric;
  Seg, Tok: string;
  Cur: TCsRichLine;

  procedure NewLine;
  begin
    Cur := Default(TCsRichLine);
    Cur.Asc := Asc0;
    Cur.Des := Des0;
  end;

  procedure EndLine;
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
    NewLine;
  end;

  procedure Put(ARun: Integer; const AText: string; AW: Integer);
  var
    K: Integer;
  begin
    K := Length(Cur.Pieces);
    if (K > 0) and (Cur.Pieces[K - 1].Run = ARun) then
    begin
      Cur.Pieces[K - 1].Text := Cur.Pieces[K - 1].Text + AText;
      Inc(Cur.Pieces[K - 1].W, AW);
    end
    else
    begin
      SetLength(Cur.Pieces, K + 1);
      Cur.Pieces[K].Run := ARun;
      Cur.Pieces[K].Text := AText;
      Cur.Pieces[K].W := AW;
    end;
    Inc(Cur.W, AW);
    Cur.Asc := Max(Cur.Asc, RAsc[ARun]);
    Cur.Des := Max(Cur.Des, RDes[ARun]);
  end;

  { 1 つのかたまり（語・空白・1 文字）を置く。フォントは並び ARun のもの }
  procedure Token(ARun: Integer; const AText: string);
  var
    TW, Q, M: Integer;
    Ch: string;
  begin
    TW := ACanvas.TextWidth(AText);
    if AWrap and (Cur.W + TW > AWidth) and (Length(Cur.Pieces) > 0) then
    begin
      if AText = ' ' then begin EndLine; Exit; end;      // 行の終わりの空白は、次の行へ持ち越さない
      EndLine;
    end;
    if AWrap and (TW > AWidth) and (UTF8Length(AText) > 1) then
    begin
      { 長い語は、文字ごとに }
      Q := 1;
      while Q <= Length(AText) do
      begin
        M := UTF8CodepointSize(@AText[Q]);
        Ch := System.Copy(AText, Q, M);
        TW := ACanvas.TextWidth(Ch);
        if (Cur.W + TW > AWidth) and (Length(Cur.Pieces) > 0) then EndLine;
        Put(ARun, Ch, TW);
        Inc(Q, M);
      end;
      Exit;
    end;
    Put(ARun, AText, TW);
  end;

begin
  Result := nil;
  SetupFont(ACanvas, S);
  ACanvas.GetTextMetrics(TM);
  Asc0 := TM.Ascender;
  Des0 := TM.Descender;
  SetLength(RAsc, Length(Rr));
  SetLength(RDes, Length(Rr));
  for I := 0 to High(Rr) do
  begin
    RichFontOn(ACanvas, S, Rr[I], ABase);
    ACanvas.GetTextMetrics(TM);
    RAsc[I] := TM.Ascender;
    RDes[I] := TM.Descender;
  end;
  NewLine;
  for I := 0 to High(Rr) do
  begin
    Seg := CsRichSlice(T, Rr[I].Start, Rr[I].Len);
    if Seg = '' then Continue;
    RichFontOn(ACanvas, S, Rr[I], ABase);
    P := 1;
    L := Length(Seg);
    Tok := '';
    while P <= L do
    begin
      N := UTF8CodepointSize(@Seg[P]);
      if Seg[P] = #13 then begin Inc(P); Continue; end;
      if Seg[P] = #10 then
      begin
        if Tok <> '' then begin Token(I, Tok); Tok := ''; end;
        EndLine;
      end
      else if (Seg[P] = ' ') or (N > 1) then
      begin
        if Tok <> '' then begin Token(I, Tok); Tok := ''; end;
        Token(I, System.Copy(Seg, P, N));
      end
      else Tok := Tok + Seg[P];
      Inc(P, N);
    end;
    if Tok <> '' then Token(I, Tok);
  end;
  EndLine;
  { 行の終わりの空白は、幅に数えない（配置のため） }
  for I := 0 to High(Result) do
  begin
    N := Length(Result[I].Pieces);
    if N = 0 then Continue;
    P := N - 1;
    while (Result[I].Pieces[P].Text <> '') and (Result[I].Pieces[P].Text[Length(Result[I].Pieces[P].Text)] = ' ') do
    begin
      RichFontOn(ACanvas, S, Rr[Result[I].Pieces[P].Run], ABase);
      W := ACanvas.TextWidth(' ');
      Dec(Result[I].W, W);
      Dec(Result[I].Pieces[P].W, W);
      System.Delete(Result[I].Pieces[P].Text, Length(Result[I].Pieces[P].Text), 1);
    end;
  end;
  SetupFont(ACanvas, S);
  ACanvas.Font.Color := ABase;
end;

{ 並べた行を描く（行ごとに基準の線をそろえる）。Tr は余白を除いた枠 }
procedure TCsheet.PaintRichLines(ACanvas: TCanvas; const S: TCsStyle; const Rr: TCsRichRuns; const Lines: TCsRichLines;
  const Tr: TRect; HA: TCsHAlign; ABase: TColor);
var
  I, J, H, X, Y, Y0, Asc0: Integer;
  TM: TLCLTextMetric;
begin
  SetupFont(ACanvas, S);
  ACanvas.GetTextMetrics(TM);
  Asc0 := TM.Ascender;
  H := 0;
  for I := 0 to High(Lines) do Inc(H, Lines[I].Asc + Lines[I].Des);
  case S.VAlign of
    vaTop: Y0 := Tr.Top;
    vaMiddle: Y0 := (Tr.Top + Tr.Bottom - H) div 2;
  else
    Y0 := Tr.Bottom - H;
  end;
  for I := 0 to High(Lines) do
  begin
    case HA of
      haRight: X := Tr.Right - Lines[I].W;
      haCenter: X := (Tr.Left + Tr.Right - Lines[I].W) div 2;
    else
      X := Tr.Left;
    end;
    for J := 0 to High(Lines[I].Pieces) do
      with Lines[I].Pieces[J] do
      begin
        RichFontOn(ACanvas, S, Rr[Run], ABase);
        ACanvas.GetTextMetrics(TM);
        Y := Y0 + Lines[I].Asc - TM.Ascender;
        case CsRichRunStyle(S, Rr[Run]).FontScript of
          fvSuperscript: Dec(Y, Asc0 div 3);
          fvSubscript: Inc(Y, Asc0 div 5);
        end;
        if Text <> '' then ACanvas.TextOut(X, Y, Text);
        Inc(X, W);
      end;
    Inc(Y0, Lines[I].Asc + Lines[I].Des);
  end;
  SetupFont(ACanvas, S);
  ACanvas.Font.Color := ABase;
end;

function TCsheet.DrawColor(ACol, ARow: Integer): TColor;
var
  S: TCsStyle;
begin
  if FData.CondCount > 0 then S := FData.CondStyleAt(ACol, ARow) else S := StyleAt(ACol, ARow);     // 段階 F5
  Result := DrawColorOf(ACol, ARow, S);
end;

{ DrawColor の中身（書式は、求めたものを渡す。描くときに、書式を何度も求めないため） }
function TCsheet.DrawColorOf(ACol, ARow: Integer; const S: TCsStyle): TColor;
var
  C: TCsCell;
  FC: TColor;
begin
  Result := S.FontColor;
  if Result = clDefault then
  begin
    Result := Font.Color;
    if Result = clDefault then Result := clWindowText;
  end;
  { 表示形式の色は、[Red] のような [ ] の中だけ。[ がなければ、文字にし直さない }
  if (Pos('[', S.NumFormat) > 0) and FData.Cells.TryGetValue(Key(ACol, ARow), C) and (C.Kind in [ckNumber, ckText]) then
  begin
    CsCellTextC(C, S, FC);
    if FC <> clNone then Result := FC;
  end;
end;

function TCsheet.DrawText(ACol, ARow: Integer): string;
var
  C: TCsCell;
  W, N: Integer;
begin
  Result := CellTextOf(ACol, ARow);
  if not FData.Cells.TryGetValue(Key(ACol, ARow), C) or not IsNum(C) then Exit;
  SetupFont(Canvas, FData.Styles[C.Style]);
  W := inherited ColWidths[ACol + 1] - Px(6);
  if (Result = '#####') or (Canvas.TextWidth(Result) > W) then
  begin
    N := Canvas.TextWidth('#');
    Result := StringOfChar('#', Max(1, W div Max(1, N)));
  end;
end;

procedure TCsheet.PaintSheet(ACanvas: TCanvas);
type
  TPane = record
    C1, C2, R1, R2: Integer;     // LCL の番号
    Clip: TRect;
  end;
var
  Panes: array[0..3] of TPane;
  NP, I, C, R, FC, FR: Integer;
  HX, HY, FX, FY: Integer;
  XL, XR: array of Integer;      // LCL の列の左・右（画面）
  BackC: TColor;
  Sel: TCsRange;
  Rc: TRect;
  THVal, THH: Integer;           // 文字の高さ THVal と、それを測ったフォント（THName・THH・THF）
  THF: TFontStyles;
  THName: string;
  Fonts: array of record Nm: string; H, F: Integer; end;   // この描画で出会ったフォント（FontNo）
  NFonts: Integer;

  procedure AddPane(AC1, AC2, AR1, AR2, AL, AT, ARt, AB: Integer);
  begin
    if (AC2 < AC1) or (AR2 < AR1) or (ARt <= AL) or (AB <= AT) then Exit;
    Panes[NP].C1 := AC1; Panes[NP].C2 := AC2;
    Panes[NP].R1 := AR1; Panes[NP].R2 := AR2;
    Panes[NP].Clip := Rect(AL, AT, ARt, AB);
    Inc(NP);
  end;

  procedure ClipTo(const AR: TRect);
  begin
    ACanvas.ClipRect := AR;
    ACanvas.Clipping := True;
  end;

  procedure NoClip;
  begin
    ACanvas.Clipping := False;
  end;

  function FillAt(ACol, ARow: Integer): TColor;      // セルの塗り（シートの番号）
  begin
    if FData.CondCount > 0 then Result := FData.CondStyleAt(ACol, ARow).FillColor      // 段階 F5
    else Result := FData.Styles[StyleIdAt(ACol, ARow)].FillColor;
  end;

  { 背景と目盛りの線。OS の塗りは 1 回 3µs ほどかかるので、セルごとには塗らない：
    1. この部分の全体を背景の色で 1 回塗り、目盛りの線を、列・行ごとに 1 本ずつ通して引く
    2. 結合の中の、塗りのないセルは、背景で塗り直し、結合の右・下の端にだけ線を引き直す
    3. 塗りのあるセルだけ、上から塗る（線も隠れる） }
  procedure PaintBack(const P: TPane);
  var
    C, R, I, C1, C2, R1, R2: Integer;
    Rc, Ra: TRect;
    Fill: TColor;
  begin
    Ra := CellRect(P.C1, P.R1);
    Rc := CellRect(P.C2, P.R2);
    Ra.Right := Rc.Right;
    Ra.Bottom := Rc.Bottom;
    ACanvas.Brush.Color := BackC;
    ACanvas.FillRect(Ra);
    if FData.ShowGridLines then
    begin
      ACanvas.Brush.Color := FGridLineColor;
      for C := P.C1 to P.C2 do
        if inherited ColWidths[C] > 0 then
        begin
          Rc := CellRect(C, P.R1);
          ACanvas.FillRect(Rc.Right - 1, Ra.Top, Rc.Right, Ra.Bottom);
        end;
      for R := P.R1 to P.R2 do
        if inherited RowHeights[R] > 0 then
        begin
          Rc := CellRect(P.C1, R);
          ACanvas.FillRect(Ra.Left, Rc.Bottom - 1, Ra.Right, Rc.Bottom);
        end;
      for I := 0 to FData.MergeCount - 1 do
      begin
        C1 := Max(FData.Merges[I].Col1 + 1, P.C1); C2 := Min(FData.Merges[I].Col2 + 1, P.C2);
        R1 := Max(FData.Merges[I].Row1 + 1, P.R1); R2 := Min(FData.Merges[I].Row2 + 1, P.R2);
        for R := R1 to R2 do
          for C := C1 to C2 do
          begin
            Rc := CellRect(C, R);
            if (Rc.Right <= Rc.Left) or (Rc.Bottom <= Rc.Top) or (FillAt(C - 1, R - 1) <> clNone) then Continue;
            ACanvas.Brush.Color := BackC;
            ACanvas.FillRect(Rc);
            ACanvas.Brush.Color := FGridLineColor;
            if C - 1 >= FData.Merges[I].Col2 then ACanvas.FillRect(Rc.Right - 1, Rc.Top, Rc.Right, Rc.Bottom);
            if R - 1 >= FData.Merges[I].Row2 then ACanvas.FillRect(Rc.Left, Rc.Bottom - 1, Rc.Right, Rc.Bottom);
          end;
      end;
    end;
    for R := P.R1 to P.R2 do
    begin
      if inherited RowHeights[R] <= 0 then Continue;
      for C := P.C1 to P.C2 do
      begin
        if inherited ColWidths[C] <= 0 then Continue;
        Inc(FPainted);
        Fill := FillAt(C - 1, R - 1);
        if Fill = clNone then Continue;
        ACanvas.Brush.Color := Fill;
        ACanvas.FillRect(CellRect(C, R));
      end;
    end;
  end;

  { 段階 F9：回転した文字（0〜90 は左回り、91〜180 は右回り、255 は縦書き）。はみ出さずに、セルの中に描く }
  procedure PaintRotated(const P: TPane; const S: TCsStyle; T: string; const Rc: TRect; const ACell: TCsCell);
  var
    HA: TCsHAlign;
    Tr, Bx: TRect;
    A, Sn, Cs, W, H, BW, BH, MinX, MinY: Double;
    Pad, Ox, Oy: Integer;
    Fl: Cardinal;
    V, Ch: string;
    I: Integer;
  begin
    HA := S.HAlign;
    if HA in [haFill, haJustify, haCenterContinuous, haDistributed] then HA := haLeft;
    if HA = haGeneral then
      case ResultKind(ACell) of
        ckNumber: HA := haRight;
        ckBool, ckError: HA := haCenter;
      else
        HA := haLeft;
      end;
    Pad := Px(3);
    Tr := Rc;
    InflateRect(Tr, -Pad, -1);
    if not IntersectRect(Bx, Rc, P.Clip) then Exit;
    ClipTo(Bx);
    if S.Rotation = 255 then
    begin
      { 縦書き：1 文字ずつ、縦に並べる }
      V := '';
      I := 1;
      while I <= Length(T) do
      begin
        Ch := System.Copy(T, I, UTF8CodepointSize(@T[I]));
        Inc(I, Max(1, Length(Ch)));
        if Ch = #10 then Continue;
        if V <> '' then V := V + #10;
        V := V + Ch;
      end;
      Fl := DT_NOPREFIX;
      case HA of
        haRight: Fl := Fl or DT_RIGHT;
        haCenter: Fl := Fl or DT_CENTER;
      end;
      Bx := Tr;
      LCLIntf.DrawText(ACanvas.Handle, PChar(V), Length(V), Bx, Fl or DT_CALCRECT);
      H := Bx.Bottom - Bx.Top;
      if H < Tr.Bottom - Tr.Top then
        case S.VAlign of
          vaMiddle: Inc(Tr.Top, Round((Tr.Bottom - Tr.Top - H) / 2));
          vaBottom: Tr.Top := Tr.Bottom - Round(H);
        end;
      LCLIntf.DrawText(ACanvas.Handle, PChar(V), Length(V), Tr, Fl);
      ACanvas.Brush.Style := bsSolid;
      Exit;
    end;
    T := StringReplace(T, #10, ' ', [rfReplaceAll]);
    if S.Rotation <= 90 then A := S.Rotation else A := 90 - S.Rotation;
    Sn := Sin(A * Pi / 180);
    Cs := Cos(A * Pi / 180);
    W := ACanvas.TextWidth(T);
    H := ACanvas.TextHeight(T);
    { 回した文字の囲み（画面の y は下向き：(x, y) → (x cos + y sin, -x sin + y cos)） }
    MinX := Min(Min(0, W * Cs), Min(H * Sn, W * Cs + H * Sn));
    MinY := Min(Min(0, -W * Sn), Min(H * Cs, -W * Sn + H * Cs));
    BW := Abs(W * Cs) + Abs(H * Sn);
    BH := Abs(W * Sn) + Abs(H * Cs);
    case HA of
      haRight: Ox := Round(Tr.Right - BW);
      haCenter: Ox := Round((Tr.Left + Tr.Right - BW) / 2);
    else
      Ox := Tr.Left;
    end;
    case S.VAlign of
      vaTop: Oy := Tr.Top + Px(2);
      vaMiddle: Oy := Round((Tr.Top + Tr.Bottom - BH) / 2);
    else
      Oy := Round(Tr.Bottom - BH);
    end;
    ACanvas.Font.Orientation := Round(A * 10);
    ACanvas.TextOut(Round(Ox - MinX), Round(Oy - MinY), T);
    ACanvas.Font.Orientation := 0;
    ACanvas.Brush.Style := bsSolid;
  end;

  { 段階 F9：リッチテキストの並びのフォント（上付き・下付きは小さく） }
  procedure RichFont(const S: TCsStyle; const R: TCsRichRun; ABase: TColor);
  begin
    RichFontOn(ACanvas, S, R, ABase);
  end;

  { リッチテキストの幅（フォントは、終わりに元のセルの書式へ戻す） }
  function RichWidth(const S: TCsStyle; const T: string; const Rr: TCsRichRuns; ABase: TColor): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to High(Rr) do
    begin
      RichFont(S, Rr[I], ABase);
      Inc(Result, ACanvas.TextWidth(CsRichSlice(T, Rr[I].Start, Rr[I].Len)));
    end;
    SetupFont(ACanvas, S);
    ACanvas.Font.Color := ABase;
  end;

  { リッチテキストを、1 行で描く（並びの基準の線をそろえる）。Tr は、余白を除いた枠 }
  procedure PaintRich(const S: TCsStyle; const T: string; const Rr: TCsRichRuns; const Tr: TRect; HA: TCsHAlign;
    ABase: TColor);
  var
    I, W, X, Asc, Des, Base, Y, Top: Integer;
    TM: TLCLTextMetric;
    Seg: string;
    Asc0: Integer;
  begin
    W := 0;
    Asc := 0;
    Des := 0;
    SetupFont(ACanvas, S);
    ACanvas.GetTextMetrics(TM);
    Asc0 := TM.Ascender;
    for I := 0 to High(Rr) do
    begin
      RichFont(S, Rr[I], ABase);
      ACanvas.GetTextMetrics(TM);
      Asc := Max(Asc, TM.Ascender);
      Des := Max(Des, TM.Descender);
      Inc(W, ACanvas.TextWidth(CsRichSlice(T, Rr[I].Start, Rr[I].Len)));
    end;
    Asc := Max(Asc, Asc0);
    case HA of
      haRight: X := Tr.Right - W;
      haCenter: X := (Tr.Left + Tr.Right - W) div 2;
    else
      X := Tr.Left;
    end;
    case S.VAlign of
      vaTop: Top := Tr.Top;
      vaMiddle: Top := (Tr.Top + Tr.Bottom - (Asc + Des)) div 2;
    else
      Top := Tr.Bottom - (Asc + Des);
    end;
    Base := Top + Asc;
    for I := 0 to High(Rr) do
    begin
      Seg := CsRichSlice(T, Rr[I].Start, Rr[I].Len);
      if Seg = '' then Continue;
      RichFont(S, Rr[I], ABase);
      ACanvas.GetTextMetrics(TM);
      Y := Base - TM.Ascender;
      case CsRichRunStyle(S, Rr[I]).FontScript of
        fvSuperscript: Dec(Y, Asc0 div 3);
        fvSubscript: Inc(Y, Asc0 div 5);
      end;
      ACanvas.TextOut(X, Y, Seg);
      Inc(X, ACanvas.TextWidth(Seg));
    end;
    SetupFont(ACanvas, S);
    ACanvas.Font.Color := ABase;
  end;

  { 段階 F9：画像（セルの上）。切り抜きは、この部分 }
  procedure PaintImages(const P: TPane; ALayer: Integer);
  var
    K, I: Integer;
    Rc, Ref: TRect;
    Pic: TPicture;
    Pt: TPoint;
  begin
    if FData.ImageCount = 0 then Exit;
    Ref := CellRect(P.C1, P.R1);
    for K := 0 to FData.ImageCount - 1 do
    begin
      if Min(FData.Images[K].Layer, FData.ObjCount) <> ALayer then Continue;     // 重なりの順（G4）
      if not ImgRectFrom(K, P.C1, P.R1, Ref.TopLeft, Rc) then Continue;
      if (Rc.Right <= P.Clip.Left) or (Rc.Left >= P.Clip.Right) or (Rc.Bottom <= P.Clip.Top) or (Rc.Top >= P.Clip.Bottom) then Continue;
      Pic := ImgPic(FData.Images[K]);
      if (Pic <> nil) and (Pic.Graphic <> nil) and not Pic.Graphic.Empty then ACanvas.StretchDraw(Rc, Pic.Graphic)
      else
      begin
        ACanvas.Brush.Color := $00E0E0E0;
        ACanvas.FillRect(Rc);
        ACanvas.Pen.Color := $00808080;
        ACanvas.MoveTo(Rc.Left, Rc.Top); ACanvas.LineTo(Rc.Right, Rc.Bottom);
        ACanvas.MoveTo(Rc.Right, Rc.Top); ACanvas.LineTo(Rc.Left, Rc.Bottom);
      end;
      if K = GetSelImage then
      begin
        { 段階 F9 の残し：選んでいる画像の枠と取っ手 }
        ACanvas.Brush.Style := bsClear;
        ACanvas.Pen.Color := $00707070;
        ACanvas.Pen.Style := psSolid;
        ACanvas.Rectangle(Rc);
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.Color := clWhite;
        for I := 0 to 7 do
        begin
          Pt := CsImgHandlePt(Rc, I);
          ACanvas.Rectangle(Pt.X - 3, Pt.Y - 3, Pt.X + 4, Pt.Y + 4);
        end;
      end;
    end;
    if (FDrag = cdImage) and (ALayer = FData.ObjCount) then
    begin
      { 引いている間の位置（点線の枠） }
      ACanvas.Brush.Style := bsClear;
      ACanvas.Pen.Color := clBlack;
      ACanvas.Pen.Style := psDot;
      ACanvas.Rectangle(FImgR);
      ACanvas.Pen.Style := psSolid;
      ACanvas.Brush.Style := bsSolid;
    end;
    if Length(FImgPics) > FData.ImageCount + 16 then ImgCacheClear;
  end;

  { S1：浮かぶ物（画像の上に、重なりの順で）。切り抜きは、この部分。選んだ物の枠・取っ手は PaintObjSel }
  procedure PaintObjs(const P: TPane; AFrom, ATo: Integer);
  var
    K, I, Sit: Integer;
    Rc, Ref: TRect;
    Pt, S0, E0, T0: TPoint;
    SiteA: Double;
    Nm: string;
  begin
    if FData.ObjCount = 0 then Exit;
    Ref := CellRect(P.C1, P.R1);
    for K := AFrom to ATo do
    begin
      if not ObjRectFrom(K, P.C1, P.R1, Ref.TopLeft, Rc) then Continue;
      if (Rc.Right <= P.Clip.Left) or (Rc.Left >= P.Clip.Right) or (Rc.Bottom <= P.Clip.Top) or (Rc.Top >= P.Clip.Bottom) then Continue;
      PaintObjAt(ACanvas, K, Rc);
      if (K = GetSelObj) and FData.Objs[K].IsLineObj then
      begin
        { 線：始点と終点の丸い取っ手（くっつけている端は、緑） }
        if LinePxEnds(K, S0, E0) then
          for I := 0 to 1 do
          begin
            if I = 0 then Pt := S0 else Pt := E0;
            ACanvas.Pen.Color := $00707070;
            ACanvas.Pen.Style := psSolid;
            ACanvas.Brush.Style := bsSolid;
            if FData.Objs[K].GetEndLink(I, Nm, Sit) then ACanvas.Brush.Color := $0050C050 else ACanvas.Brush.Color := clWhite;
            ACanvas.Ellipse(Pt.X - 5, Pt.Y - 5, Pt.X + 6, Pt.Y + 6);
          end;
      end
      else if (K = GetSelObj) and not ((FDrag = cdObj) and (FImgHandle >= 8)) then
        PaintObjSel(ACanvas, K, Rc)
      else if IsObjSelected(K) then
      begin
        { 複数の選びの、主でない物：枠だけ }
        ACanvas.Brush.Style := bsClear;
        ACanvas.Pen.Color := $00707070;
        ACanvas.Pen.Style := psDash;
        ACanvas.Rectangle(Rc);
        ACanvas.Pen.Style := psSolid;
        ACanvas.Brush.Style := bsSolid;
      end;
    end;
    if (FDrag = cdObj) and (GetSelObj >= 0) and FData.Objs[GetSelObj].IsLineObj then
    begin
      { 線を引いている間：引いた先の線（点線）と、吸い付き先の接続点 }
      if LinePxEnds(GetSelObj, S0, E0) then
      begin
        if FLineSnapObj >= 0 then T0 := FLineSnapPt else T0 := FLineP;
        if FImgHandle = 0 then S0 := T0
        else if FImgHandle = 1 then E0 := T0
        else
        begin
          Inc(S0.X, FLineP.X - FImgPt0.X); Inc(S0.Y, FLineP.Y - FImgPt0.Y);
          Inc(E0.X, FLineP.X - FImgPt0.X); Inc(E0.Y, FLineP.Y - FImgPt0.Y);
        end;
        ACanvas.Pen.Color := clBlack;
        ACanvas.Pen.Style := psDot;
        ACanvas.MoveTo(S0.X, S0.Y);
        ACanvas.LineTo(E0.X, E0.Y);
        ACanvas.Pen.Style := psSolid;
        if FLineSnapObj >= 0 then
        begin
          ACanvas.Brush.Style := bsSolid;
          for I := 1 to FData.Objs[FLineSnapObj].SiteCount(FData.Objs[FLineSnapObj].Width * 0.75, FData.Objs[FLineSnapObj].Height * 0.75) do
            if SitePx(FLineSnapObj, I, Pt, SiteA) then
            begin
              ACanvas.Pen.Color := $00707070;
              if I = FLineSnapSite then ACanvas.Brush.Color := $0050C050 else ACanvas.Brush.Color := clWhite;
              ACanvas.Ellipse(Pt.X - 4, Pt.Y - 4, Pt.X + 5, Pt.Y + 5);
            end;
        end;
      end;
    end
    else if FDrag = cdObj then
    begin
      ACanvas.Brush.Style := bsClear;
      ACanvas.Pen.Color := clBlack;
      ACanvas.Pen.Style := psDot;
      ACanvas.Rectangle(FImgR);
      ACanvas.Pen.Style := psSolid;
      ACanvas.Brush.Style := bsSolid;
    end;
  end;

  { 段階 F5 の残し：アイコン 1 つ（自前の図形。ASz は、正方形の一辺） }
  procedure PaintIcon(AX, AY, ASz: Integer; ASet: TCsIconSet; AIdx: Integer);
  const
    cRed = TColor($3030E0); cYellow = TColor($00C0F8); cGreen = TColor($40B040); cGray = TColor($808080);
    cBlack = TColor($303030); cPink = TColor($A0A0F0); cLight = TColor($D8D8D8);
  var
    N, I, Cx, Cy, R2: Integer;
    Col: TColor;
    A, Ca, Sa, F: Double;
    Pts: array of TPoint;

    function Pt(X, Y: Double): TPoint;       // -0.5〜0.5 の向きの座標を、回して画面へ
    begin
      Result := Point(Cx + Round(ASz * (X * Ca + Y * Sa)), Cy + Round(ASz * (-X * Sa + Y * Ca)));
    end;

    procedure Disc(AColor: TColor; AR: Integer);
    begin
      ACanvas.Brush.Color := AColor;
      ACanvas.Pen.Color := AColor;
      ACanvas.Ellipse(Cx - AR, Cy - AR, Cx + AR + 1, Cy + AR + 1);
    end;

    procedure Stroke(AColor: TColor; X1, Y1, X2, Y2: Double);
    begin
      ACanvas.Pen.Color := AColor;
      ACanvas.Pen.Width := Max(1, ASz div 7);
      ACanvas.Line(Cx + Round(ASz * X1), Cy + Round(ASz * Y1), Cx + Round(ASz * X2), Cy + Round(ASz * Y2));
      ACanvas.Pen.Width := 1;
    end;

    procedure Mark(AKind: Integer; AColor: TColor);     // 0 = ×、1 = ！、2 = ✓
    begin
      case AKind of
        0: begin Stroke(AColor, -0.2, -0.2, 0.2, 0.2); Stroke(AColor, -0.2, 0.2, 0.2, -0.2); end;
        1: begin Stroke(AColor, 0, -0.28, 0, 0.08); Stroke(AColor, 0, 0.2, 0, 0.24); end;
      else
        begin Stroke(AColor, -0.22, 0, -0.06, 0.18); Stroke(AColor, -0.06, 0.18, 0.24, -0.18); end;
      end;
    end;

  begin
    N := CsIconCounts[ASet];
    Cx := AX + ASz div 2;
    Cy := AY + ASz div 2;
    R2 := ASz * 2 div 5;
    Ca := 1; Sa := 0;
    ACanvas.Pen.Style := psSolid;
    ACanvas.Brush.Style := bsSolid;
    case ASet of
      is3Arrows, is3ArrowsGray, is4Arrows, is4ArrowsGray, is5Arrows, is5ArrowsGray:
        begin
          { 下（-90°）から上（90°）へ。4 つは ±45°、5 つは 0° も }
          case N of
            3: A := -90 + 90 * AIdx;
            4: A := (-90 + 45 * AIdx) + Ord(AIdx >= 2) * 45;
          else
            A := -90 + 45 * AIdx;
          end;
          A := A * Pi / 180;
          Ca := Cos(A); Sa := Sin(A);
          if ASet in [is3ArrowsGray, is4ArrowsGray, is5ArrowsGray] then Col := cGray
          else if AIdx = 0 then Col := cRed
          else if AIdx = N - 1 then Col := cGreen
          else Col := cYellow;
          Pts := [Pt(-0.42, -0.12), Pt(0.04, -0.12), Pt(0.04, -0.36), Pt(0.44, 0), Pt(0.04, 0.36), Pt(0.04, 0.12), Pt(-0.42, 0.12)];
          ACanvas.Brush.Color := Col;
          ACanvas.Pen.Color := Col;
          ACanvas.Polygon(Pts);
        end;
      is3Flags:
        begin
          case AIdx of 0: Col := cRed; 1: Col := cYellow; else Col := cGreen; end;
          Stroke(cBlack, -0.3, -0.42, -0.3, 0.42);
          ACanvas.Brush.Color := Col;
          ACanvas.Pen.Color := Col;
          ACanvas.Polygon([Point(Cx - ASz * 3 div 10, Cy - ASz * 2 div 5), Point(Cx + ASz * 2 div 5, Cy - ASz div 6),
            Point(Cx - ASz * 3 div 10, Cy + ASz div 14)]);
        end;
      is3TrafficLights1, is3TrafficLights2, is4TrafficLights, is4RedToBlack:
        begin
          if ASet = is4TrafficLights then
            case AIdx of 0: Col := cBlack; 1: Col := cRed; 2: Col := cYellow; else Col := cGreen; end
          else if ASet = is4RedToBlack then
            case AIdx of 0: Col := cBlack; 1: Col := cGray; 2: Col := cPink; else Col := cRed; end
          else
            case AIdx of 0: Col := cRed; 1: Col := cYellow; else Col := cGreen; end;
          if ASet = is3TrafficLights2 then
          begin
            ACanvas.Brush.Color := cBlack;
            ACanvas.Pen.Color := cBlack;
            ACanvas.RoundRect(AX + 1, AY, AX + ASz - 1, AY + ASz, ASz div 3, ASz div 3);
            Disc(Col, R2 - Max(1, ASz div 10));
          end
          else Disc(Col, R2);
        end;
      is3Signs:
        case AIdx of
          0:
            begin
              ACanvas.Brush.Color := cRed; ACanvas.Pen.Color := cRed;
              ACanvas.Polygon([Point(Cx, Cy - R2), Point(Cx + R2, Cy), Point(Cx, Cy + R2), Point(Cx - R2, Cy)]);
            end;
          1:
            begin
              ACanvas.Brush.Color := cYellow; ACanvas.Pen.Color := cYellow;
              ACanvas.Polygon([Point(Cx, Cy - R2), Point(Cx + R2, Cy + R2 * 4 div 5), Point(Cx - R2, Cy + R2 * 4 div 5)]);
            end;
        else
          Disc(cGreen, R2);
        end;
      is3Symbols, is3Symbols2:
        begin
          case AIdx of 0: Col := cRed; 1: Col := cYellow; else Col := cGreen; end;
          if ASet = is3Symbols then
          begin
            Disc(Col, R2);
            Mark(AIdx, clWhite);
          end
          else Mark(AIdx, Col);
        end;
      is4Rating, is5Rating:
        begin
          { 4 本の棒。値の段の数だけ塗る（4 つの段は 1〜4 本、5 つの段は 0〜4 本） }
          if ASet = is4Rating then N := AIdx + 1 else N := AIdx;
          for I := 0 to 3 do
          begin
            if I < N then Col := TColor($C07030) else Col := cLight;
            ACanvas.Brush.Color := Col;
            ACanvas.Pen.Color := Col;
            ACanvas.Rectangle(AX + 1 + I * ASz div 4, AY + ASz - 1 - (I + 1) * (ASz - 2) div 4,
              AX + (I + 1) * ASz div 4, AY + ASz - 1);
          end;
        end;
      is5Quarters:
        begin
          ACanvas.Brush.Color := clWhite;
          ACanvas.Pen.Color := cGray;
          ACanvas.Ellipse(Cx - R2, Cy - R2, Cx + R2 + 1, Cy + R2 + 1);
          F := AIdx / 4;
          if F >= 1 then Disc(cGray, R2)
          else if F > 0 then
          begin
            SetLength(Pts, 26);
            Pts[0] := Point(Cx, Cy);
            for I := 0 to 24 do
            begin
              A := Pi / 2 - 2 * Pi * F * I / 24;
              Pts[I + 1] := Point(Cx + Round(R2 * Cos(A)), Cy - Round(R2 * Sin(A)));
            end;
            ACanvas.Brush.Color := cGray;
            ACanvas.Pen.Color := cGray;
            ACanvas.Polygon(Pts);
          end;
        end;
    end;
  end;

  { 段階 F5 の残し：データバー・アイコンを描き、文字の場所（ARc）を狭める。値を隠すなら False }
  function PaintVisual(const P: TPane; ACol, ARow: Integer; var ARc: TRect): Boolean;
  var
    V: TCsCondVisual;
    Tr, Br: TRect;
    W, Sz, M: Integer;
  begin
    Result := True;
    if not FData.CondVisualAt(ACol, ARow, V) then Exit;
    if not IntersectRect(Tr, ARc, P.Clip) then Exit;
    ClipTo(Tr);
    M := Max(1, Px(2));
    if V.HasBar then
    begin
      W := Round(V.BarLen * (ARc.Right - ARc.Left - 2 * M));
      if W > 0 then
      begin
        Br := Rect(ARc.Left + M, ARc.Top + M, ARc.Left + M + W, ARc.Bottom - M - 1);
        ACanvas.GradientFill(Br, TColor(V.BarColor), clWhite, gdHorizontal);
      end;
    end;
    if V.HasIcon then
    begin
      Sz := Min(ARc.Bottom - ARc.Top - 2 * M, Px(16));
      if Sz >= 4 then
      begin
        PaintIcon(ARc.Left + M + 1, (ARc.Top + ARc.Bottom - Sz) div 2, Sz, V.Icons, V.IconIndex);
        Inc(ARc.Left, Sz + M + 1);
      end;
      ACanvas.Pen.Color := clBlack;
    end;
    ACanvas.Brush.Style := bsClear;
    Result := not V.HideValue;
  end;

  { 1 つのセルの文字を、はみ出しも含めて描く。S は、そのセルの書式（条件付き書式を重ねたもの） }
  procedure PaintTextS(const P: TPane; ACol, ARow: Integer; const ACell: TCsCell; const S: TCsStyle);
  var
    T: string;
    Rc, Tr, Area: TRect;
    HA: TCsHAlign;
    W, Pad, K, X, TH, Ind, TW: Integer;
    Fl: Cardinal;
    Multi, Over, Shrunk, Merged: Boolean;
    Rr: TCsRichRuns;
  begin
    T := CellTextOf(ACol, ARow);
    if T = '' then Exit;
    SetupFont(ACanvas, S);
    ACanvas.Font.Color := DrawColorOf(ACol, ARow, S);
    ACanvas.Brush.Style := bsClear;
    Pad := Px(3);
    Merged := (FData.MergeCount > 0) and (FindMerge(ACol, ARow) >= 0);
    if Merged then Rc := MergedRectOf(ACol, ARow) else Rc := CellRect(ACol + 1, ARow + 1);
    if (FData.CondCount > 0) and (ACell.Kind in [ckNumber, ckFormula]) and not PaintVisual(P, ACol, ARow, Rc) then      // 段階 F5 の残し
    begin
      ACanvas.Brush.Style := bsSolid;
      Exit;
    end;
    if S.Rotation <> 0 then begin PaintRotated(P, S, T, Rc, ACell); Exit; end;      // 段階 F9
    Ind := 0;
    if S.Indent > 0 then Ind := S.Indent * 3 * ACanvas.TextWidth('0');
    Shrunk := False;
    if S.ShrinkToFit and not S.Wrap and (Pos(#10, T) = 0) then
    begin
      W := Rc.Right - Rc.Left - 2 * Pad - Ind;
      K := 0;
      while (ACanvas.TextWidth(T) > W) and (ACanvas.Font.Height < -1) and (K < 200) do
      begin
        ACanvas.Font.Height := ACanvas.Font.Height + 1;
        Inc(K);
        Shrunk := True;
      end;
    end;
    HA := S.HAlign;
    if HA in [haFill, haJustify, haCenterContinuous, haDistributed] then HA := haLeft;      // 持つだけ。左として描く
    if HA = haGeneral then
      case ResultKind(ACell) of
        ckNumber: HA := haRight;
        ckBool, ckError: HA := haCenter;
      else
        HA := haLeft;
      end;
    Multi := Pos(#10, T) > 0;
    { 段階 F9：リッチテキスト（折り返さない 1 行の文字だけ。ほかは、ふつうの文字として描く） }
    Rr := nil;
    if (ACell.Rich <> '') and (ACell.Kind = ckText) and not Shrunk and (T = CsRichCellText(ACell)) then
      Rr := FData.RichAt(ACol, ARow);
    if (Length(Rr) > 0) and not S.Wrap and not Multi then TW := RichWidth(S, T, Rr, ACanvas.Font.Color)
    else TW := ACanvas.TextWidth(T);
    Area := Rc;
    if IsNum(ACell) then
    begin
      W := Rc.Right - Rc.Left - 2 * Pad;
      if (T = '#####') or (TW > W) then
      begin
        T := StringOfChar('#', Max(1, W div Max(1, ACanvas.TextWidth('#'))));
        TW := ACanvas.TextWidth(T);
      end;
    end
    else if not S.Wrap and not Multi and not Shrunk and not Merged then
    begin
      W := TW + 2 * Pad + Ind - (Rc.Right - Rc.Left);
      Over := W > 0;
      if Over then
      begin
        if HA in [haLeft, haCenter] then
        begin
          K := ACol + 1;
          X := W;
          if HA = haCenter then X := (W + 1) div 2;
          while (X > 0) and (K < SheetColCount) and (CellKind(K, ARow) = ckEmpty) do
          begin
            Dec(X, inherited ColWidths[K + 1]);
            Inc(Area.Right, inherited ColWidths[K + 1]);
            Inc(K);
          end;
        end;
        if HA in [haRight, haCenter] then
        begin
          K := ACol - 1;
          X := W;
          if HA = haCenter then X := (W + 1) div 2;
          while (X > 0) and (K >= 0) and (CellKind(K, ARow) = ckEmpty) do
          begin
            Dec(X, inherited ColWidths[K + 1]);
            Dec(Area.Left, inherited ColWidths[K + 1]);
            Dec(K);
          end;
        end;
      end;
    end;
    { 切り抜きは、セル（とはみ出した所）と、この部分の両方の内側 }
    if not IntersectRect(Tr, Area, P.Clip) then Exit;
    ClipTo(Tr);
    Fl := DT_NOPREFIX;
    if S.Wrap then Fl := Fl or DT_WORDBREAK
    else if not Multi then Fl := Fl or DT_SINGLELINE;
    Tr := Rc;
    InflateRect(Tr, -Pad, 0);
    Dec(Tr.Bottom, 1);
    if HA = haLeft then Inc(Tr.Left, Ind) else if HA = haRight then Dec(Tr.Right, Ind);
    if HA = haLeft then Tr.Right := Max(Tr.Right, Area.Right - Pad)
    else if HA = haRight then Tr.Left := Min(Tr.Left, Area.Left + Pad)
    else if (HA = haCenter) and not S.Wrap then
    begin
      { 中央：セルの中央を基準に、両側へ同じだけ広げる }
      W := TW;
      X := (Rc.Left + Rc.Right) div 2;
      if not Multi and (W > Tr.Right - Tr.Left) then begin Tr.Left := X - W div 2 - 1; Tr.Right := Tr.Left + W + 2; end;
    end;
    if (Length(Rr) > 0) and (S.Wrap or Multi) then
    begin
      { 段階 F9 の残し：折り返し・改行のあるリッチテキスト }
      K := ACanvas.Font.Color;
      PaintRichLines(ACanvas, S, Rr, RichLayout(ACanvas, S, T, Rr, Tr.Right - Tr.Left, S.Wrap, K), Tr, HA, K);
      ACanvas.Brush.Style := bsSolid;
      Exit;
    end;
    if Length(Rr) > 0 then
    begin
      PaintRich(S, T, Rr, Tr, HA, ACanvas.Font.Color);
      ACanvas.Brush.Style := bsSolid;
      Exit;
    end;
    case HA of
      haRight: Fl := Fl or DT_RIGHT;
      haCenter: Fl := Fl or DT_CENTER;
    end;
    if (Fl and DT_SINGLELINE) <> 0 then
    begin
      { 1 行の文字は、位置を自分で求めて ExtTextOut で描く（DrawText の 1 行と同じ位置・同じ切り抜き。
        DrawText は 1 回 20µs ほど、ExtTextOut は 4µs ほど。取説 12.2） }
      case HA of
        haRight: X := Tr.Right - TW;
        haCenter: X := (Tr.Left + Tr.Right - TW) div 2;
      else
        X := Tr.Left;
      end;
      { 文字の高さは、フォント（名前・高さ・太字など）が同じあいだ同じ }
      if (ACanvas.Font.Height <> THH) or (ACanvas.Font.Style <> THF) or (ACanvas.Font.Name <> THName) then
      begin
        THH := ACanvas.Font.Height;
        THF := ACanvas.Font.Style;
        THName := ACanvas.Font.Name;
        THVal := ACanvas.TextHeight('0');
      end;
      TH := THVal;
      case S.VAlign of
        vaMiddle: K := (Tr.Top + Tr.Bottom - TH) div 2;
        vaBottom: K := Tr.Bottom - TH;
      else
        K := Tr.Top;
      end;
      LCLIntf.ExtTextOut(ACanvas.Handle, X, K, ETO_CLIPPED, @Tr, PChar(T), Length(T), nil);
      ACanvas.Brush.Style := bsSolid;
      Exit;
    end
    else
    begin
      Area := Tr;
      LCLIntf.DrawText(ACanvas.Handle, PChar(T), Length(T), Area, Fl or DT_CALCRECT);
      TH := Area.Bottom - Area.Top;
      if TH < Tr.Bottom - Tr.Top then
        case S.VAlign of
          vaMiddle: Inc(Tr.Top, (Tr.Bottom - Tr.Top - TH) div 2);
          vaBottom: Tr.Top := Tr.Bottom - TH;
        end;
    end;
    LCLIntf.DrawText(ACanvas.Handle, PChar(T), Length(T), Tr, Fl);
    ACanvas.Brush.Style := bsSolid;
  end;

  function StyleOfCell(ACol, ARow: Integer; const ACell: TCsCell): TCsStyle;
  begin
    if FData.CondCount > 0 then Result := FData.CondStyleAt(ACol, ARow) else Result := FData.Styles[ACell.Style];   // 段階 F5
  end;

  procedure PaintText(const P: TPane; ACol, ARow: Integer; const ACell: TCsCell);
  begin
    PaintTextS(P, ACol, ARow, ACell, StyleOfCell(ACol, ARow, ACell));
  end;

  { 書式のフォントの番号（この描画の中だけの番号。名前・高さ・太字などが同じなら、同じ番号） }
  function FontNo(const S: TCsStyle): Integer;
  var
    H, F: Integer;
    Nm: string;
  begin
    if S.FontName <> '' then Nm := S.FontName else Nm := Font.Name;
    H := FontHeightOf(S);
    F := Ord(S.Bold) or (Ord(S.Italic) shl 1) or (Ord(S.Underline <> ulNone) shl 2) or (Ord(S.Strike) shl 3);
    for Result := 0 to NFonts - 1 do
      if (Fonts[Result].H = H) and (Fonts[Result].F = F) and (Fonts[Result].Nm = Nm) then Exit;
    if NFonts >= Length(Fonts) then SetLength(Fonts, NFonts * 2 + 8);
    Fonts[NFonts].Nm := Nm;
    Fonts[NFonts].H := H;
    Fonts[NFonts].F := F;
    Result := NFonts;
    Inc(NFonts);
  end;

  { 見えているセルの文字。フォントの切り替えは、OS の中で 1 回 30µs ほどかかるので、
    見えているセルを一度集めて、同じフォントのものを続けて描く（文字どうしは重ならないので、描く順は見た目に関わらない） }
  procedure PaintTexts(const P: TPane);
  const
    Reach = 100;           // はみ出しを探す列の数
  type
    TQ = record
      C, R, F: Integer;
      X: TCsCell;
      S: TCsStyle;
    end;
  var
    C, R, I, J, NQ, F: Integer;
    X: TCsCell;
    Q: array of TQ;
    Cnt, Start: array of Integer;
    Ord_: array of Integer;
  begin
    NQ := 0;
    Q := nil;
    for R := P.R1 to P.R2 do
    begin
      if inherited RowHeights[R] = 0 then Continue;
      { 左の見えていない所で、はじめに出会う、空でないセル }
      for C := P.C1 - 1 downto Max(1, P.C1 - Reach) do
        if FData.Cells.TryGetValue(Key(C - 1, R - 1), X) and (X.Kind <> ckEmpty) then
        begin
          if (X.Kind = ckText) or (X.Kind = ckFormula) then PaintText(P, C - 1, R - 1, X);
          Break;
        end;
      for C := P.C1 to P.C2 do
        if (inherited ColWidths[C] > 0) and FData.Cells.TryGetValue(Key(C - 1, R - 1), X) and (X.Kind <> ckEmpty) then
        begin
          if NQ >= Length(Q) then SetLength(Q, NQ * 2 + 64);
          Q[NQ].C := C - 1;
          Q[NQ].R := R - 1;
          Q[NQ].X := X;
          Q[NQ].S := StyleOfCell(C - 1, R - 1, X);
          Q[NQ].F := FontNo(Q[NQ].S);
          Inc(NQ);
        end;
      for C := P.C2 + 1 to Min(ColCount - 1, P.C2 + Reach) do
        if FData.Cells.TryGetValue(Key(C - 1, R - 1), X) and (X.Kind <> ckEmpty) then
        begin
          if (X.Kind = ckText) or (X.Kind = ckFormula) then PaintText(P, C - 1, R - 1, X);
          Break;
        end;
    end;
    { フォントの番号ごとに並べる（数え上げ。同じフォントの中では、もとの順のまま） }
    SetLength(Cnt, NFonts + 1);
    for F := 0 to NFonts do Cnt[F] := 0;
    for I := 0 to NQ - 1 do Inc(Cnt[Q[I].F + 1]);
    SetLength(Start, NFonts + 1);
    Start[0] := 0;
    for F := 1 to NFonts do Start[F] := Start[F - 1] + Cnt[F];
    SetLength(Ord_, NQ);
    for I := 0 to NQ - 1 do
    begin
      Ord_[Start[Q[I].F]] := I;
      Inc(Start[Q[I].F]);
    end;
    for J := 0 to NQ - 1 do
      with Q[Ord_[J]] do PaintTextS(P, C, R, X, S);
    { 左上が、この部分の外にある結合 }
    for I := 0 to FData.MergeCount - 1 do
      with FData.Merges[I] do
        if (Col2 + 1 >= P.C1) and (Col1 + 1 <= P.C2) and (Row2 + 1 >= P.R1) and (Row1 + 1 <= P.R2) and
           ((Col1 + 1 < P.C1) or (Row1 + 1 < P.R1)) and FData.Cells.TryGetValue(Key(Col1, Row1), X) and (X.Kind <> ckEmpty) then
          PaintText(P, Col1, Row1, X);
    NoClip;
  end;

  { コメントのあるセルの右上に、赤い三角（段階 F3） }
  procedure PaintNotes(const P: TPane);
  var
    R, I, C, Sz: Integer;
    Rp: PCsCellRow;
    Rc: TRect;
  begin
    Sz := Max(4, 6 * FZoom div 100);
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := clRed;
    ACanvas.Pen.Color := clRed;
    ACanvas.Pen.Style := psSolid;
    ACanvas.Pen.Width := 1;
    for R := P.R1 to P.R2 do
    begin
      if inherited RowHeights[R] = 0 then Continue;
      Rp := FData.Cells.RowAt(R - 1);
      if Rp = nil then Continue;
      for I := FData.Cells.LowerCol(Rp, P.C1 - 1) to Rp^.N - 1 do
      begin
        C := Integer(Rp^.Items[I].Key mod CsMaxCols) + 1;
        if C > P.C2 then Break;
        if Rp^.Items[I].Value.Note = '' then Continue;
        if inherited ColWidths[C] = 0 then Continue;
        Rc := CellRect(C, R);
        ACanvas.Polygon([Point(Rc.Right - 2 - Sz, Rc.Top), Point(Rc.Right - 2, Rc.Top), Point(Rc.Right - 2, Rc.Top + Sz)]);
      end;
    end;
  end;

  procedure Line(AStyle: TCsLineStyle; AColor: TColor; X1, Y1, X2, Y2: Integer);
  var
    W, K, I, Len: Integer;
    Vert: Boolean;
    Pat: array of Integer;

    procedure Bar(A, B, ADelta, AThick: Integer);      // 線に沿って A〜B、直角の向きに ADelta から AThick
    begin
      if Vert then ACanvas.FillRect(X1 + ADelta, Y1 + A, X1 + ADelta + AThick, Y1 + B)
      else ACanvas.FillRect(X1 + A, Y1 + ADelta, X1 + B, Y1 + ADelta + AThick);
    end;

  begin
    Vert := X1 = X2;
    if Vert then Len := Y2 - Y1 else Len := X2 - X1;
    W := 1;
    case AStyle of
      lsMedium, lsMediumDashed, lsMediumDashDot, lsMediumDashDotDot, lsSlantDashDot: W := 2;
      lsThick: W := 3;
    end;
    W := Max(1, Round(W * FZoom / 100));
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := AColor;
    { 点線・破線は、「描く長さ・空ける長さ」の繰り返し（線の太さ W の倍数） }
    Pat := nil;
    case AStyle of
      lsDashed, lsMediumDashed: Pat := [4, 2];
      lsDotted: Pat := [1, 1];
      lsHair: Pat := [1, 2];
      lsDashDot, lsMediumDashDot, lsSlantDashDot: Pat := [4, 2, 1, 2];
      lsDashDotDot, lsMediumDashDotDot: Pat := [4, 2, 1, 2, 1, 2];
    end;
    if Pat <> nil then
    begin
      K := 0;
      I := 0;
      while K < Len do
      begin
        if I mod 2 = 0 then Bar(K, Min(Len, K + Pat[I mod Length(Pat)] * W), 0, W);
        Inc(K, Pat[I mod Length(Pat)] * W);
        Inc(I);
      end;
    end
    else if AStyle = lsDouble then
    begin
      Bar(0, Len, -W, W);
      Bar(0, Len, W, W);
    end
    else
      Bar(0, Len, -(W div 2), W);
  end;

  procedure PaintBorders(const P: TPane);
  var
    C, R, S, MI: Integer;
    Rc: TRect;
    M: TCsRange;
  begin
    for R := P.R1 to P.R2 do
      for C := P.C1 to P.C2 do
      begin
        S := StyleIdAt(C - 1, R - 1);
        if S = 0 then Continue;
        Rc := CellRect(C, R);
        if (Rc.Right <= Rc.Left) or (Rc.Bottom <= Rc.Top) then Continue;
        MI := -1;
        if FData.MergeCount > 0 then MI := FindMerge(C - 1, R - 1);
        if MI >= 0 then M := FData.Merges[MI] else M := CsRange(C - 1, R - 1, C - 1, R - 1);
        with FData.Styles[S] do
        begin
          if (Borders[0].Style <> lsNone) and (C - 1 <= M.Col1) then Line(Borders[0].Style, Borders[0].Color, Rc.Left - 1, Rc.Top - 1, Rc.Left - 1, Rc.Bottom);
          if (Borders[1].Style <> lsNone) and (R - 1 <= M.Row1) then Line(Borders[1].Style, Borders[1].Color, Rc.Left - 1, Rc.Top - 1, Rc.Right, Rc.Top - 1);
          if (Borders[2].Style <> lsNone) and (C - 1 >= M.Col2) then Line(Borders[2].Style, Borders[2].Color, Rc.Right - 1, Rc.Top - 1, Rc.Right - 1, Rc.Bottom);
          if (Borders[3].Style <> lsNone) and (R - 1 >= M.Row2) then Line(Borders[3].Style, Borders[3].Color, Rc.Left - 1, Rc.Bottom - 1, Rc.Right, Rc.Bottom - 1);
        end;
      end;
  end;

  { 選んでいる範囲（うすい重ね色と、外側の線） }
  procedure PaintSel(const P: TPane);
  const
    SelColor = $00467321;        // 緑（BGR）
  var
    C, R: Integer;
    A, Rc: TRect;
    Base: TColor;
    E: Integer;

    function Mix(A, B: TColor): TColor;
    begin
      A := ColorToRGB(A);
      B := ColorToRGB(B);
      Result := RGBToColor((Red(A) * 85 + Red(B) * 15) div 100, (Green(A) * 85 + Green(B) * 15) div 100,
        (Blue(A) * 85 + Blue(B) * 15) div 100);
    end;

  begin
    if (Sel.Col1 + 1 > P.C2) or (Sel.Col2 + 1 < P.C1) or (Sel.Row1 + 1 > P.R2) or (Sel.Row2 + 1 < P.R1) then Exit;
    ClipTo(P.Clip);
    { 外側の線 }
    A := CellRect(EnsureRange(Sel.Col1 + 1, P.C1, P.C2), EnsureRange(Sel.Row1 + 1, P.R1, P.R2));
    Rc := CellRect(EnsureRange(Sel.Col2 + 1, P.C1, P.C2), EnsureRange(Sel.Row2 + 1, P.R1, P.R2));
    A.Right := Rc.Right;
    A.Bottom := Rc.Bottom;
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := SelColor;
    E := 2;
    if Sel.Row1 + 1 >= P.R1 then ACanvas.FillRect(A.Left - 1, A.Top - 1, A.Right, A.Top - 1 + E);
    if Sel.Row2 + 1 <= P.R2 then ACanvas.FillRect(A.Left - 1, A.Bottom - E, A.Right, A.Bottom);
    if Sel.Col1 + 1 >= P.C1 then ACanvas.FillRect(A.Left - 1, A.Top - 1, A.Left - 1 + E, A.Bottom);
    if Sel.Col2 + 1 <= P.C2 then ACanvas.FillRect(A.Right - E, A.Top - 1, A.Right, A.Bottom);
    NoClip;
    { 段階 F6：フィルハンドル（右下の角が、この区画にあるとき） }
    if (Sel.Col2 + 1 >= P.C1) and (Sel.Col2 + 1 <= P.C2) and (Sel.Row2 + 1 >= P.R1) and (Sel.Row2 + 1 <= P.R2) then
    begin
      Rc := FillHandleRect;
      if not IsRectEmpty(Rc) then
      begin
        ACanvas.Brush.Color := clWhite;
        ACanvas.FillRect(Rc.Left - 1, Rc.Top - 1, Rc.Right + 1, Rc.Bottom + 1);
        ACanvas.Brush.Color := SelColor;
        ACanvas.FillRect(Rc);
      end;
    end;
  end;

  { 段階 F6：フィルハンドルを引いているときの、先の範囲（点線の枠） }
  procedure PaintFillDrag(const P: TPane);
  var
    D: TCsRange;
    A, Rc: TRect;
  begin
    if FDrag <> cdFill then Exit;
    D := FFillDst;
    if (D.Col1 + 1 > P.C2) or (D.Col2 + 1 < P.C1) or (D.Row1 + 1 > P.R2) or (D.Row2 + 1 < P.R1) then Exit;
    A := CellRect(EnsureRange(D.Col1 + 1, P.C1, P.C2), EnsureRange(D.Row1 + 1, P.R1, P.R2));
    Rc := CellRect(EnsureRange(D.Col2 + 1, P.C1, P.C2), EnsureRange(D.Row2 + 1, P.R1, P.R2));
    A.Right := Rc.Right;
    A.Bottom := Rc.Bottom;
    ClipTo(P.Clip);
    ACanvas.Brush.Style := bsClear;
    ACanvas.Pen.Style := psDot;
    ACanvas.Pen.Width := 1;
    ACanvas.Pen.Color := $00505050;
    ACanvas.Rectangle(A.Left - 1, A.Top - 1, A.Right, A.Bottom);
    ACanvas.Pen.Style := psSolid;
    ACanvas.Brush.Style := bsSolid;
    NoClip;
  end;

  { 重ね色は、背景を塗るときに混ぜる }
  function SelMix(ABase: TColor): TColor;
  var
    B: TColor;
  begin
    B := ColorToRGB(ABase);
    Result := RGBToColor(Red(B) * 85 div 100, (Green(B) * 85 + $73 * 15) div 100, (Blue(B) * 85 + $46 * 15) div 100);
  end;

  procedure PaintSelBack(const P: TPane);
  var
    C, R: Integer;
    Rc: TRect;
    Fill: TColor;
  begin
    if (Sel.Col1 = Sel.Col2) and (Sel.Row1 = Sel.Row2) then Exit;
    for R := Max(P.R1, Sel.Row1 + 1) to Min(P.R2, Sel.Row2 + 1) do
      for C := Max(P.C1, Sel.Col1 + 1) to Min(P.C2, Sel.Col2 + 1) do
      begin
        if (C - 1 = FActCol) and (R - 1 = FActRow) then Continue;
        if (FData.MergeCount > 0) and (FindMerge(C - 1, R - 1) >= 0) and (FindMerge(C - 1, R - 1) = FindMerge(FActCol, FActRow)) then Continue;
        Rc := CellRect(C, R);
        if (Rc.Right <= Rc.Left) or (Rc.Bottom <= Rc.Top) then Continue;
        if FData.CondCount > 0 then Fill := FData.CondStyleAt(C - 1, R - 1).FillColor      // 段階 F5
        else Fill := FData.Styles[StyleIdAt(C - 1, R - 1)].FillColor;
        if Fill = clNone then
        begin
          ACanvas.Brush.Color := SelMix(BackC);
          if FData.ShowGridLines then begin Dec(Rc.Right); Dec(Rc.Bottom); end;
        end
        else
          ACanvas.Brush.Color := SelMix(Fill);
        ACanvas.FillRect(Rc);
      end;
  end;

  procedure Header(const ARc: TRect; const AText: string; AHot, AFull: Boolean);
  begin
    if (ARc.Right <= ARc.Left) or (ARc.Bottom <= ARc.Top) then Exit;
    if AFull then ACanvas.Brush.Color := $00C6E0C6
    else if AHot then ACanvas.Brush.Color := $00DCE8DC
    else ACanvas.Brush.Color := $00F0F0F0;
    ACanvas.FillRect(ARc);
    ACanvas.Brush.Color := $00C0C0C0;
    ACanvas.FillRect(ARc.Right - 1, ARc.Top, ARc.Right, ARc.Bottom);
    ACanvas.FillRect(ARc.Left, ARc.Bottom - 1, ARc.Right, ARc.Bottom);
    if AHot then ACanvas.Font.Color := $00467321 else ACanvas.Font.Color := $00404040;
    Rc := ARc;
    ACanvas.Brush.Style := bsClear;
    LCLIntf.DrawText(ACanvas.Handle, PChar(AText), Length(AText), Rc, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    ACanvas.Brush.Style := bsSolid;
  end;

  procedure HeaderCol(C: Integer);
  begin
    Header(CellRect(C, 0), ColName(C - 1), (C - 1 >= Sel.Col1) and (C - 1 <= Sel.Col2), FSelCols and (C - 1 >= Sel.Col1) and (C - 1 <= Sel.Col2));
  end;

  procedure HeaderRow(R: Integer);
  begin
    Header(CellRect(0, R), IntToStr(R), (R - 1 >= Sel.Row1) and (R - 1 <= Sel.Row2), FSelRows and (R - 1 >= Sel.Row1) and (R - 1 <= Sel.Row2));
  end;

var
  V: TRect;
  Lay: Integer;
begin
  FPainted := 0;
  THName := '';
  THH := 0;
  THF := [];
  THVal := 0;
  NFonts := 0;
  Sel := GetSel;
  BackC := Color;
  if BackC = clDefault then BackC := clWindow;
  ACanvas.Brush.Style := bsSolid;
  V := GCache.VisibleGrid;
  FC := FixedCols;
  FR := FixedRows;
  HX := CellRect(0, 0).Right;
  HY := CellRect(0, 0).Bottom;
  FX := CellRect(FC - 1, 0).Right;
  FY := CellRect(0, FR - 1).Bottom;
  NP := 0;
  AddPane(V.Left, V.Right, V.Top, V.Bottom, FX, FY, ClientWidth, ClientHeight);
  AddPane(1, FC - 1, V.Top, V.Bottom, HX, FY, FX, ClientHeight);
  AddPane(V.Left, V.Right, 1, FR - 1, FX, HY, ClientWidth, FY);
  AddPane(1, FC - 1, 1, FR - 1, HX, HY, FX, FY);
  for I := 0 to NP - 1 do
  begin
    { 固定の行・列のうち、画面の外のものは描かない }
    while (Panes[I].R2 > Panes[I].R1) and (CellRect(0, Panes[I].R2).Top >= ClientHeight) do Dec(Panes[I].R2);
    while (Panes[I].C2 > Panes[I].C1) and (CellRect(Panes[I].C2, 0).Left >= ClientWidth) do Dec(Panes[I].C2);
    ClipTo(Panes[I].Clip);
    PaintBack(Panes[I]);
    PaintSelBack(Panes[I]);
    NoClip;
    PaintTexts(Panes[I]);
    ClipTo(Panes[I].Clip);
    PaintBorders(Panes[I]);
    PaintNotes(Panes[I]);
    SyncConnectors;
    for Lay := 0 to FData.ObjCount do
    begin
      PaintImages(Panes[I], Lay);                // 段階 F9（画像と物は、1 本の重なりの順。G4）
      if Lay < FData.ObjCount then PaintObjs(Panes[I], Lay, Lay);   // S1
    end;
    NoClip;
    PaintSel(Panes[I]);
    PaintFillDrag(Panes[I]);
  end;
  PointDrawPaint(ACanvas);
  { シートの外 }
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := $00E6E6E6;
  C := CellRect(ColCount - 1, 0).Right;
  if (V.Right >= ColCount - 1) and (C < ClientWidth) then ACanvas.FillRect(C, 0, ClientWidth, ClientHeight);
  R := CellRect(0, RowCount - 1).Bottom;
  if (V.Bottom >= RowCount - 1) and (R < ClientHeight) then ACanvas.FillRect(0, R, ClientWidth, ClientHeight);
  { 固定の境目 }
  ACanvas.Brush.Color := $00808080;
  if FData.FrozenCols > 0 then ACanvas.FillRect(FX - 1, 0, FX, ClientHeight);
  if FData.FrozenRows > 0 then ACanvas.FillRect(0, FY - 1, ClientWidth, FY);
  { 見出し・行の番号 }
  if FData.ShowHeaders then
  begin
    ACanvas.Font := Font;
    ACanvas.Font.Style := [];
    ACanvas.Font.Height := FontHeightOf(FData.Styles[0]);
    for C := V.Left to V.Right do HeaderCol(C);
    for R := V.Top to V.Bottom do HeaderRow(R);
    for C := 1 to Min(FC - 1, 1 + ClientWidth) do HeaderCol(C);
    for R := 1 to Min(FR - 1, 1 + ClientHeight) do HeaderRow(R);
    Header(CellRect(0, 0), '', False, FSelCols and FSelRows);
  end;
end;

{ =====================  入力（設計書 6.2）  ===================== }

procedure TCsheet.SetImeModeProp(AValue: TCsImeMode);
begin
  FImeMode := AValue;
  if FInp <> nil then
  begin
    FInp.ImeMode := AValue;       // IME を受けるのは入力受け
    if FInp.Focused then FInp.ApplyImeMode;
  end;
end;

function TCsheet.GetEditing: Boolean;
begin
  Result := FMode <> smReady;
end;

function TCsheet.InputHandle: THandle;
begin
  Result := FInp.Handle;
end;

function TCsheet.InputControl: TCsInput;
begin
  Result := FInp;
end;

{ セルが（一部でも）見えているか }
function TCsheet.CellVisible(ACol, ARow: Integer): Boolean;
var
  R: TRect;
  FX, FY: Integer;
begin
  Result := False;
  if not HandleAllocated then Exit;
  R := CellRect(ACol + 1, ARow + 1);
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  FX := CellRect(FixedCols - 1, 0).Right;
  FY := CellRect(0, FixedRows - 1).Bottom;
  if ACol >= FData.FrozenCols then
    if (R.Right <= FX) or (R.Left >= ClientWidth) then Exit;
  if ARow >= FData.FrozenRows then
    if (R.Bottom <= FY) or (R.Top >= ClientHeight) then Exit;
  Result := (R.Left < ClientWidth) and (R.Top < ClientHeight);
end;

procedure TCsheet.EnsureEditVisible;
begin
  if (FMode <> smReady) and not CellVisible(FEC, FER) then
  begin
    EnsureVisible(FEC, FER);
    InputPlace;
  end;
end;

{ 入力受けの場所と大きさ。準備＝アクティブなセルの上に 1×1、入力＝セルの大きさ（内容と組み中の文字が長ければ広げる） }
procedure TCsheet.InputPlace;
var
  R: TRect;
  I, W, H, LH: Integer;
begin
  if (FInp = nil) or (csDestroying in ComponentState) or not HandleAllocated then Exit;
  if FMode = smReady then
  begin
    if CellVisible(FActCol, FActRow) then
    begin
      R := CellRect(FActCol + 1, FActRow + 1);
      FInp.SetBounds(R.Left + 3, R.Top + 3, 1, 1);
    end
    else
      FInp.SetBounds(-10, -10, 1, 1);
    Exit;
  end;
  if not CellVisible(FEC, FER) then
  begin
    FInp.SetBounds(-10, -10, 1, 1);        // 編集しているセルが画面の外：隠す（打つと見える所までスクロールする）
    Exit;
  end;
  if FData.MergeCount > 0 then R := MergedRectOf(FEC, FER) else R := CellRect(FEC + 1, FER + 1);
  Canvas.Font := FInp.Font;
  W := R.Right - R.Left - 2;
  for I := 0 to FInp.Lines.Count - 1 do
    W := Max(W, Canvas.TextWidth(FInp.Lines[I] + FCompText) + 24);
  if FInp.Lines.Count = 0 then W := Max(W, Canvas.TextWidth(FCompText) + 24);
  LH := Canvas.TextHeight('Ag') + 2;
  H := Max(R.Bottom - R.Top - 2, Max(1, FInp.Lines.Count) * LH + 4);
  FInp.SetBounds(R.Left + 1, R.Top + 1, Min(W, Max(20, ClientWidth - R.Left - 2)), H);
end;

{ 入力の欄を、セルの書式（フォント・色・配置）にする }
procedure TCsheet.ApplyInputStyle;
var
  S: TCsStyle;
  C: TColor;
begin
  S := StyleAt(FEC, FER);
  SetupFont(Canvas, S);
  FInp.Font.Assign(Canvas.Font);
  FInp.Font.Color := DrawColor(FEC, FER);
  C := S.FillColor;
  if C = clNone then
  begin
    C := Color;
    if C = clDefault then C := clWindow;
  end;
  FInp.Color := C;
  case S.HAlign of
    haCenter: FInp.Alignment := taCenter;
    haRight: FInp.Alignment := taRightJustify;
  else
    FInp.Alignment := taLeftJustify;
  end;
end;

procedure TCsheet.InputReset;
begin
  FSetting := True;
  try
    FInp.Text := '';
  finally
    FSetting := False;
  end;
  FCompText := '';
  FMode := smReady;
  FEditRich := False;
  FEditRuns := nil;
  FEditTxt := '';
  InputPlace;
end;

function CsNlNorm(const T: string): string;
begin
  Result := StringReplace(StringReplace(T, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]);
end;

{ 段階 F9 の残し：入力の文字が変わった分だけ、並びを直す（変わった所を、前と後ろの同じ部分から見つける） }
procedure TCsheet.EditRichSync;
var
  N: string;
  LA, LB, P, J: Integer;
begin
  if not FEditRich then Exit;
  N := CsNlNorm(FInp.Text);
  if N = FEditTxt then Exit;
  LA := Length(FEditTxt);
  LB := Length(N);
  P := 0;
  while (P < LA) and (P < LB) and (FEditTxt[P + 1] = N[P + 1]) do Inc(P);
  while (P > 0) and (P < LA) and ((Ord(FEditTxt[P + 1]) and $C0) = $80) do Dec(P);
  J := 0;
  while (J < LA - P) and (J < LB - P) and (FEditTxt[LA - J] = N[LB - J]) do Inc(J);
  while (J > 0) and ((Ord(FEditTxt[LA - J + 1]) and $C0) = $80) do Dec(J);
  FEditRuns := CsRichSplice(FEditRuns, CsRichTextLen(FEditTxt), CsRichTextLen(System.Copy(FEditTxt, 1, P)),
    CsRichTextLen(System.Copy(FEditTxt, P + 1, LA - P - J)), CsRichTextLen(System.Copy(N, P + 1, LB - P - J)));
  FEditTxt := N;
end;

{ 段階 F9 の残し：入力で選んだ文字の太字・斜体・下線・取り消し線を切りかえる（式は、しない） }
procedure TCsheet.EditRichToggle(AField: TCsStyleField);
var
  T: string;
  St, Ln_, L: Integer;
  Cs: TCsStyle;
begin
  T := CsNlNorm(FInp.Text);
  if (T <> '') and (T[1] = '=') then Exit;
  if FInp.SelLength <= 0 then Exit;
  if FEditRich then EditRichSync
  else
  begin
    FEditTxt := T;
    FEditRuns := nil;
    FEditRich := True;
  end;
  St := CsRichTextLen(CsNlNorm(UTF8Copy(FInp.Text, 1, FInp.SelStart)));
  Ln_ := CsRichTextLen(CsNlNorm(FInp.SelText));
  L := CsRichTextLen(FEditTxt);
  Cs := StyleAt(FEC, FER);
  FEditRuns := CsRichSetField(FEditRuns, L, St, Ln_, AField, not CsRichFieldAll(FEditRuns, L, St, Ln_, AField, Cs), Cs);
end;

{ 入力を始める。AKeepContent が True なら今の内容から（F2・ダブルクリック）、False なら空から }
function TCsheet.BeginEdit(AKeepContent: Boolean): Boolean;
var
  Allow: Boolean;
  T: string;
begin
  Result := FMode <> smReady;
  if Result then Exit;
  if csDesigning in ComponentState then Exit;
  if not CanEdit(FActCol, FActRow) then
  begin
    if not FReadOnly and CellLocked(FActCol, FActRow) then Notice(CsProtectedMsg);     // 段階 F9
    Exit;
  end;
  Allow := True;
  if Assigned(FOnBeginEdit) then FOnBeginEdit(Self, FActCol, FActRow, Allow);
  if not Allow then Exit;
  FEC := FActCol;
  FER := FActRow;
  if AKeepContent then FMode := smEdit else FMode := smType;
  ApplyInputStyle;
  EnsureVisible(FEC, FER);
  FSetting := True;
  try
    if AKeepContent then
    begin
      T := GetCell(FEC, FER);
      { 段階 F9 の残し：リッチテキストの並びを、入力の文字に合わせて持つ（先頭の ' の分をずらす） }
      FEditRuns := RichAt(FEC, FER);
      if FEditRuns <> nil then
      begin
        FEditTxt := T;
        if (T <> '') and (T[1] = '''') then FEditRuns := CsRichSplice(FEditRuns, CsRichTextLen(T) - 1, 0, 0, 1);
        FEditRich := True;
      end;
      FInp.Lines.Text := StringReplace(T, #10, LineEnding, [rfReplaceAll]);
      FInp.SelStart := UTF8Length(FInp.Text);
    end
    else
      FInp.Text := '';
  finally
    FSetting := False;
  end;
  InputPlace;
  Result := True;
  Notify(nkBeginEdit);
end;

function TCsheet.CommitEdit: Boolean;
var
  XCell: TCsCell;
  XCat: TCsNumCategory;
  XFmt, XMsg: string;
  T: string;
  C, R: Integer;
  Ok, RichOn: Boolean;
  P: TCsStylePatch;
  Rr: TCsRichRuns;
begin
  Result := True;
  if FMode = smReady then Exit;
  FInp.FlushPending;                         // 組み中の文字を、すべて受け取ってから
  T := CsNlNorm(FInp.Text);
  C := FEC;
  R := FER;
  { 式の誤りは、受け付けない（知らせて、編集を続ける） }
  if FData.FormulasEnabled and CanEdit(C, R) and (T <> '') and (CeNormalizeInput(T) <> '') then
  begin
    CsParseInput(T, Today, StyleAt(C, R).NumCategory = ncText, XCell, XCat, XFmt);
    if (XCell.Kind = ckFormula) and not FormulaCheck(XCell.Raw, C, R, XMsg) then
    begin
      Notice(rsTheFormulaHasAnError + XMsg);
      Result := False;
      Exit;
    end;
  end;
  RichOn := FEditRich;
  if RichOn then EditRichSync;
  Rr := FEditRuns;
  InputReset;
  Ok := True;
  if CanEdit(C, R) then
  begin
    JBegin;
    try
      FData.CircHit := False;
      UserSetCell(C, R, T);
      { 段階 F9 の残し：入力で直した、リッチテキストの並び（文字のセルだけ。同じ元に戻すの 1 回） }
      if RichOn and FData.Cells.TryGetValue(Key(C, R), XCell) and (XCell.Kind = ckText) then
      begin
        if (T <> '') and (T[1] = '''') and (XCell.Raw <> '') and (XCell.Raw[1] = '''') then
        begin
          Rr := CsRichSplice(Rr, CsRichTextLen(T), 0, 1, 0);
          System.Delete(T, 1, 1);
        end;
        if CsRichCellText(XCell) = T then FData.SetRichText(C, R, XCell.Raw, Rr);
      end;
      if FData.CircHit then
      begin
        FData.CircHit := False;
        Notice(rsThereIsACircularReferenceThe);
      end;
      if (Pos(#10, T) > 0) and not StyleAt(C, R).Wrap then
      begin
        P := CsPatch([spWrap]);
        P.Style.Wrap := True;
        ApplyStyle(CsRange(C, R, C, R), P);
      end;
    finally
      JEnd;
    end;
  end
  else
    Ok := False;
  if Assigned(FOnEndEdit) then FOnEndEdit(Self, C, R, Ok);
  Notify(nkEndEdit);
end;

procedure TCsheet.CancelEdit;
var
  C, R: Integer;
begin
  if (FMode = smReady) or (FInp = nil) then Exit;
  FInp.FlushPending;
  C := FEC;
  R := FER;
  InputReset;
  if Assigned(FOnEndEdit) then FOnEndEdit(Self, C, R, False);
  Notify(nkEndEdit);
end;

{ アクティブなセルだけを動かす（範囲は、そのまま） }
procedure TCsheet.SetActiveInSel(ACol, ARow: Integer);
begin
  if (ACol = FActCol) and (ARow = FActRow) then Exit;
  FActCol := ACol;
  FActRow := ARow;
  FEndCol := ACol;
  FEndRow := ARow;
  Invalidate;
  EnsureVisible(ACol, ARow);
  InputPlace;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
  Notify(nkSelection);
end;

{ Enter・Tab で動く。範囲を選んでいるときは、範囲の中を順に動く }
procedure TCsheet.MoveActive(DX, DY: Integer);
var
  R: TCsRange;
  C, Rw: Integer;
begin
  if (DX = 0) and (DY = 0) then Exit;
  R := GetSel;
  if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then
  begin
    C := FActCol;
    Rw := FActRow;
    if DX <> 0 then C := NextVisible(C, DX, True);
    if DY <> 0 then Rw := NextVisible(Rw, DY, False);
    Select_(C, Rw, C, Rw, False, False);
    EnsureVisible(C, Rw);
    InputPlace;
    Exit;
  end;
  C := FActCol;
  Rw := FActRow;
  if DY <> 0 then
  begin
    Inc(Rw, DY);
    if Rw > R.Row2 then begin Rw := R.Row1; Inc(C); if C > R.Col2 then C := R.Col1; end
    else if Rw < R.Row1 then begin Rw := R.Row2; Dec(C); if C < R.Col1 then C := R.Col2; end;
  end
  else
  begin
    Inc(C, DX);
    if C > R.Col2 then begin C := R.Col1; Inc(Rw); if Rw > R.Row2 then Rw := R.Row1; end
    else if C < R.Col1 then begin C := R.Col2; Dec(Rw); if Rw < R.Row1 then Rw := R.Row2; end;
  end;
  SetActiveInSel(C, Rw);
end;

{ 範囲の内容を消す（書式は残す） }
procedure TCsheet.DeleteSelection;
var
  R: TCsRange;
  K: Int64;
  C, Rw: Integer;
  Any: Boolean;
begin
  R := GetSel;
  Any := False;
  JBegin;
  try
    for K in FData.Cells.Keys do
    begin
      C := K mod CsMaxCols;
      Rw := K div CsMaxCols;
      if (C < R.Col1) or (C > R.Col2) or (Rw < R.Row1) or (Rw > R.Row2) then Continue;
      if FData.Cells[K].Kind = ckEmpty then Continue;
      if not CanEdit(C, Rw) then Continue;
      if UserSetCell(C, Rw, '') then Any := True;
    end;
  finally
    JEnd;
  end;
  if Any and Assigned(FOnRangeChange) then FOnRangeChange(Self, R);
end;

{ Ctrl+B・I・U・5：アクティブなセルの状態の逆を、範囲の全部に付ける }
procedure TCsheet.ToggleFont(AField: TCsStyleField);
var
  S: TCsStyle;
  P: TCsStylePatch;
  On_: Boolean;
begin
  S := CurrentStyle;
  P := CsPatch([AField]);
  case AField of
    spBold: begin On_ := not S.Bold; P.Style.Bold := On_; end;
    spItalic: begin On_ := not S.Italic; P.Style.Italic := On_; end;
    spUnderline:
      begin
        On_ := S.Underline = ulNone;
        if On_ then P.Style.Underline := ulSingle else P.Style.Underline := ulNone;
      end;
  else
    begin On_ := not S.Strike; P.Style.Strike := On_; end;
  end;
  ApplyStyle(GetSel, P);
end;

procedure TCsheet.NumberShortcut(ACat: TCsNumCategory; const AFmt: string);
var
  P: TCsStylePatch;
begin
  P := CsPatch([spNumber]);
  P.Style.NumCategory := ACat;
  P.Style.NumFormat := AFmt;
  ApplyStyle(GetSel, P);
end;

procedure TCsheet.InputKey(var AKey: Word; AShift: TShiftState);
var
  Rev: Integer;
begin
  if (AKey = VK_PROCESSKEY) or FInp.Composing then Exit;       // IME のキー（変換の Enter などは、ここに来ない）
  if FObjEd <> nil then
  begin
    if AKey = VK_ESCAPE then begin EndObjEdit(True); AKey := 0; end else FObjEd.KeyDown(AKey, AShift);
    Exit;
  end;
  if FMiniForm <> nil then HideMiniBar;
  if (FMode = smReady) and ImgKey(AKey, AShift) then Exit;      // 画像を選んでいる（段階 F9 の残し）
  if (FMode = smReady) and ObjKey(AKey, AShift) then Exit;      // 浮かぶ物を選んでいる（S1）
  if (AKey = VK_ESCAPE) and (FPainter <> pnOff) and (FMode = smReady) then begin FPainter := pnOff; AKey := 0; Exit; end;
  if (FMode <> smReady) and (AShift = [ssCtrl]) and ((AKey = VK_B) or (AKey = VK_I) or (AKey = VK_U) or (AKey = VK_5)) then
  begin
    { 段階 F9 の残し：入力で選んだ文字だけの書式（リッチテキスト） }
    case AKey of
      VK_B: EditRichToggle(spBold);
      VK_I: EditRichToggle(spItalic);
      VK_U: EditRichToggle(spUnderline);
    else
      EditRichToggle(spStrike);
    end;
    AKey := 0;
    Exit;
  end;
  if (FMode = smReady) and (ssCtrl in AShift) and not (ssAlt in AShift) then
  begin
    { 書式のキー（Excel と同じ）。ReadOnly のときは、何もしない }
    if AShift = [ssCtrl] then
      case AKey of
        VK_B: begin AKey := 0; if CommandEnabled(cmBold) then ToggleFont(spBold); Exit; end;
        VK_I: begin AKey := 0; if CommandEnabled(cmItalic) then ToggleFont(spItalic); Exit; end;
        VK_U: begin AKey := 0; if CommandEnabled(cmUnderline) then ToggleFont(spUnderline); Exit; end;
        VK_5: begin AKey := 0; if CommandEnabled(cmStrike) then ToggleFont(spStrike); Exit; end;
        VK_1: begin AKey := 0; if CommandEnabled(cmFormatDialog) then CsShowFormatDialog(Self, GetSel); Exit; end;
        VK_C: begin AKey := 0; Copy; Exit; end;
        VK_X: begin AKey := 0; if not FData.SheetProtected or ProtectOk(cmCut, GetSel) then Cut; Exit; end;
        VK_V: begin AKey := 0; if not FReadOnly and (not FData.SheetProtected or ProtectOk(cmPaste, GetSel)) then Paste; Exit; end;
        VK_Z: begin AKey := 0; if not FReadOnly then Undo; Exit; end;
        VK_Y: begin AKey := 0; if not FReadOnly then Redo; Exit; end;
        VK_F: begin AKey := 0; RequestFind(False); Exit; end;
        VK_H: begin AKey := 0; RequestFind(True); Exit; end;
        VK_D: begin AKey := 0; if CommandEnabled(cmFillDown) then FillDown(GetSel); Exit; end;
        VK_R: begin AKey := 0; if CommandEnabled(cmFillRight) then FillRight(GetSel); Exit; end;
        { Ctrl+-（セルの削除。テンキーも）。ReadOnly のときは、Execute が使えない命令として止める }
        VK_SUBTRACT, VK_OEM_MINUS: begin AKey := 0; Execute(cmDeleteCells); Exit; end;
        VK_ADD: begin AKey := 0; Execute(cmInsertCells); Exit; end;
      end
    else if AShift = [ssCtrl, ssShift] then
      case AKey of
        VK_OEM_PLUS: begin AKey := 0; Execute(cmInsertCells); Exit; end;     // Ctrl++（Shift を押して「+」を打つ）
        VK_4: begin AKey := 0; if CommandEnabled(cmCurrency) then NumberShortcut(ncCurrency, '"' + CsSYen + '"#,##0'); Exit; end;
        VK_5: begin AKey := 0; if CommandEnabled(cmPercent) then NumberShortcut(ncPercent, '0%'); Exit; end;
        VK_3: begin AKey := 0; if CommandEnabled(cmFormatDialog) then NumberShortcut(ncDate, 'yyyy/m/d'); Exit; end;
        VK_1: begin AKey := 0; if CommandEnabled(cmFormatDialog) then NumberShortcut(ncNumber, '#,##0.00'); Exit; end;
        VK_OEM_MINUS: begin AKey := 0; if CommandEnabled(cmFormatDialog) then SetBorderPreset(GetSel, bpNone, lsNone, clBlack); Exit; end;
        VK_Z: begin AKey := 0; if not FReadOnly then Redo; Exit; end;
      end;
  end;
  if FMode = smReady then
  begin
    case AKey of
      VK_RETURN:
        begin
          AKey := 0;
          if ssAlt in AShift then
          begin
            if BeginEdit(True) then FInp.SelText := LineEnding;
            Exit;
          end;
          Rev := 1;
          if ssShift in AShift then Rev := -1;
          case FEnterMoves of
            emDown: MoveActive(0, Rev);
            emRight: MoveActive(Rev, 0);
          end;
        end;
      VK_TAB:
        begin
          AKey := 0;
          if ssShift in AShift then MoveActive(-1, 0) else MoveActive(1, 0);
        end;
      VK_F2: begin AKey := 0; BeginEdit(True); end;
      VK_F3: if AShift = [ssShift] then begin AKey := 0; Execute(cmInsertFunction); end;     // 関数の挿入（Excel と同じ）
      VK_DELETE: if (AShift = []) and not FReadOnly then
        begin
          AKey := 0;
          if FData.SheetProtected and RangeLocked(GetSel) then Notice(CsProtectedMsg) else DeleteSelection;
        end;
      VK_BACK: if AShift = [] then begin AKey := 0; BeginEdit(False); end;
    else
      KeyDown(AKey, AShift);          // 矢印・Home・Ctrl+A など
    end;
    Exit;
  end;
  { 入力中 }
  case AKey of
    VK_RETURN:
      begin
        AKey := 0;
        if ssAlt in AShift then
        begin
          FInp.SelText := LineEnding;
          InputPlace;
          Exit;
        end;
        Rev := 1;
        if ssShift in AShift then Rev := -1;
        CommitEdit;
        case FEnterMoves of
          emDown: MoveActive(0, Rev);
          emRight: MoveActive(Rev, 0);
        end;
      end;
    VK_TAB:
      begin
        AKey := 0;
        CommitEdit;
        if ssShift in AShift then MoveActive(-1, 0) else MoveActive(1, 0);
      end;
    VK_ESCAPE: begin AKey := 0; CancelEdit; end;
    VK_F2: begin AKey := 0; FMode := smEdit; end;
    VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT:
      if (FMode = smType) and (AShift = []) then
      begin
        CommitEdit;
        KeyDown(AKey, AShift);        // 確定して、矢印の向きへ
      end;
  end;
end;

procedure TCsheet.InpKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  InputKey(Key, Shift);
end;

{ 文字が入る直前：準備なら、先に入力の状態にする }
procedure TCsheet.InpUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
begin
  if FObjEd <> nil then Exit;
  if FInp.Pending > 0 then FInp.Pending := Max(0, FInp.Pending - Length(UTF8Decode(UTF8Key)));
  if (Length(UTF8Key) = 1) and (UTF8Key[1] < ' ') then
  begin
    if (FMode = smReady) or (UTF8Key[1] in [#13, #10, #9, #27]) then UTF8Key := '';
    Exit;
  end;
  if FMode = smReady then
  begin
    if not BeginEdit(False) then UTF8Key := '';
  end
  else
    EnsureEditVisible;
end;

procedure TCsheet.InpChange(Sender: TObject);
var
  Tx: string;
begin
  if FSetting then Exit;
  if FObjEd <> nil then
  begin
    { 図の上での編集：入力欄に入った文字を、編集者へ渡して、空にする }
    Tx := FInp.Text;
    FSetting := True;
    try FInp.Text := ''; finally FSetting := False; end;
    if (Tx <> '') and (FInp.EchoText <> '') and (Pos(Tx, FInp.EchoText) = 1) then
    begin
      Delete(FInp.EchoText, 1, Length(Tx));        // 1 文字ずつ届いても、確定した文字の分だけ捨てる
      Tx := '';
    end
    else
      FInp.EchoText := '';
    if Tx <> '' then FObjEd.InputText(Tx);
    Exit;
  end;
  if (FMode = smReady) and (FInp.Text <> '') then
  begin
    if not BeginEdit(False) then
    begin
      InputReset;
      Exit;
    end;
  end;
  InputPlace;
  if FEditRich and (FMode <> smReady) then EditRichSync;      // 段階 F9 の残し
  if FMode <> smReady then
  begin
    if Assigned(FOnInputChange) then FOnInputChange(Self, FInp.Text);
    Notify(nkInput, FInp.Text);
  end;
end;

procedure TCsheet.InpExit(Sender: TObject);
begin
  if (FObjEd <> nil) and not FPressing then begin EndObjEdit(True); Exit; end;
  if (FMode <> smReady) and not FPressing then CommitEdit;     // マウスを押した場合は、MouseDown が確定する
end;

{ キーボードで打つのと同じ入力を、プログラムから送る }
procedure TCsheet.InputText(const AText: string);
var
  I, N: Integer;
  Ch: TUTF8Char;
begin
  if FObjEd <> nil then begin FObjEd.InputText(AText); Exit; end;
  I := 1;
  while I <= Length(AText) do
  begin
    N := UTF8CodepointSize(@AText[I]);
    Ch := System.Copy(AText, I, N);
    Inc(I, N);
    InpUTF8KeyPress(FInp, Ch);
    if Ch <> '' then FInp.SelText := Ch;
  end;
end;

{ ----- TCsInput ----- }

{ ImeMode に合わせて、IME を入り切りする（imDontCare は、何もしない） }
procedure TCsInput.ApplyImeMode;
{$IFDEF MSWINDOWS}
var
  Ctx: HIMC;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  if (ImeMode = imDontCare) or not HandleAllocated then Exit;
  Ctx := ImmGetContext(Handle);
  if Ctx = 0 then Exit;
  ImmSetOpenStatus(Ctx, ImeMode = imOpen);
  ImmReleaseContext(Handle, Ctx);
  {$ENDIF}
end;

procedure TCsInput.DoEnter;
begin
  inherited DoEnter;
  ApplyImeMode;
end;

procedure TCsInput.FlushPending;
var
  Msg: TMsg;
  Before: Integer;
begin
  {$IFDEF MSWINDOWS}
  if Composing and HandleAllocated then
    ImmNotifyIME(ImmGetContext(Handle), NI_COMPOSITIONSTR, CPS_COMPLETE, 0);
  while (Pending > 0) and HandleAllocated do
  begin
    if not PeekMessageW(@Msg, Handle, WM_CHAR, WM_CHAR, PM_REMOVE) then Break;
    Before := Pending;
    DispatchMessageW(@Msg);
    if Pending = Before then Dec(Pending);
  end;
  {$ENDIF}
  Pending := 0;
end;

procedure TCsInput.WndProc(var M: TLMessage);
{$IFDEF MSWINDOWS}
var
  H: HIMC;
  N: LongInt;
  W: UnicodeString;
  Cu: LongInt;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  { 図の上での編集：日本語の入力は、編集者が描く。標準の組み中の窓は出さない }
  if (Sheet <> nil) and (Sheet.FObjEd <> nil) then
    case M.Msg of
      WM_IME_STARTCOMPOSITION:
        begin
          Composing := True;
          Sheet.FObjEd.ImeStart;
          Sheet.ObjEditCaretMoved;
          M.Result := 0;
          Exit;
        end;
      WM_IME_COMPOSITION:
        begin
          H := ImmGetContext(Handle);
          if H <> 0 then
            try
              if (M.LParam and GCS_RESULTSTR) <> 0 then
              begin
                N := ImmGetCompositionStringW(H, GCS_RESULTSTR, nil, 0);
                W := '';
                if N > 0 then begin SetLength(W, N div 2); ImmGetCompositionStringW(H, GCS_RESULTSTR, PWideChar(W), N); end;
                Sheet.FObjEd.ImeResult(UTF8Encode(W));
                EchoText := UTF8Encode(W);             // 同じ文字が、標準の処理から入力欄にも届くことがある。二重に入れない
              end;
              if (Sheet.FObjEd <> nil) and ((M.LParam and GCS_COMPSTR) <> 0) then
              begin
                N := ImmGetCompositionStringW(H, GCS_COMPSTR, nil, 0);
                W := '';
                if N > 0 then begin SetLength(W, N div 2); ImmGetCompositionStringW(H, GCS_COMPSTR, PWideChar(W), N); end;
                Cu := ImmGetCompositionStringW(H, GCS_CURSORPOS, nil, 0);
                if (Cu < 0) or (Cu > Length(W)) then Cu := Length(W);
                Sheet.FObjEd.ImeComposition(UTF8Encode(W), UTF8Length(UTF8Encode(Copy(W, 1, Cu))));
              end;
            finally
              ImmReleaseContext(Handle, H);
            end;
          if Sheet.FObjEd <> nil then Sheet.ObjEditCaretMoved;
          M.Result := 0;
          Exit;
        end;
      WM_IME_ENDCOMPOSITION:
        begin
          Composing := False;
          Sheet.FObjEd.ImeEnd;
          Sheet.ObjEditCaretMoved;                 // 組みが終わったら、入力受けを図の上から戻す
          M.Result := 0;
          Exit;
        end;
      WM_KEYDOWN, WM_KILLFOCUS:
        begin
          EchoText := '';
          if M.Msg = WM_KEYDOWN then begin inherited WndProc(M); Exit; end;
          { フォーカスを失ったら、入力受けと Windows のカーソルを、図の上から消す（残像が残らない） }
          Windows.DestroyCaret;
          SetBounds(-10, -10, 1, 1);
        end;
    end;
  case M.Msg of
    WM_IME_STARTCOMPOSITION:
      begin
        Composing := True;
        ByIme := Sheet.FMode = smReady;
        if Sheet.FMode = smReady then Sheet.BeginEdit(False);
        Sheet.EnsureEditVisible;
      end;
    WM_IME_COMPOSITION:
      begin
        H := ImmGetContext(Handle);
        if (M.LParam and GCS_COMPSTR) <> 0 then
        begin
          N := ImmGetCompositionStringW(H, GCS_COMPSTR, nil, 0);
          W := '';
          if N > 0 then
          begin
            SetLength(W, N div 2);
            ImmGetCompositionStringW(H, GCS_COMPSTR, PWideChar(W), N);
          end;
          Sheet.FCompText := UTF8Encode(W);
          Sheet.InputPlace;
        end;
        if (M.LParam and GCS_RESULTSTR) <> 0 then
        begin
          N := ImmGetCompositionStringW(H, GCS_RESULTSTR, nil, 0);
          if N > 0 then Inc(Pending, N div 2);
        end;
        ImmReleaseContext(Handle, H);
      end;
    WM_IME_ENDCOMPOSITION:
      begin
        Composing := False;
        Sheet.FCompText := '';
      end;
  end;
  {$ENDIF}
  inherited WndProc(M);
  {$IFDEF MSWINDOWS}
  { 組み始めで入力に入り、何も確定しないまま終わった：準備に戻す（元の内容を消さない） }
  if (M.Msg = WM_IME_ENDCOMPOSITION) and ByIme and (Pending = 0) and (Text = '') and (Sheet.FMode = smType) then
  begin
    ByIme := False;
    Sheet.InputReset;
  end;
  {$ENDIF}
end;
