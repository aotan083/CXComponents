{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPrintCells
  印刷のページ 1 枚を、描く先（TCsPainter）に描く（設計書 TCsheet_Extension_Design.md 4.2）。
  画面の PaintSheet は使わない（D2）。表示の文字・色は本体の CsCellText・CsCellTextC・CondStyleAt を使う。
  順：塗り → 枠線（PrintGrid）→ 罫線 → 文字 → 画像 → 浮かぶ物 → 行と列の見出し → ヘッダー・フッター。
  拡大縮小は、描く先を包む TCsScaledPainter で、座標・線の太さ・文字の大きさにかける。LCL を使わない。 }
unit uCsPrintCells;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Math, GraphType, LazUTF8, uCsData, uCsfTypes, uCsPaint, uCsPrintLayout;

type
  { 包む描く先：座標を (OX + x × S, OY + y × S) に直し、線の太さ・文字の大きさに S をかけて、中の描く先に渡す }
  TCsScaledPainter = class(TCsPainter)
  private
    FInner: TCsPainter;
    function TX(V: Double): Double;
    function TY(V: Double): Double;
    function TR(const R: TCsRectF): TCsRectF;
    function TPen(const APen: TCsPen): TCsPen;
    function TFont(const AFont: TCsFontSpec): TCsFontSpec;
  public
    OX, OY, S: Double;
    constructor Create(AInner: TCsPainter; AOX, AOY, AScale: Double);
    procedure FillRect(const R: TCsRectF; AColor: TGraphicsColor); override;
    procedure Line(X1, Y1, X2, Y2: Double; const APen: TCsPen); override;
    procedure Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Text(X, Y: Double; const AText: string; const AFont: TCsFontSpec); override;
    function TextWidth(const AText: string; const AFont: TCsFontSpec): Double; override;
    function TextAscent(const AFont: TCsFontSpec): Double; override;
    function TextDescent(const AFont: TCsFontSpec): Double; override;
    procedure Image(const R: TCsRectF; const AData: RawByteString; const AExt: string); override;
    procedure PushClip(const R: TCsRectF); override;
    procedure PopClip; override;
  end;

{ ページ AIndex（0 から）を描く。P の座標は、用紙の左上が 0 のポイント }
procedure CsPaintPrintPage(P: TCsPainter; L: TCsPrintLayout; AIndex: Integer);

implementation

const
  ClNone = TGraphicsColor($1FFFFFFF);
  ClDefault = TGraphicsColor($20000000);
  Pad = 3 * CsPtPerPx;                   // 文字の左右の余白（画面の 3 画素）

{ ---------- TCsScaledPainter ---------- }

constructor TCsScaledPainter.Create(AInner: TCsPainter; AOX, AOY, AScale: Double);
begin
  inherited Create;
  FInner := AInner;
  OX := AOX;
  OY := AOY;
  S := AScale;
end;

function TCsScaledPainter.TX(V: Double): Double;
begin
  Result := OX + V * S;
end;

function TCsScaledPainter.TY(V: Double): Double;
begin
  Result := OY + V * S;
end;

function TCsScaledPainter.TR(const R: TCsRectF): TCsRectF;
begin
  Result := CsRectF(TX(R.Left), TY(R.Top), TX(R.Right), TY(R.Bottom));
end;

function TCsScaledPainter.TPen(const APen: TCsPen): TCsPen;
begin
  Result := APen;
  Result.Width := APen.Width * S;
end;

function TCsScaledPainter.TFont(const AFont: TCsFontSpec): TCsFontSpec;
begin
  Result := AFont;
  Result.Size := AFont.Size * S;
end;

procedure TCsScaledPainter.FillRect(const R: TCsRectF; AColor: TGraphicsColor);
begin
  FInner.FillRect(TR(R), AColor);
end;

procedure TCsScaledPainter.Line(X1, Y1, X2, Y2: Double; const APen: TCsPen);
begin
  FInner.Line(TX(X1), TY(Y1), TX(X2), TY(Y2), TPen(APen));
end;

procedure TCsScaledPainter.Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor);
var
  Q: array of TCsPointF;
  I: Integer;
begin
  Q := nil;
  SetLength(Q, Length(P));
  for I := 0 to High(P) do Q[I] := CsPointF(TX(P[I].X), TY(P[I].Y));
  FInner.Polygon(Q, TPen(APen), AFill);
end;

procedure TCsScaledPainter.Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor);
begin
  FInner.Ellipse(TR(R), TPen(APen), AFill);
end;

procedure TCsScaledPainter.Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor);
begin
  FInner.Pie(TR(R), AStart, ASweep, TPen(APen), AFill);
end;

procedure TCsScaledPainter.Text(X, Y: Double; const AText: string; const AFont: TCsFontSpec);
begin
  FInner.Text(TX(X), TY(Y), AText, TFont(AFont));
end;

function TCsScaledPainter.TextWidth(const AText: string; const AFont: TCsFontSpec): Double;
begin
  if S <= 0 then Exit(0);
  Result := FInner.TextWidth(AText, TFont(AFont)) / S;
end;

function TCsScaledPainter.TextAscent(const AFont: TCsFontSpec): Double;
begin
  if S <= 0 then Exit(0);
  Result := FInner.TextAscent(TFont(AFont)) / S;
end;

function TCsScaledPainter.TextDescent(const AFont: TCsFontSpec): Double;
begin
  if S <= 0 then Exit(0);
  Result := FInner.TextDescent(TFont(AFont)) / S;
end;

procedure TCsScaledPainter.Image(const R: TCsRectF; const AData: RawByteString; const AExt: string);
begin
  FInner.Image(TR(R), AData, AExt);
end;

procedure TCsScaledPainter.PushClip(const R: TCsRectF);
begin
  FInner.PushClip(TR(R));
end;

procedure TCsScaledPainter.PopClip;
begin
  FInner.PopClip;
end;

{ ---------- ページを描く ---------- }

type
  TPagePaint = class
    P: TCsPainter;                     // 拡大縮小をかけた描く先（表の座標：見出しの左上が 0）
    L: TCsPrintLayout;
    D: TCsSheetData;
    Pg: TCsPrintPage;
    TX0, TY0: Double;                  // 表の左上（見出しの右下）
    TW, TH: Double;                    // 表の幅・高さ
    function CellX(ACol: Integer): Double;
    function CellY(ARow: Integer): Double;
    function InCols(ACol: Integer): Boolean;
    function InRows(ARow: Integer): Boolean;
    function StyleOf(ACol, ARow: Integer): TCsStyle;
    function CellRectOf(ACol, ARow: Integer; out AMerged: Boolean): TCsRectF;
    function FontOf(const S: TCsStyle): TCsFontSpec;
    procedure PaintFills;
    procedure PaintGrid;
    procedure PaintBorderLine(AStyle: TCsLineStyle; AColor: TCsColor; X1, Y1, X2, Y2: Double);
    procedure PaintBorders;
    procedure PaintText(ACol, ARow: Integer; const ACell: TCsCell);
    procedure PaintTexts;
    procedure PaintImages(ALayer: Integer);
    procedure PaintObjs(AFrom, ATo: Integer);
    procedure PaintHeadings;
  end;

function TPagePaint.CellX(ACol: Integer): Double;
begin
  Result := TX0 + L.ColLeft(Pg, ACol);
end;

function TPagePaint.CellY(ARow: Integer): Double;
begin
  Result := TY0 + L.RowTop(Pg, ARow);
end;

function TPagePaint.InCols(ACol: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Pg.Cols) do
    if Pg.Cols[I] = ACol then Exit(True);
  Result := False;
end;

function TPagePaint.InRows(ARow: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Pg.Rows) do
    if Pg.Rows[I] = ARow then Exit(True);
  Result := False;
end;

function TPagePaint.StyleOf(ACol, ARow: Integer): TCsStyle;
begin
  if D.CondCount > 0 then Result := D.CondStyleAt(ACol, ARow)
  else Result := D.Styles[D.StyleIdAt(ACol, ARow)];
end;

function TPagePaint.CellRectOf(ACol, ARow: Integer; out AMerged: Boolean): TCsRectF;
var
  M: Integer;
  X1, Y1, X2, Y2: Double;
  C, R: Integer;
begin
  M := -1;
  if D.MergeCount > 0 then M := D.FindMerge(ACol, ARow);
  AMerged := M >= 0;
  if AMerged then
  begin
    X1 := CellX(D.Merges[M].Col1);
    Y1 := CellY(D.Merges[M].Row1);
    X2 := X1;
    for C := D.Merges[M].Col1 to D.Merges[M].Col2 do X2 := X2 + L.ColWidthPt(C);
    Y2 := Y1;
    for R := D.Merges[M].Row1 to D.Merges[M].Row2 do Y2 := Y2 + L.RowHeightPt(R);
    Result := CsRectF(X1, Y1, X2, Y2);
  end
  else
    Result := CsRectFWH(CellX(ACol), CellY(ARow), L.ColWidthPt(ACol), L.RowHeightPt(ARow));
end;

function TPagePaint.FontOf(const S: TCsStyle): TCsFontSpec;
begin
  Result := L.DefFont;
  if S.FontName <> '' then Result.Name := S.FontName;
  if S.FontSize > 0 then Result.Size := S.FontSize;
  Result.Bold := S.Bold;
  Result.Italic := S.Italic;
  Result.Underline := S.Underline <> ulNone;
  Result.StrikeOut := S.Strike;
  if (S.FontColor = ClDefault) or (S.FontColor = ClNone) then Result.Color := 0 else Result.Color := TGraphicsColor(S.FontColor);
end;

procedure TPagePaint.PaintFills;
var
  I, J: Integer;
  S: TCsStyle;
begin
  for J := 0 to High(Pg.Rows) do
    for I := 0 to High(Pg.Cols) do
    begin
      S := StyleOf(Pg.Cols[I], Pg.Rows[J]);
      if (S.FillColor = ClNone) or (S.FillColor = ClDefault) then Continue;
      P.FillRect(CsRectFWH(CellX(Pg.Cols[I]), CellY(Pg.Rows[J]), L.ColWidthPt(Pg.Cols[I]), L.RowHeightPt(Pg.Rows[J])),
        TGraphicsColor(S.FillColor));
    end;
end;

{ 枠線：セルの右と下の辺（結合の中は引かない）と、表の左と上の辺 }
procedure TPagePaint.PaintGrid;
var
  I, J, K, C, R: Integer;
  X, Y, W, H: Double;
  Pen: TCsPen;
begin
  Pen := CsPen($808080, 0.5);
  P.Line(TX0, TY0, TX0 + TW, TY0, Pen);
  P.Line(TX0, TY0, TX0, TY0 + TH, Pen);
  for J := 0 to High(Pg.Rows) do
    for I := 0 to High(Pg.Cols) do
    begin
      C := Pg.Cols[I];
      R := Pg.Rows[J];
      X := CellX(C);
      Y := CellY(R);
      W := L.ColWidthPt(C);
      H := L.RowHeightPt(R);
      K := -1;
      if D.MergeCount > 0 then K := D.FindMerge(C, R);
      if (K < 0) or (C >= D.Merges[K].Col2) or (I = High(Pg.Cols)) then P.Line(X + W, Y, X + W, Y + H, Pen);
      if (K < 0) or (R >= D.Merges[K].Row2) or (J = High(Pg.Rows)) then P.Line(X, Y + H, X + W, Y + H, Pen);
    end;
end;

procedure TPagePaint.PaintBorderLine(AStyle: TCsLineStyle; AColor: TCsColor; X1, Y1, X2, Y2: Double);
var
  Pen: TCsPen;
  Col: TGraphicsColor;
begin
  if (AColor = ClDefault) or (AColor = ClNone) then Col := 0 else Col := TGraphicsColor(AColor);
  Pen := CsPen(Col, 0.5);
  case AStyle of
    lsHair: Pen.Width := 0.25;
    lsMedium, lsMediumDashed, lsMediumDashDot, lsMediumDashDotDot, lsSlantDashDot: Pen.Width := 1;
    lsThick: Pen.Width := 1.5;
  end;
  case AStyle of
    lsDashed, lsMediumDashed: Pen.Dash := pdDash;
    lsDotted, lsHair: Pen.Dash := pdDot;
    lsDashDot, lsMediumDashDot, lsDashDotDot, lsMediumDashDotDot, lsSlantDashDot: Pen.Dash := pdDashDot;
  end;
  if AStyle = lsDouble then
  begin
    if X1 = X2 then
    begin
      P.Line(X1 - 0.75, Y1, X2 - 0.75, Y2, Pen);
      P.Line(X1 + 0.75, Y1, X2 + 0.75, Y2, Pen);
    end
    else
    begin
      P.Line(X1, Y1 - 0.75, X2, Y2 - 0.75, Pen);
      P.Line(X1, Y1 + 0.75, X2, Y2 + 0.75, Pen);
    end;
  end
  else
    P.Line(X1, Y1, X2, Y2, Pen);
end;

procedure TPagePaint.PaintBorders;
var
  I, J, C, R, SId, K: Integer;
  X, Y, W, H: Double;
  M: TCsRange;
begin
  for J := 0 to High(Pg.Rows) do
    for I := 0 to High(Pg.Cols) do
    begin
      C := Pg.Cols[I];
      R := Pg.Rows[J];
      SId := D.StyleIdAt(C, R);
      if SId = 0 then Continue;
      X := CellX(C);
      Y := CellY(R);
      W := L.ColWidthPt(C);
      H := L.RowHeightPt(R);
      K := -1;
      if D.MergeCount > 0 then K := D.FindMerge(C, R);
      if K >= 0 then M := D.Merges[K] else M := CsRange(C, R, C, R);
      with D.Styles[SId] do
      begin
        if (Borders[0].Style <> lsNone) and (C <= M.Col1) then PaintBorderLine(Borders[0].Style, Borders[0].Color, X, Y, X, Y + H);
        if (Borders[1].Style <> lsNone) and (R <= M.Row1) then PaintBorderLine(Borders[1].Style, Borders[1].Color, X, Y, X + W, Y);
        if (Borders[2].Style <> lsNone) and (C >= M.Col2) then PaintBorderLine(Borders[2].Style, Borders[2].Color, X + W, Y, X + W, Y + H);
        if (Borders[3].Style <> lsNone) and (R >= M.Row2) then PaintBorderLine(Borders[3].Style, Borders[3].Color, X, Y + H, X + W, Y + H);
      end;
    end;
end;

{ 文字を、幅 AW に収まる行に分ける（空白で切れるときは空白で、切れなければ字で） }
function WrapLines(P: TCsPainter; const T: string; const F: TCsFontSpec; AW: Double): TStringArray;
var
  Paras: TStringArray;
  I, K, N, LastSp: Integer;
  Cur, Ch: string;
  Cps: array of string;

  procedure Push(const S: string);
  begin
    SetLength(Result, N + 1);
    Result[N] := S;
    Inc(N);
  end;

  function SplitCps(const S: string): Integer;
  var
    J, L: Integer;
  begin
    Result := 0;
    Cps := nil;
    J := 1;
    while J <= Length(S) do
    begin
      L := 1;
      if Ord(S[J]) >= $F0 then L := 4 else if Ord(S[J]) >= $E0 then L := 3 else if Ord(S[J]) >= $C0 then L := 2;
      SetLength(Cps, Result + 1);
      Cps[Result] := Copy(S, J, L);
      Inc(Result);
      Inc(J, L);
    end;
  end;

begin
  Result := nil;
  N := 0;
  Paras := StringReplace(T, #13, '', [rfReplaceAll]).Split([#10]);
  for I := 0 to High(Paras) do
  begin
    if (AW <= 0) or (P.TextWidth(Paras[I], F) <= AW) then
    begin
      Push(Paras[I]);
      Continue;
    end;
    Cur := '';
    LastSp := 0;
    for K := 0 to SplitCps(Paras[I]) - 1 do
    begin
      Ch := Cps[K];
      if (Cur <> '') and (P.TextWidth(Cur + Ch, F) > AW) then
      begin
        if (LastSp > 0) and (Ch <> ' ') then
        begin
          Push(TrimRight(Copy(Cur, 1, LastSp)));
          Cur := Copy(Cur, LastSp + 1, MaxInt);
        end
        else
        begin
          Push(TrimRight(Cur));
          Cur := '';
          if Ch = ' ' then Continue;
        end;
        LastSp := 0;
      end;
      Cur := Cur + Ch;
      if Ch = ' ' then LastSp := Length(Cur);
    end;
    Push(Cur);
  end;
end;

function ResultKind(const X: TCsCell): TCsKind;
begin
  Result := X.Kind;
  if (Result = ckFormula) and (X.CKind <> ckEmpty) then Result := X.CKind;
end;

procedure TPagePaint.PaintText(ACol, ARow: Integer; const ACell: TCsCell);
var
  S: TCsStyle;
  F, RF: TCsFontSpec;
  T, Seg: string;
  Rc, Area: TCsRectF;
  Merged, Shrunk, Multi, IsNum: Boolean;
  HA: TCsHAlign;
  W, TxW, Ind, X, Y, Asc, Desc, LH, Total: Double;
  K, I: Integer;
  FC: TCsColor;
  V: TCsCondVisual;
  Lines: TStringArray;
  Rr: TCsRichRuns;
begin
  S := StyleOf(ACol, ARow);
  T := CsCellText(ACell, D.Styles[ACell.Style]);
  if (D.CondCount > 0) then T := CsCellText(ACell, S);
  if T = '' then Exit;
  F := FontOf(S);
  if Pos('[', S.NumFormat) > 0 then
  begin
    CsCellTextC(ACell, S, FC);
    if FC <> ClNone then F.Color := TGraphicsColor(FC);
  end;
  Rc := CellRectOf(ACol, ARow, Merged);
  IsNum := ResultKind(ACell) = ckNumber;
  { データバー（アイコンセットは描かない。値を隠す設定は守る） }
  if (D.CondCount > 0) and (ACell.Kind in [ckNumber, ckFormula]) and D.CondVisualAt(ACol, ARow, V) then
  begin
    if V.HasBar and (V.BarLen > 0) then
      P.FillRect(CsRectF(Rc.Left + 1.5, Rc.Top + 1.5, Rc.Left + 1.5 + V.BarLen * Max(0, CsRectFWidth(Rc) - 3), Rc.Bottom - 2),
        TGraphicsColor(V.BarColor));
    if V.HideValue then Exit;
  end;
  Ind := 0;
  if S.Indent > 0 then Ind := S.Indent * 3 * P.TextWidth('0', F);
  W := CsRectFWidth(Rc) - 2 * Pad - Ind;
  Multi := Pos(#10, T) > 0;
  Shrunk := False;
  if S.ShrinkToFit and not S.Wrap and not Multi then
  begin
    TxW := P.TextWidth(T, F);
    if (TxW > W) and (W > 0) and (TxW > 0) then
    begin
      F.Size := Max(1, F.Size * W / TxW);
      Shrunk := True;
    end;
  end;
  HA := S.HAlign;
  if HA in [haFill, haJustify, haCenterContinuous, haDistributed] then HA := haLeft;
  if HA = haGeneral then
    case ResultKind(ACell) of
      ckNumber: HA := haRight;
      ckBool, ckError: HA := haCenter;
    else
      HA := haLeft;
    end;
  Rr := nil;
  if (ACell.Rich <> '') and (ACell.Kind = ckText) and not Shrunk and not S.Wrap and not Multi and (T = CsRichCellText(ACell)) then
    Rr := D.RichAt(ACol, ARow);
  TxW := P.TextWidth(T, F);
  Area := Rc;
  if IsNum then
  begin
    if (T = '#####') or (TxW > CsRectFWidth(Rc) - 2 * Pad) then
    begin
      T := StringOfChar('#', Max(1, Trunc((CsRectFWidth(Rc) - 2 * Pad) / Max(0.1, P.TextWidth('#', F)))));
      TxW := P.TextWidth(T, F);
    end;
  end
  else if not S.Wrap and not Multi and not Shrunk and not Merged and (TxW + 2 * Pad + Ind > CsRectFWidth(Rc)) then
  begin
    { はみ出し：隣が空なら広げる }
    W := TxW + 2 * Pad + Ind - CsRectFWidth(Rc);
    if HA in [haLeft, haCenter] then
    begin
      K := ACol + 1;
      X := W;
      if HA = haCenter then X := W / 2;
      while (X > 0) and (K < CsMaxCols) and (D.CellKind(K, ARow) = ckEmpty) and (K <= ACol + 100) do
      begin
        X := X - L.ColWidthPt(K);
        Area.Right := Area.Right + L.ColWidthPt(K);
        Inc(K);
      end;
    end;
    if HA in [haRight, haCenter] then
    begin
      K := ACol - 1;
      X := W;
      if HA = haCenter then X := W / 2;
      while (X > 0) and (K >= 0) and (D.CellKind(K, ARow) = ckEmpty) and (K >= ACol - 100) do
      begin
        X := X - L.ColWidthPt(K);
        Area.Left := Area.Left - L.ColWidthPt(K);
        Dec(K);
      end;
    end;
  end;
  Asc := P.TextAscent(F);
  Desc := P.TextDescent(F);
  LH := Asc + Desc;
  if S.Wrap or Multi then
  begin
    if S.Wrap then Lines := WrapLines(P, T, F, CsRectFWidth(Rc) - 2 * Pad - Ind)
    else Lines := StringReplace(T, #13, '', [rfReplaceAll]).Split([#10]);
  end
  else
  begin
    Lines := nil;
    SetLength(Lines, 1);
    Lines[0] := T;
  end;
  Total := LH * Length(Lines);
  case S.VAlign of
    vaTop: Y := Rc.Top + 1;
    vaMiddle, vaJustify, vaDistributed: Y := (Rc.Top + Rc.Bottom - Total) / 2;
  else
    Y := Rc.Bottom - 1 - Total;
  end;
  P.PushClip(Area);
  try
    for I := 0 to High(Lines) do
    begin
      if Length(Rr) > 0 then TxW := 0 else TxW := P.TextWidth(Lines[I], F);
      if Length(Rr) > 0 then
      begin
        for K := 0 to High(Rr) do
        begin
          RF := F;
          if Rr[K].HasFont then
          begin
            if Rr[K].FontName <> '' then RF.Name := Rr[K].FontName;
            if Rr[K].FontSize > 0 then RF.Size := Rr[K].FontSize;
            RF.Bold := Rr[K].Bold;
            RF.Italic := Rr[K].Italic;
            RF.StrikeOut := Rr[K].Strike;
            RF.Underline := Rr[K].Underline <> ulNone;
            if Rr[K].Color <> ClDefault then RF.Color := TGraphicsColor(Rr[K].Color);
          end;
          TxW := TxW + P.TextWidth(CsRichSlice(T, Rr[K].Start, Rr[K].Len), RF);
        end;
      end;
      case HA of
        haRight: X := Rc.Right - Pad - Ind - TxW;
        haCenter: X := (Rc.Left + Rc.Right - TxW) / 2;
      else
        X := Rc.Left + Pad + Ind;
      end;
      if Length(Rr) > 0 then
      begin
        for K := 0 to High(Rr) do
        begin
          RF := F;
          if Rr[K].HasFont then
          begin
            if Rr[K].FontName <> '' then RF.Name := Rr[K].FontName;
            if Rr[K].FontSize > 0 then RF.Size := Rr[K].FontSize;
            RF.Bold := Rr[K].Bold;
            RF.Italic := Rr[K].Italic;
            RF.StrikeOut := Rr[K].Strike;
            RF.Underline := Rr[K].Underline <> ulNone;
            if Rr[K].Color <> ClDefault then RF.Color := TGraphicsColor(Rr[K].Color);
          end;
          Seg := CsRichSlice(T, Rr[K].Start, Rr[K].Len);
          P.Text(X, Y + Asc, Seg, RF);
          X := X + P.TextWidth(Seg, RF);
        end;
      end
      else
        P.Text(X, Y + Asc, Lines[I], F);
      Y := Y + LH;
    end;
  finally
    P.PopClip;
  end;
end;

procedure TPagePaint.PaintTexts;
var
  I, J, K, C, R: Integer;
  X: TCsCell;
  Done: specialize TArray<Int64>;
  Merged: Boolean;
begin
  Done := nil;
  for J := 0 to High(Pg.Rows) do
  begin
    R := Pg.Rows[J];
    { 本体の左の外から、はみ出してくる文字（左に、はじめに出会う空でないセル） }
    for C := Pg.BodyC1 - 1 downto Max(0, Pg.BodyC1 - 100) do
      if InCols(C) then Break
      else if D.Cells.TryGetValue(D.CellKey(C, R), X) and (X.Kind <> ckEmpty) then
      begin
        if X.Kind in [ckText, ckFormula] then PaintText(C, R, X);
        Break;
      end;
    for I := 0 to High(Pg.Cols) do
    begin
      C := Pg.Cols[I];
      if not D.Cells.TryGetValue(D.CellKey(C, R), X) or (X.Kind = ckEmpty) then Continue;
      CellRectOf(C, R, Merged);
      if Merged then
      begin
        K := D.FindMerge(C, R);
        if (D.Merges[K].Col1 <> C) or (D.Merges[K].Row1 <> R) then Continue;     // 結合の左上だけ
      end;
      PaintText(C, R, X);
    end;
    for C := Pg.BodyC2 + 1 to Pg.BodyC2 + 100 do
      if D.Cells.TryGetValue(D.CellKey(C, R), X) and (X.Kind <> ckEmpty) then
      begin
        if X.Kind in [ckText, ckFormula] then PaintText(C, R, X);
        Break;
      end;
  end;
  { 左上がページの外にある結合 }
  for K := 0 to D.MergeCount - 1 do
    with D.Merges[K] do
      if (Col2 >= Pg.BodyC1) and (Col1 <= Pg.BodyC2) and (Row2 >= Pg.BodyR1) and (Row1 <= Pg.BodyR2) and
         (not InCols(Col1) or not InRows(Row1)) and D.Cells.TryGetValue(D.CellKey(Col1, Row1), X) and (X.Kind <> ckEmpty) then
        PaintText(Col1, Row1, X);
end;

procedure TPagePaint.PaintImages(ALayer: Integer);
var
  I: Integer;
begin
  for I := 0 to D.ImageCount - 1 do
    with D.Images[I] do
      if Min(Layer, D.ObjCount) = ALayer then
      P.Image(CsRectFWH(CellX(Col) + DX * CsPtPerPx, CellY(Row) + DY * CsPtPerPx, Width * CsPtPerPx, Height * CsPtPerPx), Data, Ext);
end;

procedure TPagePaint.PaintObjs(AFrom, ATo: Integer);
var
  I: Integer;
  O: TCsObj;
begin
  for I := AFrom to ATo do
  begin
    O := D.Objs[I];
    try
      O.Paint(P, CsRectFWH(CellX(O.Col) + O.DX * CsPtPerPx, CellY(O.Row) + O.DY * CsPtPerPx, O.Width * CsPtPerPx,
        O.Height * CsPtPerPx), D.GetBook(True));
    except
      { 描けない物は描かない }
    end;
  end;
end;

procedure TPagePaint.PaintHeadings;
var
  I: Integer;
  F: TCsFontSpec;
  X, Y, W, H, Asc: Double;
  Pen: TCsPen;
  S: string;
begin
  F := L.DefFont;
  F.Size := 9;
  F.Bold := False;
  F.Color := 0;
  Pen := CsPen($808080, 0.5);
  Asc := P.TextAscent(F);
  P.FillRect(CsRectF(0, 0, TX0 + TW, TY0), $F0F0F0);
  P.FillRect(CsRectF(0, 0, TX0, TY0 + TH), $F0F0F0);
  for I := 0 to High(Pg.Cols) do
  begin
    X := CellX(Pg.Cols[I]);
    W := L.ColWidthPt(Pg.Cols[I]);
    S := CsfColName(Pg.Cols[I]);
    P.Line(X + W, 0, X + W, TY0, Pen);
    P.Text(X + (W - P.TextWidth(S, F)) / 2, (TY0 - Asc) / 2 + Asc - 1, S, F);
  end;
  for I := 0 to High(Pg.Rows) do
  begin
    Y := CellY(Pg.Rows[I]);
    H := L.RowHeightPt(Pg.Rows[I]);
    S := IntToStr(Pg.Rows[I] + 1);
    P.Line(0, Y + H, TX0, Y + H, Pen);
    P.Text((TX0 - P.TextWidth(S, F)) / 2, Y + (H + Asc) / 2 - 1, S, F);
  end;
  P.Line(0, TY0, TX0 + TW, TY0, Pen);
  P.Line(TX0, 0, TX0, TY0 + TH, Pen);
end;

procedure PaintHeaderFooter(P: TCsPainter; L: TCsPrintLayout; AIndex: Integer);
var
  F: TCsFontSpec;
  Asc, Desc, Y, X: Double;
  Txt: array[0..2] of string;
  I, Side: Integer;
begin
  F := L.DefFont;
  F.Bold := False;
  F.Italic := False;
  F.Underline := False;
  F.StrikeOut := False;
  F.Color := 0;
  Asc := P.TextAscent(F);
  Desc := P.TextDescent(F);
  for Side := 0 to 1 do
  begin
    if Side = 0 then
    begin
      Txt[0] := L.Setup.HeaderLeft; Txt[1] := L.Setup.HeaderCenter; Txt[2] := L.Setup.HeaderRight;
      Y := L.Setup.MarginHeader * CsPtPerCm + Asc;
    end
    else
    begin
      Txt[0] := L.Setup.FooterLeft; Txt[1] := L.Setup.FooterCenter; Txt[2] := L.Setup.FooterRight;
      Y := L.PageH - L.Setup.MarginFooter * CsPtPerCm - Desc;
    end;
    for I := 0 to 2 do
    begin
      if Txt[I] = '' then Continue;
      Txt[I] := CsExpandHeaderText(Txt[I], AIndex + 1, L.PageCount, L.SheetName, L.FileName, L.PrintTime);
      case I of
        0: X := L.AreaL;
        1: X := (L.PageW - P.TextWidth(Txt[I], F)) / 2;
      else
        X := L.PageW - L.Setup.MarginRight * CsPtPerCm - P.TextWidth(Txt[I], F);
      end;
      P.Text(X, Y, Txt[I], F);
    end;
  end;
end;

procedure CsPaintPrintPage(P: TCsPainter; L: TCsPrintLayout; AIndex: Integer);
var
  PP: TPagePaint;
  Lay: Integer;
  SP: TCsScaledPainter;
  OX, OY: Double;
begin
  if (AIndex < 0) or (AIndex >= L.PageCount) then Exit;
  L.PageOrigin(L.Pages[AIndex], OX, OY);
  SP := TCsScaledPainter.Create(P, OX, OY, L.Scale);
  PP := TPagePaint.Create;
  try
    PP.P := SP;
    PP.L := L;
    PP.D := L.Sheet;
    PP.Pg := L.Pages[AIndex];
    PP.TX0 := L.HeadW;
    PP.TY0 := L.HeadH;
    PP.TW := L.TableWidth(PP.Pg);
    PP.TH := L.TableHeight(PP.Pg);
    SP.PushClip(CsRectF(PP.TX0, PP.TY0, PP.TX0 + PP.TW, PP.TY0 + PP.TH));
    try
      PP.PaintFills;
      if L.Setup.PrintGrid then PP.PaintGrid;
      PP.PaintBorders;
      PP.PaintTexts;
      for Lay := 0 to PP.D.ObjCount do
      begin
        PP.PaintImages(Lay);
        if Lay < PP.D.ObjCount then PP.PaintObjs(Lay, Lay);
      end;
    finally
      SP.PopClip;
    end;
    if L.Setup.PrintHeadings then PP.PaintHeadings;
  finally
    PP.Free;
    SP.Free;
  end;
  PaintHeaderFooter(P, L, AIndex);
end;

end.
