{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet の一部（{$I} で取り込む。単独ではコンパイルしない）。
  ボタン列・メニューのアイコン（設計書 7.4.1）。絵は、ファイルを持たず、線・四角・文字で、コードで描く。
  座標は、24 × 24 の格子で書き、ASize に合わせて伸ばす（どの大きさでも、同じ形）。
  色は Excel に近い落ち着いた色。形は、このユニットの独自のもの（Excel のアイコンは、写さない）。 }

const
  icDk = $00404040;      // 線（濃い灰色）
  icMd = $00808080;      // 線（灰色）
  icLt = $00C8C8C8;      // 目盛り（うすい灰色）
  icBl = $00D37C2B;      // 青
  icBlL = $00F7E6CD;     // うすい青
  icGr = $0066A321;      // 緑
  icRd = $003834D1;      // 赤
  icYl = $0000C0FF;      // 黄
  icTan = $009FC9E8;     // クリップボードの板
  icPk = $00C9A6F5;      // 消しゴム

var
  GIconCrisp: Boolean = False;     // 一覧（マスク）に描くときは、文字をぼかさない
  GIconLists: array of TImageList;

function CsScaleUI(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, Screen.PixelsPerInch, 96);
end;

procedure CsPaintIcon(ACanvas: TCanvas; AIcon: TCsIcon; AX, AY, ASize: Integer; AGray: Boolean);
var
  C: TCanvas;
  K: Double;
  OldFont: TFont;
  OldPen: TPen;
  OldBrush: TBrush;

  { 使えないときは、明るさだけを残した灰色にする }
  function Cl(AC: TColor): TColor;
  var
    R, G, B, L: Integer;
  begin
    if not AGray or (AC = clNone) then Exit(AC);
    AC := ColorToRGB(AC);
    R := AC and $FF;
    G := (AC shr 8) and $FF;
    B := (AC shr 16) and $FF;
    L := (R * 30 + G * 59 + B * 11) div 100;
    L := 160 + L * 80 div 255;
    Result := RGBToColor(L, L, L);
  end;

  function X(V: Double): Integer;
  begin
    Result := AX + Round(V * K);
  end;

  function Y(V: Double): Integer;
  begin
    Result := AY + Round(V * K);
  end;

  function W(AW: Double): Integer;
  begin
    Result := Max(1, Round(AW * K));
  end;

  procedure Fill(X1, Y1, X2, Y2: Double; AC: TColor);
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := Cl(AC);
    C.FillRect(X(X1), Y(Y1), X(X2), Y(Y2));
  end;

  { 横・縦の線（太さ AW。くっきり描くため、塗りで描く） }
  procedure HL(X1, X2, YV: Double; AC: TColor; AW: Double = 1);
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := Cl(AC);
    C.FillRect(X(X1), Y(YV), X(X2), Y(YV) + W(AW));
  end;

  procedure VL(XV, Y1, Y2: Double; AC: TColor; AW: Double = 1);
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := Cl(AC);
    C.FillRect(X(XV), Y(Y1), X(XV) + W(AW), Y(Y2));
  end;

  procedure Frame(X1, Y1, X2, Y2: Double; AC: TColor; AW: Double = 1);
  var
    L, T, R, B, D: Integer;
  begin
    L := X(X1); T := Y(Y1); R := X(X2); B := Y(Y2); D := W(AW);
    C.Brush.Style := bsSolid;
    C.Brush.Color := Cl(AC);
    C.FillRect(L, T, R, T + D);
    C.FillRect(L, B - D, R, B);
    C.FillRect(L, T, L + D, B);
    C.FillRect(R - D, T, R, B);
  end;

  procedure Box(X1, Y1, X2, Y2: Double; AFill, ALine: TColor; AW: Double = 1);
  begin
    if AFill <> clNone then Fill(X1, Y1, X2, Y2, AFill);
    if ALine <> clNone then Frame(X1, Y1, X2, Y2, ALine, AW);
  end;

  procedure SetPenBrush(AFill, ALine: TColor; AW: Double);
  begin
    if AFill = clNone then C.Brush.Style := bsClear
    else
    begin
      C.Brush.Style := bsSolid;
      C.Brush.Color := Cl(AFill);
    end;
    if ALine = clNone then C.Pen.Style := psClear
    else
    begin
      C.Pen.Style := psSolid;
      C.Pen.Color := Cl(ALine);
      C.Pen.Width := W(AW);
    end;
  end;

  { 斜めの線 }
  procedure Ln(X1, Y1, X2, Y2: Double; AC: TColor; AW: Double = 1);
  begin
    SetPenBrush(clNone, AC, AW);
    C.Line(X(X1), Y(Y1), X(X2), Y(Y2));
  end;

  procedure Poly(const P: array of Double; AFill, ALine: TColor; AW: Double = 1);
  var
    Pt: array of TPoint;
    I: Integer;
  begin
    SetLength(Pt, Length(P) div 2);
    for I := 0 to High(Pt) do
      Pt[I] := Point(X(P[I * 2]), Y(P[I * 2 + 1]));
    SetPenBrush(AFill, ALine, AW);
    C.Polygon(Pt);
  end;

  procedure PolyLn(const P: array of Double; AC: TColor; AW: Double = 1);
  var
    Pt: array of TPoint;
    I: Integer;
  begin
    SetLength(Pt, Length(P) div 2);
    for I := 0 to High(Pt) do
      Pt[I] := Point(X(P[I * 2]), Y(P[I * 2 + 1]));
    SetPenBrush(clNone, AC, AW);
    C.Polyline(Pt);
  end;

  procedure Circ(CX, CY, R: Double; AFill, ALine: TColor; AW: Double = 1);
  begin
    SetPenBrush(AFill, ALine, AW);
    C.Ellipse(X(CX - R), Y(CY - R), X(CX + R), Y(CY + R));
  end;

  { 文字を、四角の中央に描く。AH は、文字の高さ（格子の単位） }
  procedure Txt(const S: string; X1, Y1, X2, Y2: Double; AC: TColor; AH: Double;
    AStyle: TFontStyles = [fsBold]; const AFont: string = 'Segoe UI');
  var
    Sz: TSize;
  begin
    C.Font.Name := AFont;
    C.Font.Height := -Max(6, Round(AH * K));
    C.Font.Style := AStyle;
    C.Font.Color := Cl(AC);
    if GIconCrisp then C.Font.Quality := fqNonAntialiased else C.Font.Quality := fqDefault;
    C.Brush.Style := bsClear;
    Sz := C.TextExtent(S);
    C.TextOut((X(X1) + X(X2) - Sz.cx) div 2, (Y(Y1) + Y(Y2) - Sz.cy) div 2, S);
  end;

  { 矢印（X1,Y1 から X2,Y2 へ。先に三角） }
  procedure Arrow(X1, Y1, X2, Y2: Double; AC: TColor; AW: Double = 1.5);
  var
    DX, DY, L, HX, HY: Double;
  begin
    DX := X2 - X1; DY := Y2 - Y1;
    L := Sqrt(DX * DX + DY * DY);
    if L = 0 then Exit;
    DX := DX / L; DY := DY / L;
    HX := X2 - DX * 4.5; HY := Y2 - DY * 4.5;
    Ln(X1, Y1, HX, HY, AC, AW);
    Poly([X2, Y2, HX - DY * 3.5, HY + DX * 3.5, HX + DY * 3.5, HY - DX * 3.5], AC, clNone);
  end;

  procedure Plus(CX, CY, R: Double; AC: TColor);
  begin
    HL(CX - R, CX + R, CY - 1, AC, 2);
    VL(CX - 1, CY - R, CY + R, AC, 2);
  end;

  procedure Cross(CX, CY, R: Double; AC: TColor);
  begin
    Ln(CX - R, CY - R, CX + R, CY + R, AC, 2);
    Ln(CX - R, CY + R, CX + R, CY - R, AC, 2);
  end;

  { 表（白地・うすい目盛り・灰色の外枠）。AHC・AHR は、色を付ける列・行（-1 は、なし） }
  procedure Grid(X1, Y1, X2, Y2: Double; NC, NR: Integer; AHC: Integer = -1; AHR: Integer = -1; AHCol: TColor = icBlL);
  var
    I: Integer;
    CW, RH: Double;
  begin
    Fill(X1, Y1, X2, Y2, clWhite);
    CW := (X2 - X1) / NC;
    RH := (Y2 - Y1) / NR;
    if AHC >= 0 then Fill(X1 + CW * AHC, Y1, X1 + CW * (AHC + 1), Y2, AHCol);
    if AHR >= 0 then Fill(X1, Y1 + RH * AHR, X2, Y1 + RH * (AHR + 1), AHCol);
    for I := 1 to NC - 1 do VL(X1 + CW * I, Y1, Y2, icLt);
    for I := 1 to NR - 1 do HL(X1, X2, Y1 + RH * I, icLt);
    Frame(X1, Y1, X2, Y2, icMd);
  end;

  { 罫線の見本の点線（外枠と、中の十字） }
  procedure Dotted;
  var
    T: Integer;
  begin
    T := 3;
    while T <= 21 do
    begin
      Fill(T, 3, T + 1, 4, icMd); Fill(T, 12, T + 1, 13, icMd); Fill(T, 21, T + 1, 22, icMd);
      Fill(3, T, 4, T + 1, icMd); Fill(12, T, 13, T + 1, icMd); Fill(21, T, 22, T + 1, icMd);
      Inc(T, 2);
    end;
  end;

  { クリップボード（貼り付けの 3 つで使う） }
  procedure Board;
  begin
    Box(3, 4, 16, 21, icTan, icMd);
    Box(6.5, 2, 12.5, 6, $00E8E8E8, icDk);
  end;

  { 消しゴム（OX,OY を左上に、大きさ S/24） }
  procedure Eraser(OX, OY, S: Double);
  begin
    Poly([OX + 1 * S, OY + 13 * S, OX + 10 * S, OY + 4 * S, OX + 19 * S, OY + 13 * S, OX + 12 * S, OY + 20 * S, OX + 8 * S, OY + 20 * S],
      icPk, icDk);
    Ln(OX + 5.5 * S, OY + 8.5 * S, OX + 14.5 * S, OY + 17.5 * S, icDk);
  end;

begin
  if AIcon = ciNone then Exit;
  C := ACanvas;
  K := ASize / 24;
  { 描いたあと、画面の筆・塗り・文字の設定を、元に戻す }
  OldFont := TFont.Create;
  OldPen := TPen.Create;
  OldBrush := TBrush.Create;
  OldFont.Assign(C.Font);
  OldPen.Assign(C.Pen);
  OldBrush.Assign(C.Brush);
  try
  case AIcon of
    ciUndo:
      begin
        PolyLn([8, 9, 14, 9, 18, 10.5, 20.5, 13.5, 20.5, 16.5, 18.5, 19.5], icBl, 2.2);
        Poly([2, 9, 9, 3, 9, 15], icBl, clNone);
      end;
    ciRedo:
      begin
        PolyLn([16, 9, 10, 9, 6, 10.5, 3.5, 13.5, 3.5, 16.5, 5.5, 19.5], icBl, 2.2);
        Poly([22, 9, 15, 3, 15, 15], icBl, clNone);
      end;
    ciPaste:
      begin
        Board;
        Box(10, 10, 21, 22, clWhite, icMd);
        HL(12, 19, 13, icMd); HL(12, 19, 16, icMd); HL(12, 17, 19, icMd);
      end;
    ciPasteValues:
      begin
        Board;
        Box(9, 10, 22, 22, clWhite, icMd);
        Txt('123', 9, 10, 22, 22, icBl, 7);
      end;
    ciPasteFormats:
      begin
        Board;
        Box(9, 10, 22, 22, clWhite, icMd);
        Box(11, 12, 20, 16, icYl, icDk);
        VL(15, 16, 21, icDk, 2);
      end;
    ciCut:
      begin
        Ln(9, 15.5, 16, 2, icDk, 1.6);
        Ln(15, 15.5, 8, 2, icDk, 1.6);
        Circ(7, 18.5, 3.3, clWhite, icBl, 2);
        Circ(17, 18.5, 3.3, clWhite, icBl, 2);
      end;
    ciCopy:
      begin
        Box(3, 2, 14, 16, clWhite, icMd);
        HL(5, 12, 6, icMd); HL(5, 12, 9, icMd);
        Box(9, 8, 21, 22, clWhite, icDk);
        HL(11, 19, 12, icBl); HL(11, 19, 15, icBl); HL(11, 17, 18, icBl);
      end;
    ciFormatPainter:
      begin
        Box(3, 3, 18, 10, icYl, icDk);
        HL(18, 21, 6, icDk, 1.5);
        VL(20, 6, 13.5, icDk, 1.5);
        HL(11, 21.5, 12.5, icDk, 1.5);
        Box(10, 12.5, 13.5, 22, icMd, icDk);
      end;
    ciFontGrow:
      begin
        Txt('A', 0, 3, 16, 24, icDk, 18, []);
        Poly([15.5, 11, 19.5, 4, 23.5, 11], icBl, clNone);
      end;
    ciFontShrink:
      begin
        Txt('A', 1, 6, 15, 23, icDk, 13, []);
        Poly([15.5, 5, 23.5, 5, 19.5, 12], icBl, clNone);
      end;
    ciBold: Txt('B', 0, 0, 24, 24, icDk, 19, [fsBold]);
    ciItalic: Txt('I', 0, 0, 24, 24, icDk, 19, [fsItalic], 'Georgia');
    ciUnderline:
      begin
        Txt('U', 0, 0, 24, 20, icDk, 17, []);
        HL(5, 19, 20.5, icDk, 1.5);
      end;
    ciStrike:
      begin
        Txt('S', 0, 0, 24, 24, icDk, 18, []);
        HL(3, 21, 12, icDk, 1.5);
      end;
    ciBorderAll:
      begin
        Fill(3, 3, 22, 22, clWhite);
        Frame(3, 3, 22, 22, icDk);
        HL(3, 22, 12, icDk); VL(12, 3, 22, icDk);
      end;
    ciBorderNone: Dotted;
    ciBorderOutline:
      begin
        Dotted;
        Frame(3, 3, 22, 22, icDk, 2);
      end;
    ciBorderTop: begin Dotted; Fill(3, 3, 22, 5, icDk); end;
    ciBorderBottom: begin Dotted; Fill(3, 20, 22, 22, icDk); end;
    ciBorderLeft: begin Dotted; Fill(3, 3, 5, 22, icDk); end;
    ciBorderRight: begin Dotted; Fill(20, 3, 22, 22, icDk); end;
    ciBorderThickBox: begin Dotted; Frame(3, 3, 22, 22, icDk, 3); end;
    ciBorderDoubleBottom: begin Dotted; Fill(3, 17.5, 22, 18.5, icDk); Fill(3, 21, 22, 22, icDk); end;
    ciBorderThickBottom: begin Dotted; Fill(3, 18.5, 22, 22, icDk); end;
    ciBorderTopBottom: begin Dotted; Fill(3, 3, 22, 5, icDk); Fill(3, 20, 22, 22, icDk); end;
    ciBorderTopThickBottom: begin Dotted; Fill(3, 3, 22, 5, icDk); Fill(3, 18.5, 22, 22, icDk); end;
    ciBorderTopDoubleBottom:
      begin
        Dotted;
        Fill(3, 3, 22, 5, icDk);
        Fill(3, 17.5, 22, 18.5, icDk); Fill(3, 21, 22, 22, icDk);
      end;
    ciBorderMore:
      begin
        { 格子と鉛筆（その他の罫線...） }
        Fill(2, 2, 19, 19, clWhite);
        Frame(2, 2, 19, 19, icDk);
        HL(2, 19, 10, icDk); VL(10, 2, 19, icDk);
        Poly([11, 22.5, 11, 19, 19.5, 10.5, 23, 14, 14.5, 22.5], icYl, icDk);
      end;
    ciFillColor:
      begin
        { バケツ（下の 5 は、色の帯のため空ける） }
        Poly([3, 9, 10, 2, 17, 9, 10, 16], clWhite, icDk, 1.3);
        Poly([4, 9.5, 16, 9.5, 10, 15.5], icBlL, clNone);
        Ln(10, 2, 6.5, -0.5, icDk, 1.3);
        Poly([19.5, 9, 22, 13.5, 19.5, 16, 17, 13.5], icBl, clNone);
      end;
    ciFontColor: Txt('A', 0, -1, 24, 19, icDk, 17, []);
    ciMoreColors:
      begin
        { 絵の具のパレット（その他の色...） }
        Poly([12, 2.5, 18.5, 4, 22, 9, 21.5, 14, 17, 14.5, 15, 17, 16, 20.5, 12, 22, 6, 20, 2.5, 15, 2.5, 8.5, 6, 4],
          $00F0F0F0, icDk);
        Circ(7.5, 9, 2, icRd, clNone);
        Circ(12.5, 6.5, 2, icYl, clNone);
        Circ(17.5, 9, 2, icGr, clNone);
        Circ(7.5, 15, 2, icBl, clNone);
      end;
    ciAlignTop:
      begin
        HL(3, 21, 3, icDk, 1.5);
        HL(7, 17, 7, icMd, 1.5); HL(7, 17, 10.5, icMd, 1.5); HL(7, 17, 14, icMd, 1.5);
      end;
    ciAlignMiddle:
      begin
        HL(3, 21, 3, icLt); HL(3, 21, 20, icLt);
        HL(7, 17, 8, icDk, 1.5); HL(7, 17, 11.5, icDk, 1.5); HL(7, 17, 15, icDk, 1.5);
      end;
    ciAlignBottom:
      begin
        HL(3, 21, 19.5, icDk, 1.5);
        HL(7, 17, 9, icMd, 1.5); HL(7, 17, 12.5, icMd, 1.5); HL(7, 17, 16, icMd, 1.5);
      end;
    ciAlignLeft:
      begin
        HL(3, 21, 5, icDk, 1.5); HL(3, 15, 9, icDk, 1.5); HL(3, 21, 13, icDk, 1.5); HL(3, 15, 17, icDk, 1.5);
      end;
    ciAlignCenter:
      begin
        HL(3, 21, 5, icDk, 1.5); HL(7, 17, 9, icDk, 1.5); HL(3, 21, 13, icDk, 1.5); HL(7, 17, 17, icDk, 1.5);
      end;
    ciAlignRight:
      begin
        HL(3, 21, 5, icDk, 1.5); HL(9, 21, 9, icDk, 1.5); HL(3, 21, 13, icDk, 1.5); HL(9, 21, 17, icDk, 1.5);
      end;
    ciWrap:
      begin
        HL(3, 21, 5, icDk, 1.5);
        HL(3, 16, 11, icDk, 1.5);
        PolyLn([16, 11.7, 19, 12.2, 20.8, 14.2, 20.5, 16.6, 18.5, 18, 14, 18], icBl, 1.6);
        Poly([10.5, 18, 14.5, 14.8, 14.5, 21.2], icBl, clNone);
        HL(3, 8, 17.3, icDk, 1.5);
      end;
    ciCurrency:
      begin
        Box(1, 5, 23, 19, $00E3F2E3, icGr);
        Txt('¥', 1, 5, 23, 19, icGr, 13);
      end;
    ciCurrencyUSD, ciCurrencyEUR, ciCurrencyGBP:
      begin
        Box(1, 5, 23, 19, $00E3F2E3, icGr);
        case AIcon of
          ciCurrencyUSD: Txt('$', 1, 5, 23, 19, icGr, 12);
          ciCurrencyEUR: Txt('€', 1, 5, 23, 19, icGr, 12);
        else
          Txt('£', 1, 5, 23, 19, icGr, 12);
        end;
      end;
    ciPercent: Txt('%', 0, 0, 24, 24, icDk, 18);
    ciComma: Txt(',000', 0, 0, 24, 24, icDk, 11);
    ciDecimalInc:
      begin
        Arrow(10, 6.5, 1.5, 6.5, icBl, 1.5);
        Txt('.0', 10, 0, 24, 12, icDk, 10.5);
        Txt('.00', 2, 12, 24, 24, icDk, 10.5);
      end;
    ciDecimalDec:
      begin
        Txt('.00', 2, 0, 24, 12, icDk, 10.5);
        Arrow(1.5, 18, 10, 18, icBl, 1.5);
        Txt('.0', 10, 12, 24, 24, icDk, 10.5);
      end;
    ciInsert:
      begin
        Grid(2, 6, 19, 22, 2, 3);
        Circ(18, 6.5, 5, icGr, clNone);
        Plus(18, 6.5, 3, clWhite);
      end;
    ciInsertCells:
      begin
        Grid(2, 6, 19, 22, 2, 3);
        Fill(10.5, 11.5, 19, 16.5, icBlL);
        Frame(10.5, 11.5, 19, 16.5, icBl);
        Circ(18, 6.5, 5, icGr, clNone);
        Plus(18, 6.5, 3, clWhite);
      end;
    ciInsertRows:
      begin
        Grid(2, 6, 19, 22, 2, 3, -1, 1);
        Circ(18, 6.5, 5, icGr, clNone);
        Plus(18, 6.5, 3, clWhite);
      end;
    ciInsertCols:
      begin
        Grid(2, 6, 19, 22, 2, 3, 0, -1);
        Circ(18, 6.5, 5, icGr, clNone);
        Plus(18, 6.5, 3, clWhite);
      end;
    ciDelete:
      begin
        Grid(2, 6, 19, 22, 2, 3);
        Circ(18, 6.5, 5, icRd, clNone);
        Cross(18, 6.5, 2.3, clWhite);
      end;
    ciDeleteCells:
      begin
        Grid(2, 6, 19, 22, 2, 3);
        Fill(10.5, 11.5, 19, 16.5, $00D8D8F8);
        Frame(10.5, 11.5, 19, 16.5, icRd);
        Circ(18, 6.5, 5, icRd, clNone);
        Cross(18, 6.5, 2.3, clWhite);
      end;
    ciDeleteRows:
      begin
        Grid(2, 6, 19, 22, 2, 3, -1, 1, $00D8D8F8);
        Circ(18, 6.5, 5, icRd, clNone);
        Cross(18, 6.5, 2.3, clWhite);
      end;
    ciDeleteCols:
      begin
        Grid(2, 6, 19, 22, 2, 3, 0, -1, $00D8D8F8);
        Circ(18, 6.5, 5, icRd, clNone);
        Cross(18, 6.5, 2.3, clWhite);
      end;
    ciFormat:
      begin
        Grid(3, 3, 21, 21, 3, 3, -1, 0, icBl);
        Fill(3, 9, 9, 21, icBlL);
        Frame(3, 3, 21, 21, icBl);
      end;
    ciRowHeight:
      begin
        HL(2, 22, 3, icDk, 1.5); HL(2, 22, 20, icDk, 1.5);
        Arrow(12, 11.5, 12, 5, icBl); Arrow(12, 11.5, 12, 18.5, icBl);
      end;
    ciAutoFitRow:
      begin
        HL(2, 22, 3, icDk, 1.5); HL(2, 22, 20, icDk, 1.5);
        Txt('A', 2, 4, 12, 20, icDk, 12);
        Arrow(17, 11.5, 17, 5, icGr); Arrow(17, 11.5, 17, 18.5, icGr);
      end;
    ciColWidth:
      begin
        VL(3, 2, 22, icDk, 1.5); VL(20, 2, 22, icDk, 1.5);
        Arrow(11.5, 12, 5, 12, icBl); Arrow(11.5, 12, 18.5, 12, icBl);
      end;
    ciAutoFitCol:
      begin
        VL(3, 2, 22, icDk, 1.5); VL(20, 2, 22, icDk, 1.5);
        Txt('A', 4, 1, 20, 12, icDk, 11);
        Arrow(11.5, 17, 5, 17, icGr); Arrow(11.5, 17, 18.5, 17, icGr);
      end;
    ciHideRows:
      begin
        Grid(3, 3, 21, 21, 1, 3, -1, 1, $00E4E4E4);
        HL(1, 23, 11.5, icRd, 1.5);
      end;
    ciShowRows:
      begin
        Grid(3, 3, 21, 21, 1, 3, -1, 1);
        Frame(3, 9, 21, 15, icBl, 1.5);
      end;
    ciHideCols:
      begin
        Grid(3, 3, 21, 21, 3, 1, 1, -1, $00E4E4E4);
        VL(11.5, 1, 23, icRd, 1.5);
      end;
    ciShowCols:
      begin
        Grid(3, 3, 21, 21, 3, 1, 1, -1);
        Frame(9, 3, 15, 21, icBl, 1.5);
      end;
    ciFormatDialog:
      begin
        Grid(2, 2, 18, 18, 3, 3, -1, 0, icBlL);
        Poly([11, 22.5, 11, 19, 19.5, 10.5, 23, 14, 14.5, 22.5], icYl, icDk);
      end;
    ciFreeze, ciFreezeHere:
      begin
        Grid(3, 3, 21, 21, 3, 3);
        Fill(3, 3, 21, 9, icBlL); Fill(3, 9, 9, 21, icBlL);
        HL(3, 21, 9, icBl, 1.5); VL(9, 3, 21, icBl, 1.5);
        Frame(3, 3, 21, 21, icMd);
      end;
    ciFreezeTopRow:
      begin
        Grid(3, 3, 21, 21, 3, 3, -1, 0);
        HL(3, 21, 9, icBl, 1.5);
        Frame(3, 3, 21, 21, icMd);
      end;
    ciFreezeFirstCol:
      begin
        Grid(3, 3, 21, 21, 3, 3, 0, -1);
        VL(9, 3, 21, icBl, 1.5);
        Frame(3, 3, 21, 21, icMd);
      end;
    ciUnfreeze:
      begin
        Grid(3, 3, 21, 21, 3, 3);
        Cross(17, 17, 3.5, icRd);
      end;
    ciClear: Eraser(2, 2, 1);
    ciClearFormats:
      begin
        Txt('A', 0, 0, 13, 13, icDk, 12);
        Eraser(8, 8, 0.65);
      end;
    ciClearContents:
      begin
        HL(2, 13, 4, icMd, 1.5); HL(2, 13, 8, icMd, 1.5); HL(2, 10, 12, icMd, 1.5);
        Eraser(8, 8, 0.65);
      end;
    ciFill, ciFillDown:
      begin
        Box(4, 14, 20, 22, icBlL, icMd);
        Arrow(12, 2, 12, 13.5, icBl, 2);
      end;
    ciFillRight:
      begin
        Box(14, 4, 22, 20, icBlL, icMd);
        Arrow(2, 12, 13.5, 12, icBl, 2);
      end;
    ciSort, ciSortAsc:
      begin
        Txt('A', 0, 0, 12, 12, icBl, 10);
        Txt('Z', 0, 12, 12, 24, icDk, 10);
        Arrow(17.5, 3, 17.5, 21.5, icDk, 1.5);
      end;
    ciSortDesc:
      begin
        Txt('Z', 0, 0, 12, 12, icDk, 10);
        Txt('A', 0, 12, 12, 24, icBl, 10);
        Arrow(17.5, 3, 17.5, 21.5, icDk, 1.5);
      end;
    ciFind:
      begin
        Circ(10, 10, 6.5, clWhite, icDk, 2);
        Ln(15, 15, 21.5, 21.5, icDk, 3);
      end;
    ciFillUp:
      begin
        Box(4, 2, 20, 10, icBlL, icMd);
        Arrow(12, 22, 12, 10.5, icBl, 2);
      end;
    ciFillLeft:
      begin
        Box(2, 4, 10, 20, icBlL, icMd);
        Arrow(22, 12, 10.5, 12, icBl, 2);
      end;
    ciMergeCenter:
      begin
        { 2 つのセルを 1 つに：内側の線を消し、両側から中央へ }
        Box(1, 5, 23, 19, clWhite, icDk);
        VL(12, 5, 7.5, icDk); VL(12, 16.5, 19, icDk);
        Arrow(2.5, 12, 10, 12, icBl, 1.6);
        Arrow(21.5, 12, 14, 12, icBl, 1.6);
      end;
    ciMergeAcross:
      begin
        Box(1, 3, 23, 11, clWhite, icDk);
        Box(1, 13, 23, 21, clWhite, icDk);
        HL(5, 19, 6.5, icBl, 1.5); HL(5, 19, 16.5, icBl, 1.5);
      end;
    ciMerge:
      begin
        Box(1, 5, 23, 19, icBlL, icDk);
        VL(12, 5, 7.5, icMd); VL(12, 16.5, 19, icMd);
        HL(6, 18, 11.5, icBl, 1.5);
      end;
    ciUnmerge:
      begin
        Box(1, 5, 23, 19, clWhite, icDk);
        VL(12, 5, 19, icDk);
        Arrow(10, 12, 2.5, 12, icRd, 1.6);
        Arrow(14, 12, 21.5, 12, icRd, 1.6);
      end;
    ciIndentInc:
      begin
        HL(3, 21, 3, icDk, 1.5); HL(11, 21, 8.5, icDk, 1.5); HL(11, 21, 14, icDk, 1.5); HL(3, 21, 19.5, icDk, 1.5);
        Poly([3, 7.5, 8.5, 11.8, 3, 16], icBl, clNone);
      end;
    ciIndentDec:
      begin
        HL(3, 21, 3, icDk, 1.5); HL(11, 21, 8.5, icDk, 1.5); HL(11, 21, 14, icDk, 1.5); HL(3, 21, 19.5, icDk, 1.5);
        Poly([8.5, 7.5, 3, 11.8, 8.5, 16], icBl, clNone);
      end;
    ciInsertFunction: Txt('fx', 0, 0, 24, 24, icDk, 16, [fsItalic, fsBold], 'Times New Roman');
    ciInsertSheet, ciDeleteSheet:
      begin
        { シート（目盛りのある紙）と、＋・× }
        Grid(2, 5, 16, 21, 2, 4);
        if AIcon = ciInsertSheet then
        begin
          Circ(18, 7, 5, clWhite, clNone);
          Plus(18, 7, 4.5, icGr);
        end
        else
        begin
          Circ(18, 7, 5, clWhite, clNone);
          Cross(18, 7, 3.5, icRd);
        end;
      end;
    ciRenameSheet:
      begin
        { シートの見出しと、文字のカーソル }
        Poly([1, 7, 20, 7, 23, 18, 1, 18], clWhite, icMd);
        Txt('ab', 2, 7, 15, 18, icDk, 9, []);
        VL(16.5, 4, 21, icBl, 1.5);
        HL(14.5, 19, 4, icBl, 1.2); HL(14.5, 19, 20, icBl, 1.2);
      end;
    ciMoveSheetLeft, ciMoveSheetRight:
      begin
        Poly([5, 12, 19, 12, 21, 21, 3, 21], clWhite, icMd);
        HL(7, 17, 16, icLt);
        if AIcon = ciMoveSheetLeft then Arrow(18, 6, 4, 6, icBl, 2) else Arrow(6, 6, 20, 6, icBl, 2);
      end;
    ciTableStyle:
      begin
        { 表：青い見出しの行と、縞の行 }
        Box(2, 3, 22, 21, clWhite, icMd);
        Fill(2.5, 3.5, 21.5, 8, icBl);
        Fill(2.5, 12, 21.5, 16, icBlL);
        VL(9, 8, 21, icMd); VL(15.5, 8, 21, icMd);
      end;
    ciLock, ciProtectSheet, ciProtectBook:
      begin
        { 段階 F9：錠前（シートの保護は目盛りの紙、ブックの保護は重ねた紙の上に） }
        if AIcon = ciProtectSheet then Grid(1, 2, 15, 17, 2, 3)
        else if AIcon = ciProtectBook then
        begin
          Box(4, 1, 17, 14, clWhite, icMd);
          Box(1, 4, 14, 17, clWhite, icMd);
        end;
        if AIcon = ciLock then
        begin
          Circ(12, 9, 5, clNone, icDk, 2);
          Box(5.5, 10, 18.5, 21, icYl, icDk, 1.2);
          Fill(11, 13.5, 13, 17.5, icDk);
        end
        else
        begin
          Circ(17, 13, 3.6, clNone, icDk, 1.6);
          Box(12, 14, 22, 22, icYl, icDk, 1.2);
          Fill(16.2, 16.5, 17.8, 19.5, icDk);
        end;
      end;
    ciShape:
      begin
        { 図形：四角と丸を重ねる }
        Box(2, 9, 13, 21, icBlL, icBl, 1.4);
        Circ(16, 9, 5.5, icYl, icDk, 1.4);
      end;
    ciChart:
      begin
        { グラフ：棒と軸 }
        Fill(5, 12, 9, 20, icLt); Fill(10.5, 6, 14.5, 20, icBl); Fill(16, 9, 20, 20, icLt);
        VL(3, 3, 21, icMd, 1.2);
        HL(3, 22, 20, icMd, 1.2);
      end;
    ciPrintPreview:
      begin
        { 印刷プレビュー：紙と虫めがね }
        Box(3.5, 2, 16.5, 20, clWhite, icMd);
        HL(6, 14, 6, icLt); HL(6, 14, 9.5, icLt); HL(6, 11, 13, icLt);
        Circ(15.5, 15.5, 4.4, clWhite, icDk, 1.6);
        Ln(18.7, 18.7, 22, 22, icDk, 2.2);
      end;
    ciAutoSum: Txt('Σ', 0, -1, 24, 23, icDk, 20, []);
    ciAverage:
      begin
        Fill(3, 13, 8, 21, icLt); Fill(10, 6, 15, 21, icLt); Fill(17, 10, 22, 21, icLt);
        HL(2, 23, 21, icMd);
        HL(1, 23, 11, icBl, 2);
      end;
    ciCount: Txt('123', 0, 3, 24, 21, icDk, 10.5);
    ciMax:
      begin
        Fill(3, 14, 8, 21, icLt); Fill(10, 9, 15, 21, icLt); Fill(17, 3, 22, 21, icBl);
        HL(2, 23, 21, icMd);
      end;
    ciMin:
      begin
        Fill(3, 15, 8, 21, icBl); Fill(10, 9, 15, 21, icLt); Fill(17, 4, 22, 21, icLt);
        HL(2, 23, 21, icMd);
      end;
  end;
  finally
    C.Font.Assign(OldFont);
    C.Pen.Assign(OldPen);
    C.Brush.Assign(OldBrush);
    OldFont.Free;
    OldPen.Free;
    OldBrush.Free;
  end;
end;

function CsIconImages(ASize: Integer): TImageList;
var
  I: Integer;
  B: TBitmap;
  Ic: TCsIcon;
begin
  for I := 0 to High(GIconLists) do
    if GIconLists[I].Width = ASize then Exit(GIconLists[I]);
  Result := TImageList.CreateSize(ASize, ASize);
  B := TBitmap.Create;
  try
    B.PixelFormat := pf24bit;
    B.SetSize(ASize, ASize);
    for Ic := Low(TCsIcon) to High(TCsIcon) do
    begin
      B.Canvas.Brush.Style := bsSolid;
      B.Canvas.Brush.Color := clFuchsia;
      B.Canvas.FillRect(0, 0, ASize, ASize);
      GIconCrisp := True;
      try
        CsPaintIcon(B.Canvas, Ic, 0, 0, ASize);
      finally
        GIconCrisp := False;
      end;
      Result.AddMasked(B, clFuchsia);
    end;
  finally
    B.Free;
  end;
  SetLength(GIconLists, Length(GIconLists) + 1);
  GIconLists[High(GIconLists)] := Result;
end;

procedure CsFreeIcons;
var
  I: Integer;
begin
  for I := 0 to High(GIconLists) do GIconLists[I].Free;
  GIconLists := nil;
end;

{ =====================  TCsToolButton  ===================== }

constructor TCsToolButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBar := clNone;
  Flat := True;
  ShowHint := True;
end;

procedure TCsToolButton.SetIcon(AValue: TCsIcon);
begin
  if FIcon = AValue then Exit;
  FIcon := AValue;
  Invalidate;
end;

procedure TCsToolButton.SetDrop(AValue: Boolean);
begin
  if FDrop = AValue then Exit;
  FDrop := AValue;
  Invalidate;
end;

procedure TCsToolButton.SetBar(AValue: TColor);
begin
  if FBar = AValue then Exit;
  FBar := AValue;
  Invalidate;
end;

procedure TCsToolButton.Paint;
var
  Sz, Dw, IX, IY, CX, CY, S: Integer;
  Gray: Boolean;
  Col: TColor;
begin
  inherited Paint;           // 枠・押し込み・なぞったとき（文字は空）
  Gray := not Enabled;
  Sz := 0;
  if FIcon <> ciNone then Sz := Min(CsScaleUI(24), Height - 4);
  Dw := 0;
  if FDrop then Dw := CsScaleUI(10);
  IX := (Width - Sz - Dw) div 2;
  IY := (Height - Sz) div 2;
  if FIcon <> ciNone then
  begin
    CsPaintIcon(Canvas, FIcon, IX, IY, Sz, Gray);
    if FBar <> clNone then
    begin
      { 色の帯（塗りつぶし・文字の色の、いまの色） }
      Col := FBar;
      if Col = clDefault then Col := clWindowText;
      if Gray then Col := $00C0C0C0;
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := Col;
      Canvas.FillRect(IX + Sz * 2 div 24, IY + Sz * 19 div 24, IX + Sz * 22 div 24, IY + Sz);
    end;
  end;
  if FDrop then
  begin
    { ▼（小さな三角） }
    S := Max(2, CsScaleUI(3));
    CX := IX + Sz + Dw div 2;
    CY := Height div 2;
    if Gray then Col := $00B0B0B0 else Col := icDk;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Col;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := Col;
    Canvas.Pen.Width := 1;
    Canvas.Polygon([Point(CX - S, CY - S div 2), Point(CX + S, CY - S div 2), Point(CX, CY + S div 2 + 1)]);
  end;
end;
